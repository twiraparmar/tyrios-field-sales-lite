import 'dart:async';

import '../contracts/token_store.dart';
import '../models/session_tokens.dart';

/// Session lifecycle owns token persistence and invalidates in-flight work on logout.
class Session {
  Session(this.store);
  final TokenStore store;
  final _changes = StreamController<Identity?>.broadcast();
  Stream<Identity?> get changes => _changes.stream;
  Tokens? tokens;
  int generation = 0;
  Identity? get identity => tokens?.identity;
  Future<void> _writes = Future.value();

  Future<void> restore() async {
    try {
      final stored = await store.read();
      if (stored != null) {
        Identity.fromJwt(stored.access); // Validate claims; refresh lazily.
        tokens = stored;
      }
    } catch (_) {
      await store.clear();
    }
  }

  Future<void> set(
    Tokens value, {
    required int expectedGeneration,
    bool announce = false,
  }) {
    final operation = _writes.then((_) async {
      if (generation != expectedGeneration) return;
      await store.write(value);
      if (generation != expectedGeneration) return;
      tokens = value;
      if (announce) _changes.add(value.identity);
    });
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> logout() async {
    generation++;
    tokens = null;
    final operation = _writes.then((_) => store.clear());
    _writes = operation.catchError((Object _) {});
    try {
      await operation;
    } finally {
      _changes.add(null);
    }
  }

  Future<void> dispose() => _changes.close();
}
