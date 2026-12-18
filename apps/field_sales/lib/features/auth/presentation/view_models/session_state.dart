import 'package:feature_leads/feature_leads.dart';

class SessionState {
  const SessionState({
    this.repository,
    this.busy = false,
    this.error,
    this.demoOffline = false,
    this.online = true,
  });
  final LeadSessionRepository? repository;
  final bool busy, demoOffline, online;
  final String? error;
}
