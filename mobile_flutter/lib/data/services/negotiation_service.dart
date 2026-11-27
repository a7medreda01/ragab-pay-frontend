import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/booking_models.dart';
import '../models/negotiation_models.dart';

/// Matches `src/app/core/bookings/negotiation-api.ts`.
class NegotiationService {
  NegotiationService(this._dio);
  final Dio _dio;

  Future<bool> isEnabled(String listingId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/negotiations/enabled/${Uri.encodeComponent(listingId)}',
    );
    return response.data?['enabled'] == true;
  }

  Future<OfferSetting> getSettings(String listingId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/negotiations/settings/${Uri.encodeComponent(listingId)}',
    );
    return OfferSetting.fromJson(response.data ?? const {});
  }

  Future<void> saveSettings(String listingId, OfferSetting setting) async {
    await _dio.put<void>(
      '/negotiations/settings/${Uri.encodeComponent(listingId)}',
      data: setting.toJson(),
    );
  }

  Future<Offer> create(StayRequest stay, double subtotal) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/negotiations',
      data: {...stay.toJson(), 'subtotal': subtotal},
    );
    return Offer.fromJson(response.data!);
  }

  Future<List<Offer>> list({int offset = 0}) async {
    final response = await _dio.get<List<dynamic>>(
      '/negotiations',
      queryParameters: {'offset': offset},
    );
    return (response.data ?? const [])
        .map((e) => Offer.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<Offer> getById(String offerId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/negotiations/${Uri.encodeComponent(offerId)}',
    );
    return Offer.fromJson(response.data!);
  }

  Future<Offer> respond({
    required Offer offer,
    required String action,
    double? subtotal,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/negotiations/${Uri.encodeComponent(offer.id)}/respond',
      data: {
        'action': action,
        'version': offer.version,
        if (subtotal != null) 'subtotal': subtotal,
      },
    );
    return Offer.fromJson(response.data!);
  }

  /// Creates / confirms the booking hold for an accepted offer so the guest can pay.
  Future<Offer> proceedToPayment(String offerId) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/negotiations/${Uri.encodeComponent(offerId)}/checkout',
      data: const {},
    );
    return Offer.fromJson(response.data!);
  }

  Future<List<OfferMessage>> messages(String offerId, {int? before}) async {
    final response = await _dio.get<List<dynamic>>(
      '/negotiations/${Uri.encodeComponent(offerId)}/messages',
      queryParameters: before == null ? null : {'before': before},
    );
    return (response.data ?? const [])
        .map((e) => OfferMessage.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  Future<OfferMessage> sendMessage(String offerId, String text) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/negotiations/${Uri.encodeComponent(offerId)}/messages',
      data: {'text': text},
    );
    return OfferMessage.fromJson(response.data!);
  }
}

final negotiationServiceProvider = Provider<NegotiationService>((ref) {
  return NegotiationService(ref.watch(dioProvider));
});
