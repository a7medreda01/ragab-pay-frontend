import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/network/dio_client.dart';
import '../models/experience_models.dart';

/// Matches `src/app/experiences/experiences.ts` and `reservations.ts` (Guest + Host).
class ExperienceService {
  ExperienceService(this._dio);
  final Dio _dio;
  static const _uuid = Uuid();

  String _base(bool isHost) => isHost ? '/host/experiences' : '/experiences';

  Future<List<ExperienceActivity>> list({
    int offset = 0,
    bool isHost = false,
    String? city,
    String? category,
  }) async {
    final params = <String, dynamic>{'offset': offset};
    if (!isHost) {
      if (city != null && city.trim().isNotEmpty) params['city'] = city.trim();
      if (category != null && category.isNotEmpty && category != 'all') {
        params['category'] = category;
      }
    }
    final response = await _dio.get<List<dynamic>>(
      _base(isHost),
      queryParameters: params,
    );
    return (response.data ?? const [])
        .map((e) => ExperienceActivity.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<ExperienceActivity> createHostExperience(Map<String, dynamic> payload) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/host/experiences',
      data: payload,
    );
    return ExperienceActivity.fromJson(response.data!);
  }

  Future<ExperienceActivity> updateHostExperience(
    String experienceId,
    Map<String, dynamic> payload,
  ) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/host/experiences/${Uri.encodeComponent(experienceId)}',
      data: payload,
    );
    return ExperienceActivity.fromJson(response.data!);
  }

  Future<ExperienceActivity> setPublication(String experienceId, bool publish) async {
    final response = await _dio.put<Map<String, dynamic>>(
      '/host/experiences/${Uri.encodeComponent(experienceId)}/publication',
      data: publish,
    );
    return ExperienceActivity.fromJson(response.data!);
  }

  Future<List<ExperienceSlot>> schedule(String experienceId, {bool isHost = false}) async {
    final response = await _dio.get<List<dynamic>>(
      '${_base(isHost)}/${Uri.encodeComponent(experienceId)}/schedule',
    );
    return (response.data ?? const [])
        .map((e) => ExperienceSlot.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> addHostSlot({
    required String experienceId,
    required String date,
    required String timeHhMm,
    required int capacity,
    double? specialPrice,
    String? place,
  }) async {
    await _dio.post<void>(
      '/host/experiences/${Uri.encodeComponent(experienceId)}/schedule',
      data: {
        'date': date,
        'time': '$timeHhMm:00',
        'capacity': capacity,
        'specialPrice': specialPrice,
        if (place != null && place.trim().isNotEmpty) 'place': place.trim(),
      },
    );
  }

  Future<void> deleteHostSlot({
    required String experienceId,
    required String slotId,
  }) async {
    await _dio.delete<void>(
      '/host/experiences/${Uri.encodeComponent(experienceId)}/schedule/${Uri.encodeComponent(slotId)}',
    );
  }

  Future<ExperienceEstimate> quote({
    required String activityId,
    required String slotId,
    required int attendees,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/experiences/${Uri.encodeComponent(activityId)}/quote',
      queryParameters: {'slot': slotId, 'attendees': attendees},
    );
    final data = response.data ?? const <String, dynamic>{};
    return ExperienceEstimate(
      activityId: activityId,
      slotId: slotId,
      attendees: attendees,
      subtotal: (data['subtotal'] as num?)?.toDouble() ?? 0,
      serviceFee: (data['serviceFee'] as num?)?.toDouble() ?? 0,
      total: (data['total'] as num?)?.toDouble() ?? 0,
      idempotencyKey: _uuid.v4(),
    );
  }

  Future<void> reserve(ExperienceEstimate estimate) async {
    await _dio.post<void>(
      '/experiences/${Uri.encodeComponent(estimate.activityId)}/reserve',
      data: {
        'id': estimate.idempotencyKey,
        'slot': estimate.slotId,
        'attendees': estimate.attendees,
        'expectedTotal': estimate.total,
      },
    );
  }

  Future<void> redeemHostVoucher(String code) async {
    await _dio.post<void>('/host/experiences/voucher', data: {'code': code});
  }

  Future<List<ExperienceReservation>> listReservations({int offset = 0}) async {
    final response = await _dio.get<List<dynamic>>(
      '/experiences/reservations',
      queryParameters: {'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => ExperienceReservation.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> cancelReservation(String reservationId) async {
    await _dio.post<void>(
      '/experiences/reservations/${Uri.encodeComponent(reservationId)}/cancel',
    );
  }
}

final experienceServiceProvider = Provider<ExperienceService>((ref) {
  return ExperienceService(ref.watch(dioProvider));
});
