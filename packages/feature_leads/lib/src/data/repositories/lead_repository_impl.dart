import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../domain/domain.dart';
import '../models/lead_dto.dart';
import '../datasources/lead_remote_data_source.dart';
import '../datasources/lead_local_data_source.dart';
import '../sync/outbox_queue.dart';
import '../sync/sync_engine.dart';

/// The serial lock protects only snapshot reads/writes. HTTP runs outside the lock.
class LeadRepositoryImpl implements LeadSessionRepository {
  LeadRepositoryImpl({
    required Dio api,
    required SnapshotStore store,
    required Identity identity,
    required this.isOnline,
    required this.sessionActive,
  }) : identity = LeadActor(
         identity.id,
         identity.role == Role.manager
             ? LeadRole.manager
             : LeadRole.representative,
       ),
       remote = LeadRemoteDataSource(api),
       local = LeadLocalDataSource(store);
  final LeadRemoteDataSource remote;
  final LeadLocalDataSource local;
  late final SyncEngine _engine = SyncEngine(remote);
  @override
  final LeadActor identity;
  final bool Function() isOnline, sessionActive;
  final _cache = <String, Lead>{};
  final _outbox = OutboxQueue();
  final _events = StreamController<SyncStatus>.broadcast();
  Future<void> _tail = Future.value();
  bool _closed = false, _loaded = false, _syncing = false;
  String get _scope =>
      '${identity.id}:${identity.isManager ? 'manager' : 'rep'}';
  @override
  bool get online => isOnline();
  @override
  int get pending => _outbox.pending.length;
  @override
  Set<String> get pendingIds => Set.unmodifiable(_outbox.pending.keys);
  @override
  Set<String> get failedIds => Set.unmodifiable(_outbox.failed.keys);
  @override
  Stream<SyncStatus> get changes => _events.stream;

  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _tail.then((_) async {
      _checkSession();
      if (!_loaded) await _load();
      _checkSession();
      return action();
    });
    _tail = next.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  void _checkSession() {
    if (_closed || !sessionActive()) {
      throw const LeadSessionFailure('Session ended.');
    }
  }

  bool _visible(Lead lead) => LeadPolicy(identity).canAccess(lead);
  Future<void> _load() async {
    final snapshot = await local.read(_scope);
    if (snapshot != null) {
      for (final json in (snapshot['leads'] as List? ?? [])) {
        final lead = LeadDto.fromJson(Map<String, dynamic>.from(json as Map))
            .entity;
        if (_visible(lead)) _cache[lead.id] = lead;
      }
      _outbox.restore(snapshot, _visible);
    }
    _loaded = true;
  }

  Map<String, dynamic> _snapshot() => {
    'leads': _cache.values.map((l) => LeadDto(l).toJson()).toList(),
    ..._outbox.toJson(),
  };
  Future<void> _persist() async {
    _checkSession();
    await local.write(_scope, _snapshot());
  }

  void _notify([String? message]) {
    if (!_closed) _events.add(SyncStatus(pending: pending, message: message));
  }

  List<Lead> _cached(String query) =>
      _cache.values
          .where(
            (l) =>
                _visible(l) &&
                l.name.toLowerCase().contains(query.toLowerCase()),
          )
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
  LeadPage _cachedPage(int page, String query, {String? notice}) {
    final list = _cached(query);
    return LeadPage(
      list.skip((page - 1) * 20).take(20).toList(),
      list.length > page * 20,
      fromCache: true,
      notice: notice,
    );
  }

  @override
  Future<LeadPage> cached({required int page, required String query}) =>
      _serial(() async => _cachedPage(page, query));

  @override
  Future<LeadPage> list({required int page, required String query}) async {
    await _serial(() async {});
    if (!online) return _serial(() async => _cachedPage(page, query));
    try {
      final response = await remote.fetch(page: page, query: query);
      return await _serial(() async {
        final leads = response.items.where(_visible);
        for (final lead in leads) {
          final previous = _cache[lead.id];
          if (!_outbox.pending.containsKey(lead.id) &&
              !_outbox.failed.containsKey(lead.id) &&
              (previous == null || previous.version <= lead.version)) {
            _cache[lead.id] = lead;
          }
        }
        await _persist();
        final results = <String, Lead>{};
        if (page == 1) {
          for (final m in [
            ..._outbox.pending.values,
            ..._outbox.failed.values,
          ]) {
            if (m.lead.name.toLowerCase().contains(query.toLowerCase())) {
              results[m.lead.id] = m.lead;
            }
          }
        }
        for (final lead in leads) {
          final cached = _cache[lead.id] ?? lead;
          if (cached.name.toLowerCase().contains(query.toLowerCase())) {
            results[lead.id] = cached;
          }
        }
        return LeadPage(results.values.toList(), response.hasMore);
      });
    } on DioException catch (e) {
      final failure = ApiFailure.from(e);
      if (failure.kind == FailureKind.offline ||
          failure.kind == FailureKind.server) {
        return _serial(() async {
          if (_cache.isEmpty && online && failure.kind == FailureKind.server) {
            throw LeadUnavailableFailure(failure.message);
          }
          return _cachedPage(page, query, notice: failure.message);
        });
      }
      if (failure.kind == FailureKind.unauthorized) {
        throw LeadSessionFailure(failure.message);
      }
      throw LeadUnexpectedFailure(failure.message);
    }
  }

  @override
  Future<Lead> save(LeadDraft draft, {Lead? existing}) => _serial(() async {
    draft.validate();
    final current = existing == null ? null : _cache[existing.id];
    final policy = LeadPolicy(identity);
    if (existing != null && (current == null || !policy.canAccess(current))) {
      throw const LeadPermissionFailure('You cannot edit this lead.');
    }
    if (!policy.canSetStatus(draft.status, current?.status)) {
      throw const LeadPermissionFailure('Only managers can set Won or Lost.');
    }
    final owner = policy.assigneeFor(current, draft.assignedTo);
    if (!policy.validAssignee(owner)) {
      throw const LeadValidationFailure('Select a sales representative.');
    }
    final lead = Lead(
      id: current?.id ?? const Uuid().v4(),
      name: draft.name.trim(),
      company: draft.company.trim(),
      phone: draft.phone.trim(),
      status: draft.status,
      assignedTo: owner,
      version: current?.version ?? 0,
      updatedAt: DateTime.now().toUtc(),
    );
    final before = _outbox.toJson();
    _cache[lead.id] = lead;
    _outbox.enqueue(lead, create: current == null);
    try {
      await _persist();
    } catch (_) {
      if (current == null) {
        _cache.remove(lead.id);
      } else {
        _cache[lead.id] = current;
      }
      _outbox.restore(before, _visible);
      rethrow;
    }
    _notify();
    return lead;
  });

  @override
  Future<void> sync() async {
    if (_syncing || !online || _closed) return;
    _syncing = true;
    try {
      final batch = await _serial(() async => _outbox.pending.values.toList());
      for (final item in batch) {
        _checkSession();
        if (!online) break;
        // Skip entries superseded before submission; a later sync handles the new draft.
        final current = await _serial(
          () async => _outbox.pending[item.lead.id],
        );
        if (!identical(current, item)) continue;
        final result = await _engine.submit(item);
        await _serial(() async {
          final before = _outbox.toJson();
          final previous = _cache[item.lead.id];
          String? message;
          switch (result) {
            case SyncAccepted(:final lead, :final conflict):
              _cache[item.lead.id] = _outbox.acknowledge(item, lead);
              if (conflict) {
                message =
                    'A conflicting edit was replaced with the server version.';
              }
            case SyncRejected(:final reason):
              _outbox.reject(item, reason);
              message = reason;
            case SyncRetry(:final reason):
              _notify(reason);
              return;
          }
          try {
            await _persist();
          } catch (_) {
            _outbox.restore(before, _visible);
            if (previous != null) _cache[item.lead.id] = previous;
            rethrow;
          }
          _notify(message);
        });
        if (result is SyncRetry) break;
      }
    } finally {
      _syncing = false;
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    await _tail;
    await _events.close();
  }
}
