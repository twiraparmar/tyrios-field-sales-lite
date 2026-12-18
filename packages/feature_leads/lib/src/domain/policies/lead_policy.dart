import 'package:core_network/core_network.dart';

import '../entities/lead.dart';

/// Shared business policy for permission decisions; the server enforces it too.
class LeadPolicy {
  const LeadPolicy(this.identity);
  final Identity identity;
  bool get isManager => identity.role == Role.manager;
  bool canAccess(Lead lead) => isManager || lead.assignedTo == identity.id;
  bool canSetStatus(LeadStatus status, LeadStatus? previous) =>
      isManager || !status.terminal || status == previous;
  List<LeadStatus> availableStatuses(LeadStatus? previous) =>
      LeadStatus.values.where((s) => canSetStatus(s, previous)).toList();
  String assigneeFor(Lead? existing, String requested) =>
      existing?.assignedTo ?? (isManager ? requested : identity.id);
}
