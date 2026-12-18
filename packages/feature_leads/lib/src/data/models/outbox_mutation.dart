import '../../domain/entities/lead.dart';
import 'lead_dto.dart';

class OutboxMutation {
  const OutboxMutation(this.lead, this.create);
  final Lead lead;
  final bool create;
  factory OutboxMutation.fromJson(Map<String, dynamic> json) => OutboxMutation(
    LeadDto.fromJson(Map<String, dynamic>.from(json['lead'] as Map)).entity,
    json['create'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'lead': LeadDto(lead).toJson(),
    'create': create,
  };
}
