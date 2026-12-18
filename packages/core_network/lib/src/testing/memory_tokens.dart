import '../contracts/token_store.dart';
import '../models/session_tokens.dart';

/// In-memory token store for deterministic tests only.
class MemoryTokens implements TokenStore {
  Tokens? value;
  @override
  Future<Tokens?> read() async => value;
  @override
  Future<void> write(Tokens tokens) async {
    value = tokens;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}
