import '../../../domain/domain.dart';

sealed class LeadListEvent {
  const LeadListEvent();
}

class LoadLeads extends LeadListEvent {
  const LoadLeads({this.query, this.more = false});
  final String? query;
  final bool more;
}

class LeadsChanged extends LeadListEvent {
  const LeadsChanged(this.status);
  final SyncStatus status;
}
