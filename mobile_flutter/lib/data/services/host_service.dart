import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/booking_models.dart';
import '../models/listing_models.dart';

/// Matches Host endpoints from `listing-management.ts`, `listing-calendar.ts`,
/// `host/bookings/bookings.ts`, `host/bookings/booking-detail.ts`,
/// `host/earnings/earnings.ts`, and `payout-api.ts`.
class HostService {
  HostService(this._dio);
  final Dio _dio;

  Future<List<ManagedListing>> listListings() async {
    final response = await _dio.get<List<dynamic>>('/host/listings');
    return (response.data ?? const [])
        .map((e) => ManagedListing.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> createListing(ListingDraft draft) async {
    await _dio.post<void>('/host/listings', data: draft.toJson());
  }

  Future<void> updateListing(String listingId, ListingDraft draft) async {
    await _dio.put<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}',
      data: draft.toJson(),
    );
  }

  Future<void> setPublication(String listingId, bool publish) async {
    await _dio.put<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/publication',
      data: publish,
      options: Options(headers: const {'X-Ragab-Action': 'publication'}),
    );
  }

  Future<void> uploadListingImage(String listingId, File imageFile) async {
    final formData = FormData.fromMap({
      'image': await MultipartFile.fromFile(imageFile.path),
    });
    await _dio.post<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/image',
      data: formData,
    );
  }

  Future<ListingCalendarData> getCalendar({
    required String listingId,
    required String from,
    required String to,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/host/listings/${Uri.encodeComponent(listingId)}/calendar',
      queryParameters: {'from': from, 'to': to},
    );
    return ListingCalendarData.fromJson(response.data ?? const {});
  }

  Future<ListingCalendarData> blockDates({
    required String listingId,
    required String from,
    required String to,
  }) async {
    await _dio.put<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/calendar/blocks',
      data: {'from': from, 'to': to},
    );
    return getCalendar(listingId: listingId, from: from, to: to);
  }

  Future<ListingCalendarData> unblockDates({
    required String listingId,
    required String from,
    required String to,
  }) async {
    await _dio.delete<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/calendar/blocks',
      queryParameters: {'from': from, 'to': to},
    );
    return getCalendar(listingId: listingId, from: from, to: to);
  }

  Future<ListingCalendarData> setCustomRate({
    required String listingId,
    required String from,
    required String to,
    required double rate,
  }) async {
    await _dio.put<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/calendar/rates',
      data: {'from': from, 'to': to, 'rate': rate},
    );
    return getCalendar(listingId: listingId, from: from, to: to);
  }

  Future<ListingCalendarData> removeCustomRate({
    required String listingId,
    required String from,
    required String to,
  }) async {
    await _dio.delete<void>(
      '/host/listings/${Uri.encodeComponent(listingId)}/calendar/rates',
      queryParameters: {'from': from, 'to': to},
    );
    return getCalendar(listingId: listingId, from: from, to: to);
  }

  Future<List<HostBooking>> listHostBookings({
    int offset = 0,
    String range = 'upcoming',
    String language = 'ar',
    String listingId = '',
    String bookingId = '',
  }) async {
    final response = await _dio.get<List<dynamic>>(
      '/host/bookings',
      queryParameters: {
        'offset': offset,
        'range': range,
        'language': language,
        if (listingId.isNotEmpty) 'listingId': listingId,
        if (bookingId.isNotEmpty) 'bookingId': bookingId,
      },
    );
    return (response.data ?? const [])
        .map((e) => HostBooking.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<void> acceptBooking(String bookingId) async {
    await _dio.post<void>(
      '/host/bookings/${Uri.encodeComponent(bookingId)}/accept',
      data: const {},
    );
  }

  Future<List<HostBalance>> getEarnings() async {
    final response = await _dio.get<List<dynamic>>('/host/earnings');
    return (response.data ?? const [])
        .map((e) => HostBalance.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<EarningLedgerItem>> getEarningsLedger({int offset = 0}) async {
    final response = await _dio.get<List<dynamic>>(
      '/host/earnings/ledger',
      queryParameters: {'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => EarningLedgerItem.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<List<Payout>> listPayouts({int offset = 0}) async {
    final response = await _dio.get<List<dynamic>>(
      '/host/payouts',
      queryParameters: {'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => Payout.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<Payout> requestPayout({
    required String requestId,
    required double amount,
    required String method,
    required String destination,
    bool simulation = false,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/host/payouts',
      data: {
        'requestId': requestId,
        'simulation': simulation,
        'expectedAmount': amount,
        'amount': amount,
        'method': method,
        'destination': destination,
      },
    );
    return Payout.fromJson(response.data!);
  }
}

final hostServiceProvider = Provider<HostService>((ref) {
  return HostService(ref.watch(dioProvider));
});
