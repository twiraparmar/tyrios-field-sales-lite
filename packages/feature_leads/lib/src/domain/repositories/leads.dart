import '../entities/lead_actor.dart';

import '../entities/lead.dart';
import '../entities/lead_draft.dart';
import '../entities/lead_page.dart';
import '../entities/sync_status.dart';

abstract interface class LeadRepository {
  bool get online;
  LeadActor get identity;
  Stream<SyncStatus> get changes;
  Future<LeadPage> cached({required int page, required String query});
  Future<LeadPage> list({required int page, required String query});
  Future<Lead> save(LeadDraft draft, {Lead? existing});
  Future<void> sync();
  int get pending;
  Set<String> get pendingIds;
  Set<String> get failedIds;
}

abstract interface class LeadSessionRepository implements LeadRepository {
  Future<void> close();
}
