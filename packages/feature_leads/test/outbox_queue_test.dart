import 'package:feature_leads/feature_leads.dart';
import 'package:feature_leads/src/data/sync/outbox_queue.dart';
import 'package:flutter_test/flutter_test.dart';

Lead lead(String id, String name, {int version = 0}) => Lead(
  id: id,
  name: name,
  company: 'Retail',
  phone: '9876543210',
  status: LeadStatus.newLead,
  assignedTo: 'rep1',
  version: version,
  updatedAt: DateTime.utc(2026),
);
void main() {
  test('coalesces create and edit, preserving the create flag', () {
    final q = OutboxQueue();
    q.enqueue(lead('a', 'First'), create: true);
    q.enqueue(lead('a', 'Edited'), create: false);
    expect(q.pending.length, 1);
    expect(q.pending['a']!.create, isTrue);
    expect(q.pending['a']!.lead.name, 'Edited');
  });
  test('ack of old mutation preserves newer draft and rebases version', () {
    final q = OutboxQueue();
    final sent = q.enqueue(lead('a', 'First'), create: true);
    q.enqueue(lead('a', 'Newer'), create: false);
    final latest = q.acknowledge(sent, lead('a', 'First', version: 1));
    expect(latest.name, 'Newer');
    expect(q.pending['a']!.lead.version, 1);
    expect(q.pending['a']!.create, isFalse);
  });
  test('rejected head is persisted separately and can be corrected', () {
    final q = OutboxQueue();
    final first = q.enqueue(lead('a', 'Invalid'), create: true);
    q.enqueue(lead('b', 'Second'), create: true);
    q.reject(first, '403');
    final restored = OutboxQueue()..restore(q.toJson(), (_) => true);
    expect(restored.pending.keys, ['b']);
    expect(restored.failed.keys, ['a']);
    restored.enqueue(lead('a', 'Corrected'), create: false);
    expect(restored.failed, isEmpty);
    expect(restored.pending['a']!.create, isTrue);
  });
}
