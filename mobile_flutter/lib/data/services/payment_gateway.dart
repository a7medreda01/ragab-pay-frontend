import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../models/booking_models.dart';
import '../models/experience_models.dart';
import '../models/payment_models.dart';

/// Swappable payment gateway interface so Paymob can replace the simulation
/// implementation later without changing any screen or widget.
abstract class PaymentGateway {
  /// Reads backend capabilities from `GET /api/v1/payments/capabilities`.
  Future<PaymentCapabilities> getCapabilities({bool forceRefresh = false});

  /// Executes payment for a stay booking or experience reservation.
  Future<CheckoutResult> pay({
    required String targetId,
    required bool isExperience,
    String? phone,
  });

  /// Verifies authoritative paid/confirmed status directly from the backend API
  /// after payment rather than trusting UI state alone.
  Future<bool> verifyConfirmedFromBackend({
    required String targetId,
    required bool isExperience,
  });
}

/// Simulation implementation calling the real backend `/simulate` endpoints:
/// - `POST /api/v1/payments/:id/simulate` (stay bookings)
/// - `POST /api/v1/experiences/reservations/:id/simulate` (experience reservations)
class SimulationPaymentGateway implements PaymentGateway {
  SimulationPaymentGateway(this._dio);

  final Dio _dio;
  PaymentCapabilities? _cachedCapabilities;

  @override
  Future<PaymentCapabilities> getCapabilities({bool forceRefresh = false}) async {
    if (!forceRefresh && _cachedCapabilities != null) {
      return _cachedCapabilities!;
    }
    final response = await _dio.get<Map<String, dynamic>>('/payments/capabilities');
    _cachedCapabilities = PaymentCapabilities.fromJson(response.data ?? const {});
    return _cachedCapabilities!;
  }

  @override
  Future<CheckoutResult> pay({
    required String targetId,
    required bool isExperience,
    String? phone,
  }) async {
    final encodedId = Uri.encodeComponent(targetId);
    final path = isExperience
        ? '/experiences/reservations/$encodedId/simulate'
        : '/payments/$encodedId/simulate';
    final response = await _dio.post<Map<String, dynamic>>(path, data: const {});
    return CheckoutResult.fromJson(response.data ?? const {'state': 'Paid'});
  }

  @override
  Future<bool> verifyConfirmedFromBackend({
    required String targetId,
    required bool isExperience,
  }) async {
    if (isExperience) {
      final response = await _dio.get<List<dynamic>>(
        '/experiences/reservations',
        queryParameters: {'offset': 0},
      );
      final rows = (response.data ?? const [])
          .map((e) => ExperienceReservation.fromJson(e as Map<String, dynamic>));
      for (final row in rows) {
        if (row.id == targetId) return row.isConfirmed;
      }
      return false;
    } else {
      final response = await _dio.get<List<dynamic>>(
        '/bookings',
        queryParameters: {'offset': 0, 'limit': 50},
      );
      final rows = (response.data ?? const [])
          .map((e) => BookingReceipt.fromJson(e as Map<String, dynamic>));
      for (final row in rows) {
        if (row.id == targetId) return row.isConfirmed;
      }
      return false;
    }
  }
}

final paymentGatewayProvider = Provider<PaymentGateway>((ref) {
  return SimulationPaymentGateway(ref.watch(dioProvider));
});

final paymentCapabilitiesProvider = FutureProvider<PaymentCapabilities>((ref) {
  return ref.watch(paymentGatewayProvider).getCapabilities();
});
