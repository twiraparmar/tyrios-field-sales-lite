import '../../domain/domain.dart';
import '../models/outbox_mutation.dart';
import '../models/lead_dto.dart';

/// Insertion-ordered persistent outbox. A failed item is retained for correction,
/// but never blocks later mutations.
class OutboxQueue {
  final pending = <String, OutboxMutation>{};
  final failed = <String, OutboxMutation>{};
  final reasons = <String, String>{};

  OutboxMutation enqueue(Lead lead, {required bool create}) {
    final prior = pending[lead.id] ?? failed[lead.id];
    failed.remove(lead.id);
    reasons.remove(lead.id);
    return pending[lead.id] = OutboxMutation(lead, prior?.create ?? create);
  }

  void reject(OutboxMutation sent, String reason) {
    if (!identical(pending[sent.lead.id], sent)) return;
    pending.remove(sent.lead.id);
    failed[sent.lead.id] = sent;
    reasons[sent.lead.id] = reason;
  }

  /// Keep a newer draft made while an earlier mutation was in flight, rebased
  /// against the acknowledged server version, so it is never overwritten.
  Lead acknowledge(OutboxMutation sent, Lead server) {
    final newer = pending[sent.lead.id];
    if (identical(newer, sent) || newer == null) {
      pending.remove(sent.lead.id);
      return server;
    }
    final rebased = LeadDto.fromJson({
      ...LeadDto(newer.lead).toJson(),
      'version': server.version,
    }).entity;
    pending[sent.lead.id] = OutboxMutation(rebased, false);
    return rebased;
  }

  void restore(Map<String, dynamic> snapshot, bool Function(Lead) visible) {
    pending.clear();
    failed.clear();
    reasons.clear();
    for (final json in (snapshot['queue'] as List? ?? [])) {
      final item = OutboxMutation.fromJson(
        Map<String, dynamic>.from(json as Map),
      );
      if (visible(item.lead)) pending[item.lead.id] = item;
    }
    for (final json in (snapshot['failed'] as List? ?? [])) {
      final item = OutboxMutation.fromJson(
        Map<String, dynamic>.from(json as Map),
      );
      if (visible(item.lead)) {
        failed[item.lead.id] = item;
        reasons[item.lead.id] = json['reason'] as String? ?? 'Change rejected';
      }
    }
  }

  Map<String, dynamic> toJson() => {
    'queue': pending.values.map((m) => m.toJson()).toList(),
    'failed': failed.values
        .map((m) => {...m.toJson(), 'reason': reasons[m.lead.id]})
        .toList(),
  };
}
