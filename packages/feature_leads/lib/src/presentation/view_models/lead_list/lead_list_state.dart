import 'package:equatable/equatable.dart';

import '../../../domain/domain.dart';

enum LeadListStatus { initial, loading, success, failure }

class LeadListState extends Equatable {
  const LeadListState({
    this.items = const [],
    this.query = '',
    this.page = 0,
    this.hasMore = true,
    this.status = LeadListStatus.initial,
    this.offline = false,
    this.fromCache = false,
    this.pending = 0,
    this.pendingIds = const {},
    this.failedIds = const {},
    this.error,
    this.notice,
  });
  final List<Lead> items;
  final String query;
  final int page, pending;
  final LeadListStatus status;
  final bool hasMore, offline, fromCache;
  final Set<String> pendingIds, failedIds;
  final String? error, notice;
  bool get loading => status == LeadListStatus.loading;
  LeadListState copyWith({
    List<Lead>? items,
    String? query,
    int? page,
    bool? hasMore,
    LeadListStatus? status,
    bool? offline,
    bool? fromCache,
    int? pending,
    Set<String>? pendingIds,
    Set<String>? failedIds,
    String? error,
    String? notice,
  }) => LeadListState(
    items: items ?? this.items,
    query: query ?? this.query,
    page: page ?? this.page,
    hasMore: hasMore ?? this.hasMore,
    status: status ?? this.status,
    offline: offline ?? this.offline,
    fromCache: fromCache ?? this.fromCache,
    pending: pending ?? this.pending,
    pendingIds: pendingIds ?? this.pendingIds,
    failedIds: failedIds ?? this.failedIds,
    error: error,
    notice: notice,
  );
  @override
  List<Object?> get props => [
    items,
    query,
    page,
    hasMore,
    status,
    offline,
    fromCache,
    pending,
    pendingIds,
    failedIds,
    error,
    notice,
  ];
}
