import 'package:core_network/core_network.dart';
import 'package:core_network/testing.dart';
import 'package:mock_backend/mock_backend.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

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

  test('refresh 500 keeps tokens and permits another refresh', () async {
    final initial = session.tokens!;
    var fail = true;
    auth.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (fail && options.path == '/auth/refresh') {
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 500),
                type: DioExceptionType.badResponse,
              ),
            );
          } else {
            handler.next(options);
          }
        },
      ),
    );
    now = now.add(const Duration(seconds: 61));
    await expectLater(
      api.get<dynamic>('/leads'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          500,
        ),
      ),
    );
    expect(store.value!.refresh, initial.refresh);
    expect(session.identity!.id, 'rep1');
    fail = false;
    expect((await api.get<dynamic>('/leads')).statusCode, 200);
    expect(session.tokens!.refresh, isNot(initial.refresh));
  });

  test('retry once when retried resource also returns 401', () async {
    var attempts = 0;
    api.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.path == '/leads') {
            attempts++;
            handler.reject(
              DioException(
                requestOptions: options,
                response: Response(requestOptions: options, statusCode: 401),
                type: DioExceptionType.badResponse,
              ),
              true,
            );
          } else {
            handler.next(options);
          }
        },
      ),
    );
    await expectLater(api.get<dynamic>('/leads'), throwsA(isA<DioException>()));
    expect(mock.refreshCalls, 1);
    expect(attempts, 2);
    expect(session.identity, isNotNull);
  });

  test('wrong password has a specific failure', () async {
    await expectLater(
      AuthRepository(auth, session).login('rep1@tyrios.test', 'wrong'),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.message,
          'message',
          'Incorrect email or password.',
        ),
      ),
    );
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
