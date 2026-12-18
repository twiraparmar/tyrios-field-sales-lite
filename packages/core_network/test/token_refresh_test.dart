import 'package:core_network/core_network.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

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

void main() {
  late DateTime now;
  late MockApi mock;
  late Session session;
  late Dio api, auth;
  late MemoryTokens store;
  setUp(() async {
    now = DateTime.utc(2026, 1, 1);
    mock = MockApi(online: () => true, failureRate: 0, clock: () => now);
    store = MemoryTokens();
    session = Session(store);
    auth = Dio(BaseOptions(baseUrl: 'https://mock.test'))
      ..httpClientAdapter = MockAdapter(mock, latency: Duration.zero);
    api = Dio(BaseOptions(baseUrl: 'https://mock.test'))
      ..httpClientAdapter = MockAdapter(mock, latency: Duration.zero);
    api.interceptors.add(RefreshInterceptor(api, auth, session));
    await AuthRepository(auth, session).login('rep1@tyrios.test', 'Pass@123');
  });
  tearDown(() async {
    api.close();
    auth.close();
    await session.dispose();
  });

  test(
    'five expired requests share one refresh and retry successfully',
    () async {
      final old = session.tokens!.access;
      now = now.add(const Duration(seconds: 61));
      final results = await Future.wait(
        List.generate(5, (_) => api.get<Map<String, dynamic>>('/leads')),
      );
      expect(results.every((r) => r.statusCode == 200), isTrue);
      expect(mock.refreshCalls, 1);
      expect(session.tokens!.access, isNot(old));
      expect(store.value!.access, session.tokens!.access);
    },
  );

  test('refresh rejection clears session and persisted tokens', () async {
    await session.set(
      Tokens(session.tokens!.access, 'invalid'),
      expectedGeneration: session.generation,
    );
    now = now.add(const Duration(seconds: 61));
    await expectLater(api.get<dynamic>('/leads'), throwsA(isA<DioException>()));
    expect(session.identity, isNull);
    expect(store.value, isNull);
    expect(mock.refreshCalls, 1);
  });

  test('session restores without a fresh login', () async {
    final restored = Session(store);
    await restored.restore();
    expect(restored.identity!.id, 'rep1');
    expect(restored.identity!.role, Role.rep);
    await restored.dispose();
  });

  test('mock limits rep visibility and manager can paginate team', () async {
    final rep = await api.get<Map<String, dynamic>>(
      '/leads',
      queryParameters: {'page': 1},
    );
    expect((rep.data!['items'] as List).length, 15);
    await session.logout();
    await AuthRepository(
      auth,
      session,
    ).login('manager@tyrios.test', 'Pass@123');
    final first = await api.get<Map<String, dynamic>>(
      '/leads',
      queryParameters: {'page': 1},
    );
    final second = await api.get<Map<String, dynamic>>(
      '/leads',
      queryParameters: {'page': 2},
    );
    expect((first.data!['items'] as List).length, 20);
    expect((second.data!['items'] as List).length, 10);
    expect(first.data!['hasMore'], true);
    expect(second.data!['hasMore'], false);
  });
}
