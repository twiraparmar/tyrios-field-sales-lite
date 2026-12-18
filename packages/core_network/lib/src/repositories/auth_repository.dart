import 'package:dio/dio.dart';

import '../models/session_tokens.dart';
import '../services/session_service.dart';
import '../failures/api_failure.dart';

class AuthRepository {
  AuthRepository(this.auth, this.session);
  final Dio auth;
  final Session session;
  Future<void> login(String email, String password) async {
    final generation = session.generation;
    try {
      final response = await auth.post<Map<String, dynamic>>(
        '/auth/token',
        data: {'email': email.trim(), 'password': password},
      );
      final tokens = Tokens.fromJson(response.data!);
      await session.set(tokens, expectedGeneration: generation, announce: true);
    } catch (e) {
      throw ApiFailure.from(e);
    }
  }
}
