import 'package:bloc_test/bloc_test.dart';
import 'package:feature_leads/feature_leads.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/fake_leads.dart';

void main() {
  late FakeLeads repo;
  setUp(() => repo = FakeLeads());
  tearDown(() => repo.events.close());
  blocTest<LeadListBloc, LeadListState>(
    'loads leads then appends the next page',
    build: () => LeadListBloc(repo),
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
  blocTest<LeadListBloc, LeadListState>(
    'search can return an empty result',
    build: () => LeadListBloc(repo),
    act: (bloc) => bloc.add(const LoadLeads(query: 'missing')),
    expect: () => [
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>()
          .having((s) => s.items, 'items', isEmpty)
          .having((s) => s.query, 'query', 'missing'),
    ],
  );
  blocTest<LeadListBloc, LeadListState>(
    'offline state is reflected',
    build: () {
      repo.online = false;
      return LeadListBloc(repo);
    },
    act: (bloc) => bloc.add(const LoadLeads()),
    expect: () => [
      isA<LeadListState>().having((s) => s.loading, 'loading', true),
      isA<LeadListState>().having((s) => s.offline, 'offline', true),
    ],
  );
  blocTest<LeadListBloc, LeadListState>(
    'maps errors for the UI',
    build: () {
      repo.fail = true;
      return LeadListBloc(repo);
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
