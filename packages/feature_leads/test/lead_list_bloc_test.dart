import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:core_network/core_network.dart';
import 'package:feature_leads/feature_leads.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeLeads implements LeadRepository {
  final events = StreamController<SyncStatus>.broadcast();
  bool fail = false;
  @override
  bool online = true;
  @override
  final identity = const Identity('manager', Role.manager);
  @override
  Stream<SyncStatus> get changes => events.stream;
  @override
  int get pending => 0;
  @override
  Future<LeadPage> list({required int page, required String query}) async {
    if (fail) throw const ApiFailure(FailureKind.server, 'Server unavailable');
    if (query == 'missing') return const LeadPage([], false);
    return LeadPage([
      Lead(
        id: 'lead-$page',
        name: 'Name $page',
        company: 'Retail',
        phone: '9876543210',
        status: LeadStatus.newLead,
        assignedTo: 'rep1',
        version: 1,
        updatedAt: DateTime.utc(2026),
      ),
    ], page == 1);
  }

  @override
  Future<Lead> save(LeadDraft draft, {Lead? existing}) =>
      throw UnimplementedError();
  @override
  Future<void> sync() async {}
}

void main() {
  late FakeLeads repo;
  setUp(() => repo = FakeLeads());
  tearDown(() => repo.events.close());
  blocTest<LeadListViewModel, LeadListState>(
    'loads leads then appends the next page',
    build: () => LeadListViewModel(repo),
    act: (bloc) async {
      final loaded = bloc.stream.firstWhere((s) => !s.loading && s.page == 1);
      bloc.add(const LoadLeads());
      await loaded;
      bloc.add(const LoadLeads(more: true));
    },
    expect: () => [
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>().having((s) => s.items.length, 'count', 1),
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>()
          .having((s) => s.items.length, 'count', 2)
          .having((s) => s.hasMore, 'hasMore', false),
    ],
  );
  blocTest<LeadListViewModel, LeadListState>(
    'search can return an empty result',
    build: () => LeadListViewModel(repo),
    act: (bloc) => bloc.add(const LoadLeads(query: 'missing')),
    expect: () => [
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>()
          .having((s) => s.items, 'items', isEmpty)
          .having((s) => s.query, 'query', 'missing'),
    ],
  );
  blocTest<LeadListViewModel, LeadListState>(
    'offline state is reflected',
    build: () {
      repo.online = false;
      return LeadListViewModel(repo);
    },
    act: (bloc) => bloc.add(const LoadLeads()),
    expect: () => [
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>().having((s) => s.offline, 'offline', true),
    ],
  );
  blocTest<LeadListViewModel, LeadListState>(
    'maps errors for the UI',
    build: () {
      repo.fail = true;
      return LeadListViewModel(repo);
    },
    act: (bloc) => bloc.add(const LoadLeads()),
    expect: () => [
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>().having(
        (s) => s.error,
        'error',
        'Server unavailable',
      ),
    ],
  );
}
