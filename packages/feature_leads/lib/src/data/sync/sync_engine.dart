import 'package:dio/dio.dart';

import '../../domain/domain.dart';
import '../models/lead_dto.dart';
import '../models/outbox_mutation.dart';
import '../datasources/lead_remote_data_source.dart';

sealed class SyncOutcome {
  const SyncOutcome();
}

final class SyncAccepted extends SyncOutcome {
  const SyncAccepted(this.lead, {this.conflict = false});
  final Lead lead;
  final bool conflict;
}

final class SyncRetry extends SyncOutcome {
  const SyncRetry(this.reason);
  final String reason;
}

final class SyncRejected extends SyncOutcome {
  const SyncRejected(this.reason);
  final String reason;
}

/// Handles only transport and classification; does not own the persistent cache.
class SyncEngine {
  const SyncEngine(this.remote);
  final LeadRemoteDataSource remote;
  Future<SyncOutcome> submit(OutboxMutation item) async {
    final lead = item.lead;
    try {
      final server = item.create
          ? await remote.create(lead)
          : await remote.update(lead);
      // A repeated POST may acknowledge an older local draft with the same UUID.
      if (item.create &&
          (server.name != lead.name ||
              server.company != lead.company ||
              server.phone != lead.phone ||
              server.status != lead.status)) {
        return SyncAccepted(await remote.update(lead, version: server.version));
      }
      return SyncAccepted(server);
    } on DioException catch (error) {
      final code = error.response?.statusCode;
      final data = error.response?.data;
      if (code == 409 && data is Map && data['current'] is Map) {
        try {
          final server = LeadDto.fromJson(
            Map<String, dynamic>.from(data['current'] as Map),
          ).entity;
          return SyncAccepted(server, conflict: true);
        } catch (_) {
          return const SyncRejected(
            'Conflict response did not contain a valid lead.',
          );
        }
      }
      // 401 may indicate a session transition; 408/429 are retryable.
      if (code == null ||
          code >= 500 ||
          code == 401 ||
          code == 408 ||
          code == 429) {
        return const SyncRetry(
          'Connection or server unavailable. Change kept for retry.',
        );
      }
      if (code >= 400 && code < 500) {
        return SyncRejected(
          'Server rejected this change (HTTP $code). Edit to retry.',
        );
      }
      return const SyncRetry(
        'Unexpected server response. Change kept for retry.',
      );
    }
  }
}
