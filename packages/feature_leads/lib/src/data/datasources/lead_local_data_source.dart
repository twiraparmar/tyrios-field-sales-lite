import 'package:core_storage/core_storage.dart';

class LeadLocalDataSource {
  const LeadLocalDataSource(this.store);
  final SnapshotStore store;
  Future<Map<String, dynamic>?> read(String scope) => store.read(scope);
  Future<void> write(String scope, Map<String, dynamic> snapshot) =>
      store.write(scope, snapshot);
}
