import '../../domain/entities/lead.dart';

/// Wire / persistence mapping belongs to the data layer, not the entity.
class LeadDto {
  const LeadDto(this.entity);
  final Lead entity;
  factory LeadDto.fromJson(Map<String, dynamic> json) => LeadDto(
    Lead(
      id: json['id'] as String,
      name: json['name'] as String,
      company: json['company'] as String,
      phone: json['phone'] as String,
      status: LeadStatus.parse(json['status'] as String),
      assignedTo: json['assignedTo'] as String,
      version: json['version'] as int,
      updatedAt: DateTime.parse(json['updatedAt'] as String),
    ),
  );
  Map<String, dynamic> toJson() => {
    'id': entity.id,
    'name': entity.name,
    'company': entity.company,
    'phone': entity.phone,
    'status': entity.status.wire,
    'assignedTo': entity.assignedTo,
    'version': entity.version,
    'updatedAt': entity.updatedAt.toUtc().toIso8601String(),
  };
}
