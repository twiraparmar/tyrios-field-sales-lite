import 'package:dio/dio.dart';

enum FailureKind {
  offline,
  unauthorized,
  forbidden,
  invalid,
  conflict,
  server,
  unknown,
}

class ApiFailure implements Exception {
  const ApiFailure(this.kind, this.message);
  final FailureKind kind;
  final String message;
  @override
  String toString() => message;

  static ApiFailure from(Object error) {
    if (error is ApiFailure) return error;
    if (error is DioException) {
      return switch (error.response?.statusCode ?? 0) {
        401 => const ApiFailure(
          FailureKind.unauthorized,
          'Please sign in again.',
        ),
        403 => const ApiFailure(
          FailureKind.forbidden,
          'You do not have permission.',
        ),
        400 || 422 => const ApiFailure(
          FailureKind.invalid,
          'Check the supplied details.',
        ),
        409 => const ApiFailure(
          FailureKind.conflict,
          'This lead changed on the server.',
        ),
        >= 500 => const ApiFailure(
          FailureKind.server,
          'Server unavailable. Please retry.',
        ),
        _ => switch (error.type) {
          DioExceptionType.connectionError ||
          DioExceptionType.connectionTimeout ||
          DioExceptionType.receiveTimeout ||
          DioExceptionType.sendTimeout => const ApiFailure(
            FailureKind.offline,
            'No connection. Please try again.',
          ),
          _ => const ApiFailure(FailureKind.unknown, 'Something went wrong.'),
        },
      };
    }
    return const ApiFailure(FailureKind.unknown, 'Something went wrong.');
  }
}
