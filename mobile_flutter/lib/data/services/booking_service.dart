import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/booking_models.dart';

/// Consolidates `booking-api.ts`, `refund-api.ts` (guest endpoints), and `access-pass-api.ts`.
class BookingService {
  BookingService(this._dio);
  final Dio _dio;

  Future<BookingQuote> quote(StayRequest stay) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/bookings/quote',
      data: stay.toJson(),
    );
    return BookingQuote.fromJson(response.data!);
  }

  /// Returns unavailable ISO date strings (`YYYY-MM-DD`) in `[start, end]`.
  Future<List<String>> availability({
    required String listingId,
    required String start,
    required String end,
  }) async {
    final response = await _dio.get<List<dynamic>>(
      '/bookings/availability',
      queryParameters: {
        'listingId': listingId,
        'start': start,
        'end': end,
      },
    );
    return (response.data ?? const []).map((e) => e.toString()).toList(growable: false);
  }

  Future<BookingReceipt> reserve({
    required StayRequest stay,
    required String idempotencyKey,
    required double expectedTotal,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/bookings',
      data: stay.toJson(),
      options: Options(
        headers: {
          'Idempotency-Key': idempotencyKey,
          'Expected-Total': expectedTotal.toStringAsFixed(2),
        },
      ),
    );
    return BookingReceipt.fromJson(response.data!);
  }

  Future<BookingReceipt> getById(String bookingId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(bookingId)}',
    );
    return BookingReceipt.fromJson(response.data!);
  }

  Future<List<BookingReceipt>> list({required int offset, required int limit}) async {
    final response = await _dio.get<List<dynamic>>(
      '/bookings',
      queryParameters: {'offset': offset, 'limit': limit},
    );
    return (response.data ?? const [])
        .map((e) => BookingReceipt.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<BookingReceipt> cancelUnpaid(String bookingId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(bookingId)}/cancel',
      data: const {},
    );
    return BookingReceipt.fromJson(response.data!);
  }

  Future<Refund> previewRefund(String bookingId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(bookingId)}/refund',
    );
    return Refund.fromJson(response.data!);
  }

  Future<Refund> cancelPaidWithRefund(String bookingId, double amount) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/bookings/${Uri.encodeComponent(bookingId)}/refund',
      data: {'amount': amount},
    );
    return Refund.fromJson(response.data!);
  }

  Future<AccessPass> issueAccessPass(String bookingId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/access-passes/${Uri.encodeComponent(bookingId)}',
    );
    return AccessPass.fromJson(response.data!);
  }

  Future<CheckIn> scanAccessPass(String token) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/access-passes/check-in',
      data: {'token': token},
    );
    return CheckIn.fromJson(response.data!);
  }

  Future<void> revokeAccessPass(String bookingId) async {
    await _dio.post<void>(
      '/access-passes/${Uri.encodeComponent(bookingId)}/revoke',
      data: const {},
    );
  }
}

final bookingServiceProvider = Provider<BookingService>((ref) {
  return BookingService(ref.watch(dioProvider));
});
