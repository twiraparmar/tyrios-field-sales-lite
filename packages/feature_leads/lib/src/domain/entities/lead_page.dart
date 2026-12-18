import 'lead.dart';

class LeadPage {
  const LeadPage(
    this.items,
    this.hasMore, {
    this.fromCache = false,
    this.notice,
  });
  final List<Lead> items;
  final bool hasMore;
  final bool fromCache;
  final String? notice;
}
