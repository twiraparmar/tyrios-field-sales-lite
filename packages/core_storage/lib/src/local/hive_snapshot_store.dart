import 'dart:convert';

import 'package:hive/hive.dart';

import '../contracts/snapshot_store.dart';

class HiveSnapshotStore implements SnapshotStore {
  HiveSnapshotStore(this.box);
  final Box<String> box;
  @override
  Future<Map<String, dynamic>?> read(String scope) async {
    final value = box.get(scope);
    return value == null
        ? null
        : Map<String, dynamic>.from(jsonDecode(value) as Map);
  }

  @override
  Future<void> write(String scope, Map<String, dynamic> snapshot) =>
      box.put(scope, jsonEncode(snapshot));
  @override
  Future<void> clear() async {
    await box.clear();
  }
}
