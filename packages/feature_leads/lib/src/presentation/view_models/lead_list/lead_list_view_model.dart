import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/domain.dart';
import 'lead_list_event.dart';
import 'lead_list_state.dart';

class LeadListViewModel extends Bloc<LeadListEvent, LeadListState> {
  LeadListViewModel(this.repository)
    : super(LeadListState(offline: !repository.online)) {
    on<LeadListEvent>(
      _handle,
      transformer: (events, mapper) => events.asyncExpand(mapper),
    );
    _subscription = repository.changes.listen((s) {
      if (!isClosed) add(LeadsChanged(s));
    });
  }
  final LeadRepository repository;
  late final GetLeads _getLeads = GetLeads(repository);
  Identity get identity => repository.identity;
  late final StreamSubscription<SyncStatus> _subscription;
  Future<void> _handle(LeadListEvent event, Emitter<LeadListState> emit) async {
    final more = event is LoadLeads && event.more;
    if (more && (!state.hasMore || state.loading)) return;
    final query = event is LoadLeads ? event.query ?? state.query : state.query;
    final same = query == state.query;
    final previous = same ? state.items : <Lead>[];
    final page = more ? state.page + 1 : 1;
    final notice = event is LeadsChanged ? event.status.message : null;
    emit(
      LeadListState(
        items: previous,
        query: query,
        page: state.page,
        loading: true,
        hasMore: state.hasMore,
        offline: !repository.online,
        pending: repository.pending,
        notice: notice,
      ),
    );
    try {
      final result = await _getLeads(page: page, query: query);
      final combined = <String, Lead>{
        if (more)
          for (final lead in previous) lead.id: lead,
        for (final lead in result.items) lead.id: lead,
      };
      emit(
        LeadListState(
          items: combined.values.toList(),
          query: query,
          page: page,
          hasMore: result.hasMore,
          offline: result.fromCache || !repository.online,
          pending: repository.pending,
          notice: notice,
        ),
      );
    } catch (e) {
      emit(
        LeadListState(
          items: previous,
          query: query,
          page: same ? state.page : 0,
          hasMore: state.hasMore,
          offline: !repository.online,
          pending: repository.pending,
          error: ApiFailure.from(e).message,
          notice: notice,
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await super.close();
  }
}
