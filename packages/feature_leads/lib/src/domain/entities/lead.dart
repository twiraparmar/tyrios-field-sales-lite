enum LeadStatus {
  newLead,
  contacted,
  qualified,
  won,
  lost;

  String get wire => this == newLead ? 'new' : name;
  String get label => wire[0].toUpperCase() + wire.substring(1);
  bool get terminal => this == won || this == lost;
  static LeadStatus parse(String value) =>
      values.firstWhere((s) => s.wire == value);
}

class Lead {
  const Lead({
    required this.id,
    required this.name,
    required this.company,
    required this.phone,
    required this.status,
    required this.assignedTo,
    required this.version,
    required this.updatedAt,
  });
  final String id, name, company, phone, assignedTo;
  final LeadStatus status;
  final int version;
  final DateTime updatedAt;
}
