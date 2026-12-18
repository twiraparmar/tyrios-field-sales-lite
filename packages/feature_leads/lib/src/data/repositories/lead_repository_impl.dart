import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:core_storage/core_storage.dart';
import 'package:dio/dio.dart';
import 'package:uuid/uuid.dart';

import '../../domain/domain.dart';
import '../models/lead_dto.dart';
import '../models/outbox_mutation.dart';
import '../datasources/lead_remote_data_source.dart';
import '../datasources/lead_local_data_source.dart';

/// One repository per authenticated session. Serializes all cache/outbox operations.
class LeadRepositoryImpl implements LeadSessionRepository {
  LeadRepositoryImpl({
    required Dio api,
    required SnapshotStore store,
    required this.identity,
    required this.isOnline,
    required this.sessionActive,
  }) : remote = LeadRemoteDataSource(api),
       local = LeadLocalDataSource(store);
  final LeadRemoteDataSource remote;
  final LeadLocalDataSource local;
  @override
  final Identity identity;
  final bool Function() isOnline, sessionActive;
  final _cache = <String, Lead>{};
  final _queue = <String, OutboxMutation>{};
  final _events = StreamController<SyncStatus>.broadcast();
  Future<void> _tail = Future.value();
  bool _closed = false;
  bool _loaded = false;
  String get _scope => '${identity.id}:${identity.role.name}';
  @override
  bool get online => isOnline();
  @override
  int get pending => _queue.length;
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
      throw const ApiFailure(FailureKind.unauthorized, 'Session ended.');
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
      for (final json in (snapshot['queue'] as List? ?? [])) {
        final item = OutboxMutation.fromJson(
          Map<String, dynamic>.from(json as Map),
        );
        if (_visible(item.lead)) _queue[item.lead.id] = item;
      }
    }
    _loaded = true;
  }

  Future<void> _persist() async {
    _checkSession();
    await local.write(_scope, {
      'leads': _cache.values.map((l) => LeadDto(l).toJson()).toList(),
      'queue': _queue.values.map((m) => m.toJson()).toList(),
    });
  }

  void _notify([String? message]) {
    if (!_closed) _events.add(SyncStatus(pending: pending, message: message));
  }

  List<Lead> _cached(String query) =>
      _cache.values
          .where(
            (lead) =>
                _visible(lead) &&
                lead.name.toLowerCase().contains(query.toLowerCase()),
          )
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  @override
  Future<LeadPage> list({required int page, required String query}) =>
      _serial(() async {
        if (!online) {
          final local = _cached(query);
          return LeadPage(
            local.skip((page - 1) * 20).take(20).toList(),
            local.length > page * 20,
            fromCache: true,
          );
        }
        try {
          final response = await remote.fetch(page: page, query: query);
          _checkSession();
          final leads = response.items.where(_visible).toList();
          for (final lead in leads) {
            if (!_queue.containsKey(lead.id)) _cache[lead.id] = lead;
          }
          await _persist();
          final results = <String, Lead>{};
          if (page == 1) {
            for (final m in _queue.values) {
              if (m.lead.name.toLowerCase().contains(query.toLowerCase())) {
                results[m.lead.id] = m.lead;
              }
            }
          }
          for (final lead in leads) {
            final local = _queue[lead.id]?.lead ?? lead;
            if (local.name.toLowerCase().contains(query.toLowerCase())) {
              results[local.id] = local;
            }
          }
          return LeadPage(results.values.toList(), response.hasMore);
        } catch (e) {
          final failure = ApiFailure.from(e);
          if (failure.kind == FailureKind.offline) {
            final local = _cached(query);
            return LeadPage(
              local.skip((page - 1) * 20).take(20).toList(),
              local.length > page * 20,
              fromCache: true,
            );
          }
          rethrow;
        }
      });

  @override
  Future<Lead> save(LeadDraft draft, {Lead? existing}) => _serial(() async {
    draft.validate();
    final current = existing == null ? null : _cache[existing.id];
    if (existing != null && (current == null || !_visible(current))) {
      throw const ApiFailure(
        FailureKind.forbidden,
        'You cannot edit this lead.',
      );
    }
    if (!LeadPolicy(identity).canSetStatus(draft.status, current?.status)) {
      throw const ApiFailure(
        FailureKind.forbidden,
        'Only managers can set Won or Lost.',
      );
    }
    final owner = LeadPolicy(identity).assigneeFor(current, draft.assignedTo);
    if (!['rep1', 'rep2'].contains(owner)) {
      throw const ApiFailure(
        FailureKind.invalid,
        'Select a sales representative.',
      );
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
    final prior = _queue[lead.id];
    _cache[lead.id] = lead;
    _queue[lead.id] = OutboxMutation(lead, prior?.create ?? current == null);
    try {
      await _persist();
    } catch (_) {
      if (current == null) {
        _cache.remove(lead.id);
      } else {
        _cache[lead.id] = current;
      }
      if (prior == null) {
        _queue.remove(lead.id);
      } else {
        _queue[lead.id] = prior;
      }
      rethrow;
    }
    _notify();
    return lead;
  });

  @override
  Future<void> sync() => _serial(() async {
    if (!online || _queue.isEmpty) return;
    String? message;
    for (final item in _queue.values.toList()) {
      _checkSession();
      if (!online) break;
      final lead = item.lead;
      try {
        final server = item.create
            ? await remote.create(lead)
            : await remote.update(lead);
        _checkSession();
        // If a create was accepted before an uncertain retry, POST returns existing.
        // Apply any newer local values with the returned server version.
        if (item.create &&
            (server.name != lead.name ||
                server.company != lead.company ||
                server.phone != lead.phone ||
                server.status != lead.status)) {
          final updated = await remote.update(lead, version: server.version);
          _checkSession();
          _cache[lead.id] = updated;
        } else {
          _cache[lead.id] = server;
        }
        _queue.remove(lead.id);
        await _persist();
      } on DioException catch (e) {
        _checkSession();
        if (e.response?.statusCode == 409 &&
            e.response?.data is Map &&
            (e.response!.data as Map)['current'] is Map) {
          final server = LeadDto.fromJson(
            Map<String, dynamic>.from(
              (e.response!.data as Map)['current'] as Map,
            ),
          ).entity;
          _cache[lead.id] = server;
          _queue.remove(lead.id);
          await _persist();
          message = 'A conflicting edit was replaced with the server version.';
          continue;
        }
        message = '${ApiFailure.from(e).message} Change kept in queue.';
        break;
      }
    }
    _notify(message);
  });

  @override
  Future<void> close() async {
    _closed = true;
    await _tail;
    await _events.close();
  }
}
