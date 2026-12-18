import 'dart:async';

import 'package:feature_leads/feature_leads.dart';

/// Owns periodic sync independently of session and presentation state.
class SyncCoordinator {
  SyncCoordinator(this.online);
  final bool Function() online;
  LeadSessionRepository? _repository;
  Timer? _timer;
  bool _running = false;
  void attach(LeadSessionRepository repository) {
    detach();
    _repository = repository;
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => trigger());
    trigger();
  }

  void detach() {
    _timer?.cancel();
    _timer = null;
    _repository = null;
  }

  Future<void> trigger() async {
    final repository = _repository;
    if (_running || repository == null || !online()) return;
    _running = true;
    try {
      await SyncLeads(repository)();
    } catch (_) {
      // Closing a session invalidates its repository. Durable queue handles retry.
    } finally {
      _running = false;
    }
  }
}
