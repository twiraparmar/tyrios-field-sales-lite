import 'package:feature_leads/feature_leads.dart';

class SessionState {
  const SessionState({
    this.repository,
    this.busy = false,
    this.error,
    this.demoOffline = false,
  });
  final LeadSessionRepository? repository;
  final bool busy, demoOffline;
  final String? error;
}
