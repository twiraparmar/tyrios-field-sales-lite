import 'package:dio/dio.dart';

import '../../domain/domain.dart';
import '../models/lead_dto.dart';

class LeadRemoteDataSource {
  const LeadRemoteDataSource(this.api);
  final Dio api;

  Future<LeadPage> fetch({required int page, required String query}) async {
    final response = await api.get<Map<String, dynamic>>(
      '/leads',
      queryParameters: {'page': page, 'q': query},
    );
    final data = response.data!;
    return LeadPage(
      (data['items'] as List)
          .map(
            (e) => LeadDto.fromJson(Map<String, dynamic>.from(e as Map)).entity,
          )
          .toList(),
      data['hasMore'] as bool,
    );
  }

  Future<Lead> create(Lead lead) async {
    final response = await api.post<Map<String, dynamic>>(
      '/leads',
      data: LeadDto(lead).toJson(),
    );
    return LeadDto.fromJson(response.data!).entity;
  }

  Future<Lead> update(Lead lead, {int? version}) async {
    final response = await api.patch<Map<String, dynamic>>(
      '/leads/${lead.id}',
      data: {
        ...LeadDto(lead).toJson(),
        if (version != null) 'version': version,
      },
    );
    return LeadDto.fromJson(response.data!).entity;
  }
}
