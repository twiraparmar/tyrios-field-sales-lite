import '../../../domain/domain.dart';

class LeadListState {
  const LeadListState({
    this.items = const [],
    this.query = '',
    this.page = 0,
    this.hasMore = true,
    this.loading = false,
    this.offline = false,
    this.pending = 0,
    this.error,
    this.notice,
  });
  final List<Lead> items;
  final String query;
  final int page, pending;
  final bool hasMore, loading, offline;
  final String? error, notice;
}
