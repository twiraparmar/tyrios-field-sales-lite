import 'dart:async';

import 'package:dio/dio.dart';

import '../models/session_tokens.dart';
import '../services/session_service.dart';

/// Separate auth Dio avoids recursive interception. All concurrent 401s share a future.
class RefreshInterceptor extends Interceptor {
  RefreshInterceptor(this.api, this.auth, this.session, {this.onRefresh});
  final Dio api;
  final Dio auth;
  final Session session;
  final void Function()? onRefresh;
  Future<Tokens?>? _refresh;
  int? _refreshGeneration;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final tokens = session.tokens;
    if (options.extra['retried'] == true &&
        options.extra['sessionGeneration'] != session.generation) {
      handler.reject(
        DioException(
          requestOptions: options,
          type: DioExceptionType.cancel,
          error: 'Session ended',
        ),
      );
      return;
    }
    options.extra['sessionGeneration'] = session.generation;
    if (tokens != null) {
      options.headers['Authorization'] = 'Bearer ${tokens.access}';
    }
    handler.next(options);
  }

  Future<Tokens?> _renew(int generation) async {
    try {
      final refresh = session.tokens?.refresh;
      if (refresh == null) return null;
      final response = await auth.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refresh},
      );
      final tokens = Tokens.fromJson(response.data!);
      if (session.generation != generation) return null;
      await session.set(tokens, expectedGeneration: generation);
      if (session.generation != generation) return null;
      onRefresh?.call();
      return tokens;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if ((status == 401 || status == 403) &&
          session.generation == generation) {
        await session.logout();
        return null;
      }
      // A temporary failure is not proof that the refresh credential is invalid.
      rethrow;
    }
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final generation = options.extra['sessionGeneration'] as int?;
    if (err.response?.statusCode != 401 ||
        options.extra['retried'] == true ||
        session.tokens == null ||
        generation == null ||
        generation != session.generation) {
      handler.next(err);
      return;
    }
    try {
      final failed = options.headers['Authorization'];
      Tokens? renewed = session.tokens;
      if (failed == 'Bearer ${renewed!.access}') {
        if (_refresh == null || _refreshGeneration != generation) {
          _refreshGeneration = generation;
          final future = _renew(generation);
          _refresh = future;
          unawaited(
            future.then<void>(
              (_) {
                if (identical(_refresh, future)) _refresh = null;
              },
              onError: (Object _, StackTrace __) {
                if (identical(_refresh, future)) _refresh = null;
              },
            ),
          );
        }
        renewed = await _refresh;
      }
      if (renewed == null || session.generation != generation) {
        handler.next(err);
        return;
      }
      options.extra['retried'] = true;
      options.headers['Authorization'] = 'Bearer ${renewed.access}';
      final response = await api.fetch<dynamic>(options);
      handler.resolve(response);
    } on DioException catch (error) {
      handler.next(error);
    } catch (_) {
      handler.next(err);
    }
  }
}
