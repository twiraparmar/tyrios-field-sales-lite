import 'dart:async';

import 'package:feature_leads/feature_leads.dart';

class FakeLeads implements LeadRepository {
  final events = StreamController<SyncStatus>.broadcast();
  bool fail = false;
  @override
  bool online = true;
  @override
  final identity = const LeadActor('manager', LeadRole.manager);
  @override
  Stream<SyncStatus> get changes => events.stream;
  @override
  int get pending => 0;
  @override
  Set<String> get pendingIds => {};
  @override
  Set<String> get failedIds => {};
  @override
  Future<LeadPage> cached({required int page, required String query}) =>
      list(page: page, query: query);
  @override
  Future<LeadPage> list({required int page, required String query}) async {
    if (fail) throw const LeadUnavailableFailure('Server unavailable');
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
