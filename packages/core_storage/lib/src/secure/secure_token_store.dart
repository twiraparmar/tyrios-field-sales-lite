import 'dart:convert';

import 'package:core_network/core_network.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SecureTokenStore implements TokenStore {
  const SecureTokenStore(this.storage);
  final FlutterSecureStorage storage;
  static const _key = 'tyrios_session';
  @override
  Future<Tokens?> read() async {
    final value = await storage.read(key: _key);
    return value == null
        ? null
        : Tokens.fromJson(Map<String, dynamic>.from(jsonDecode(value) as Map));
  }

  @override
  Future<void> write(Tokens tokens) =>
      storage.write(key: _key, value: jsonEncode(tokens.toJson()));
  @override
  Future<void> clear() => storage.delete(key: _key);
}
