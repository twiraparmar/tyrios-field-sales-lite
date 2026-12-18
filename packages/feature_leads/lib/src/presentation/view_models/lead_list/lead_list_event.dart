import '../../../domain/domain.dart';

sealed class LeadListEvent {
  const LeadListEvent();
}

class LoadLeads extends LeadListEvent {
  const LoadLeads({this.query, this.more = false, this.keepPages = false});
  final String? query;
  final bool more, keepPages;
}

class LeadsChanged extends LeadListEvent {
  const LeadsChanged(this.status);
  final SyncStatus status;
}
