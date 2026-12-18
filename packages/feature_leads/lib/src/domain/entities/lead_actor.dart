enum LeadRole { representative, manager }

class LeadActor {
  const LeadActor(this.id, this.role);
  final String id;
  final LeadRole role;
  bool get isManager => role == LeadRole.manager;
}
