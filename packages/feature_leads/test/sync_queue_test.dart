import 'dart:convert';
import 'dart:async';

import 'package:core_network/core_network.dart';
import 'package:core_network/testing.dart';
import 'package:mock_backend/mock_backend.dart';
import 'package:core_storage/core_storage.dart';
import 'package:dio/dio.dart';
import 'package:feature_leads/feature_leads.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements SnapshotStore {
  final data = <String, String>{};
  @override
  Future<Map<String, dynamic>?> read(String scope) async => data[scope] == null
      ? null
      : Map<String, dynamic>.from(jsonDecode(data[scope]!) as Map);
  @override
  Future<void> write(String scope, Map<String, dynamic> snapshot) async {
    data[scope] = jsonEncode(snapshot);
  }

  @override
  Future<void> clear() async => data.clear();
}

void main() {
  late bool online;
  late MockApi mock;
  late Dio api, auth;
  late Session session;
  late MemoryStore store;
  late LeadRepositoryImpl repo;
  LeadRepositoryImpl makeRepo() => LeadRepositoryImpl(
    api: api,
    store: store,
    identity: session.identity!,
    isOnline: () => online,
    sessionActive: () => session.identity != null,
  );
  const draft = LeadDraft(
    name: 'Test Customer',
    company: 'Karnataka Retail',
    phone: '9876543210',
    status: LeadStatus.newLead,
    assignedTo: 'rep1',
  );

  setUp(() async {
    online = true;
    mock = MockApi(online: () => online, failureRate: 0);
    store = MemoryStore();
    session = Session(MemoryTokens());
    auth = Dio(BaseOptions(baseUrl: 'https://mock.test'))
      ..httpClientAdapter = MockAdapter(mock, latency: Duration.zero);
    api = Dio(BaseOptions(baseUrl: 'https://mock.test'))
      ..httpClientAdapter = MockAdapter(mock, latency: Duration.zero);
    api.interceptors.add(RefreshInterceptor(api, auth, session));
    await AuthRepository(auth, session).login('rep1@tyrios.test', 'Pass@123');
    repo = makeRepo();
  });
  tearDown(() async {
    await repo.close();
    api.close();
    auth.close();
    await session.dispose();
  });

  test('offline creation survives repository restart and syncs once', () async {
    await repo.list(page: 1, query: '');
    online = false;
    final lead = await repo.save(draft);
    expect(repo.pending, 1);
    await repo.close();
    repo = makeRepo();
    final cached = await repo.list(page: 1, query: 'Test Customer');
    expect(cached.items.single.id, lead.id);
    expect(repo.pending, 1);
    online = true;
    await repo.sync();
    await repo.sync();
    expect(repo.pending, 0);
    expect(mock.leads.length, 31);
    expect(mock.leads[lead.id]!['version'], 1);
    // Retrying the same UUID is idempotent at the API boundary.
    await api.post<dynamic>('/leads', data: LeadDto(lead).toJson());
    expect(mock.leads.length, 31);
  });

  test(
    '500 mid queue preserves failed attempt and later entries for retry',
    () async {
      online = false;
      final first = await repo.save(draft);
      final second = await repo.save(draft);
      final third = await repo.save(draft);
      var fail = true;
      api.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (fail &&
                options.method == 'POST' &&
                (options.data as Map)['id'] == second.id) {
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
      online = true;
      await repo.sync();
      expect(mock.leads.containsKey(first.id), isTrue);
      expect(repo.pendingIds, {second.id, third.id});
      fail = false;
      await repo.sync();
      expect(repo.pending, isZero);
      expect(mock.leads.length, 33);
    },
  );

  test(
    'permanent 403 is retained separately and never blocks later entries',
    () async {
      online = false;
      final first = await repo.save(draft);
      final second = await repo.save(draft);
      api.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (options.method == 'POST' &&
                (options.data as Map)['id'] == first.id) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 403),
                  type: DioExceptionType.badResponse,
                ),
              );
            } else {
              handler.next(options);
            }
          },
        ),
      );
      online = true;
      await repo.sync();
      expect(repo.pending, isZero);
      expect(repo.failedIds, {first.id});
      expect(mock.leads.containsKey(second.id), isTrue);
      await repo.close();
      repo = makeRepo();
      online = false;
      await repo.list(page: 1, query: '');
      expect(repo.failedIds, {first.id});
    },
  );

  test('server 500 uses a cached page instead of losing list', () async {
    final initial = await repo.list(page: 1, query: '');
    api.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          if (options.method == 'GET') {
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
    final cached = await repo.list(page: 1, query: '');
    expect(cached.fromCache, isTrue);
    expect(
      cached.items.map((l) => l.id),
      unorderedEquals(initial.items.map((l) => l.id)),
    );
  });

  test(
    'save during in-flight sync does not wait or lose newer local draft',
    () async {
      online = false;
      final lead = await repo.save(draft);
      final entered = Completer<void>(), release = Completer<void>();
      api.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) async {
            if (options.method == 'POST') {
              entered.complete();
              await release.future;
            }
            handler.next(options);
          },
        ),
      );
      online = true;
      final syncing = repo.sync();
      await entered.future;
      await repo
          .save(
            LeadDraft(
              name: 'Newer',
              company: 'Retail',
              phone: '9876543210',
              status: LeadStatus.contacted,
              assignedTo: 'rep1',
            ),
            existing: lead,
          )
          .timeout(const Duration(seconds: 2));
      release.complete();
      await syncing;
      expect(repo.pending, 1);
      await repo.sync();
      expect(repo.pending, 0);
      expect(mock.leads[lead.id]!['name'], 'Newer');
    },
  );

  test('offline edit coalesces into unsent create', () async {
    online = false;
    final original = await repo.save(draft);
    await repo.save(
      const LeadDraft(
        name: 'Updated',
        company: 'Retail',
        phone: '9876543210',
        status: LeadStatus.contacted,
        assignedTo: 'rep1',
      ),
      existing: original,
    );
    expect(repo.pending, 1);
    online = true;
    await repo.sync();
    expect(mock.leads[original.id]!['name'], 'Updated');
    expect(mock.leads.length, 31);
  });

  test('409 uses server version and drops conflicting mutation', () async {
    final original = (await repo.list(page: 1, query: '')).items.first;
    online = false;
    await repo.save(draft, existing: original);
    mock.leads[original.id]!['version'] = 2;
    mock.leads[original.id]!['name'] = 'Server edit';
    online = true;
    await repo.sync();
    expect(repo.pending, 0);
    online = false;
    expect(
      (await repo.list(page: 1, query: 'Server edit')).items.single.version,
      2,
    );
  });

  test('rep cannot save a terminal status even when offline', () async {
    online = false;
    await expectLater(
      repo.save(
        const LeadDraft(
          name: 'Test',
          company: 'Retail',
          phone: '9876543210',
          status: LeadStatus.won,
          assignedTo: 'rep1',
        ),
      ),
      throwsA(isA<LeadPermissionFailure>()),
    );
    expect(repo.pending, 0);
  });

  test('rep cannot edit another rep lead', () async {
    final other = LeadDto.fromJson(
      mock.leads.values.firstWhere((l) => l['assignedTo'] == 'rep2'),
    ).entity;
    await expectLater(
      repo.save(draft, existing: other),
      throwsA(isA<LeadPermissionFailure>()),
    );
  });

  test('manager can mark a team lead won', () async {
    await repo.close();
    await session.logout();
    await AuthRepository(
      auth,
      session,
    ).login('manager@tyrios.test', 'Pass@123');
    repo = makeRepo();
    final lead = (await repo.list(page: 1, query: '')).items.first;
    await repo.save(
      LeadDraft(
        name: lead.name,
        company: lead.company,
        phone: lead.phone,
        status: LeadStatus.won,
        assignedTo: lead.assignedTo,
      ),
      existing: lead,
    );
    await repo.sync();
    expect(mock.leads[lead.id]!['status'], 'won');
  });
}
