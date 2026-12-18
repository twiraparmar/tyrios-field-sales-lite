import '../entities/lead_actor.dart';

import '../entities/lead.dart';

/// Shared business policy for permission decisions; the server enforces it too.
class LeadPolicy {
  const LeadPolicy(this.identity);
  final LeadActor identity;
  bool get isManager => identity.isManager;
  bool canAccess(Lead lead) => isManager || lead.assignedTo == identity.id;
  bool canSetStatus(LeadStatus status, LeadStatus? previous) =>
      isManager || !status.terminal || status == previous;
  List<LeadStatus> availableStatuses(LeadStatus? previous) =>
      LeadStatus.values.where((s) => canSetStatus(s, previous)).toList();
  // Demo team membership belongs to policy, not the widgets or repositories.
  static const representatives = {'rep1': 'Sales rep 1', 'rep2': 'Sales rep 2'};
  bool validAssignee(String id) => representatives.containsKey(id);
  String get defaultAssignee =>
      isManager ? representatives.keys.first : identity.id;
  String assigneeFor(Lead? existing, String requested) =>
      existing?.assignedTo ?? (isManager ? requested : identity.id);
}
