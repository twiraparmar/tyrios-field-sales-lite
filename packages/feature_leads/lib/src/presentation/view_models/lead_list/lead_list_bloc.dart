import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/domain.dart';
import 'lead_list_event.dart';
import 'lead_list_state.dart';

/// Acts as the list ViewModel. Search cancels obsolete loads.
class LeadListBloc extends Bloc<LeadListEvent, LeadListState> {
  LeadListBloc(this.repository)
    : super(LeadListState(offline: !repository.online)) {
    on<LoadLeads>(_load, transformer: restartable());
    on<LeadsChanged>(_changed, transformer: restartable());
    _subscription = repository.changes.listen((s) {
      if (!isClosed) add(LeadsChanged(s));
    });
  }
  final LeadRepository repository;
  late final GetLeads _getLeads = GetLeads(repository);
  LeadActor get identity => repository.identity;
  late final StreamSubscription<SyncStatus> _subscription;
  int _request = 0;
  Future<void> _load(LoadLeads event, Emitter<LeadListState> emit) async {
    if (event.more && !state.hasMore) return;
    final request = ++_request;
    final query = event.query ?? state.query;
    final same = query == state.query;
    final previous = same ? state.items : <Lead>[];
    final page = event.more
        ? state.page + 1
        : event.keepPages && same && state.page > 0
        ? state.page
        : 1;
    emit(
      state.copyWith(
        items: previous,
        query: query,
        page: same ? state.page : 0,
        status: LeadListStatus.loading,
        offline: !repository.online,
      ),
    );
    try {
      final gathered = <Lead>[];
      var result = const LeadPage([], false);
      for (var p = event.keepPages ? 1 : page; p <= page; p++) {
        result = await _getLeads(page: p, query: query);
        gathered.addAll(result.items);
        if (emit.isDone || request != _request) return;
        if (!result.hasMore) break;
      }
      if (emit.isDone || request != _request) return;
      final combined = <String, Lead>{
        if (event.more)
          for (final lead in previous) lead.id: lead,
        for (final lead in gathered) lead.id: lead,
      };
      emit(
        state.copyWith(
          items: combined.values.toList(),
          query: query,
          page: page,
          hasMore: result.hasMore,
          status: LeadListStatus.success,
          offline: !repository.online,
          fromCache: result.fromCache,
          pending: repository.pending,
          pendingIds: repository.pendingIds,
          failedIds: repository.failedIds,
          notice: result.notice,
        ),
      );
    } catch (e) {
      if (emit.isDone || request != _request) return;
      emit(
        state.copyWith(
          items: previous,
          query: query,
          status: LeadListStatus.failure,
          offline: !repository.online,
          pending: repository.pending,
          pendingIds: repository.pendingIds,
          failedIds: repository.failedIds,
          error: e is LeadFailure ? e.message : 'Unable to load leads.',
        ),
      );
    }
  }

  Future<void> _changed(LeadsChanged event, Emitter<LeadListState> emit) async {
    final request = _request, query = state.query, page = state.page;
    if (state.loading || page == 0) return;
    try {
      final cached = <String, Lead>{};
      for (var p = 1; p <= page; p++) {
        final result = await repository.cached(page: p, query: query);
        for (final lead in result.items) {
          cached[lead.id] = lead;
        }
      }
      if (emit.isDone || request != _request) return;
      // Preserve the position of the current page instead of jumping back to page one.
      final ordered = <String, Lead>{
        for (final item in state.items)
          if (cached.containsKey(item.id)) item.id: cached.remove(item.id)!,
        ...cached,
      };
      emit(
        state.copyWith(
          items: ordered.values.toList(),
          pending: repository.pending,
          pendingIds: repository.pendingIds,
          failedIds: repository.failedIds,
          notice: event.status.message,
        ),
      );
    } catch (_) {
      // A closed session can invalidate an in-flight cache read.
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await super.close();
  }
}
