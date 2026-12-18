/// Cache and outbox are written together in a single durable snapshot.
abstract interface class SnapshotStore {
  Future<Map<String, dynamic>?> read(String scope);
  Future<void> write(String scope, Map<String, dynamic> snapshot);
  Future<void> clear();
}
