import 'dart:io';

import 'package:core_storage/core_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

void main() {
  test('Hive snapshots survive a box reopen and logout clears data', () async {
    final dir = await Directory.systemTemp.createTemp('tyrios_test_');
    Hive.init(dir.path);
    try {
      var box = await Hive.openBox<String>('leads');
      await HiveSnapshotStore(box).write('rep1:rep', {
        'leads': [],
        'queue': [
          {'id': 'queued'},
        ],
      });
      await box.close();
      box = await Hive.openBox<String>('leads');
      final store = HiveSnapshotStore(box);
      final value = await store.read('rep1:rep');
      expect((value!['queue'] as List).single['id'], 'queued');
      expect(await store.read('rep2:rep'), isNull);
      await store.clear();
      expect(await store.read('rep1:rep'), isNull);
    } finally {
      await Hive.close();
      await dir.delete(recursive: true);
    }
  });
}
