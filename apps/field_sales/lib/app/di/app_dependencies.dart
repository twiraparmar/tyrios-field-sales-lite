import 'dart:convert';

import 'package:core_network/core_network.dart';
import 'package:mock_backend/mock_backend.dart';
import 'package:core_storage/core_storage.dart';
import 'package:dio/dio.dart';
import 'package:feature_leads/feature_leads.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../../features/auth/presentation/view_models/session_cubit.dart';
import '../config/app_config.dart';
import '../services/network_monitor.dart';

class AppDependencies {
  AppDependencies(this.sessionViewModel);
  final SessionCubit sessionViewModel;

  static Future<AppDependencies> initialize() async {
    await Hive.initFlutter();
    const secure = FlutterSecureStorage();
    const keyName = 'tyrios_cache_key';
    var encodedKey = await secure.read(key: keyName);
    if (encodedKey == null) {
      encodedKey = base64UrlEncode(Hive.generateSecureKey());
      await secure.write(key: keyName, value: encodedKey);
    }
    final box = await Hive.openBox<String>(
      'field_sales_v2',
      encryptionCipher: HiveAesCipher(base64Url.decode(encodedKey)),
    );
    if (await Hive.boxExists('field_sales_v1')) {
      final legacy = await Hive.openBox<String>('field_sales_v1');
      if (box.isEmpty) await box.putAll(legacy.toMap());
      await legacy.deleteFromDisk();
    }
    final store = HiveSnapshotStore(box);
    final session = Session(const SecureTokenStore(secure));
    await session.restore();
    if (session.identity == null) await store.clear();
    final network = NetworkMonitor();
    await network.start();
    final config = AppConfig.current();
    final mock = MockApi(
      online: () => network.online,
      failureRate: config.failureRate,
    );
    final auth = Dio(
      BaseOptions(
        baseUrl: config.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
      ),
    )..httpClientAdapter = MockAdapter(mock);
    final api = Dio(
      BaseOptions(
        baseUrl: config.baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
        sendTimeout: const Duration(seconds: 15),
      ),
    )..httpClientAdapter = MockAdapter(mock);
    api.interceptors.add(
      RefreshInterceptor(
        api,
        auth,
        session,
        onRefresh: () => debugPrint('Access token refreshed successfully'),
      ),
    );
    return AppDependencies(
      SessionCubit(
        session,
        AuthRepository(auth, session),
        (identity, generation) => LeadRepositoryImpl(
          api: api,
          store: store,
          identity: identity,
          isOnline: () => network.online,
          sessionActive: () =>
              session.generation == generation && session.identity != null,
        ),
        store.clear,
        network,
      ),
    );
  }
}
