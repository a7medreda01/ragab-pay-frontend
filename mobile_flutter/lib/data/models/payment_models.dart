/// Matches `PaymentCapabilities` & `Checkout` from `src/app/core/bookings/payment-api.ts`.
class PaymentCapabilities {
  const PaymentCapabilities({
    required this.paymob,
    required this.simulation,
  });

  final bool paymob;
  final bool simulation;

  factory PaymentCapabilities.fromJson(Map<String, dynamic> json) =>
      PaymentCapabilities(
        paymob: json['paymob'] == true,
        simulation: json['simulation'] == true,
      );
}

class CheckoutResult {
  const CheckoutResult({
    required this.state,
    this.url,
  });

  final String state;
  final String? url;

  bool get isPaid => state == 'Paid' || state == 'Confirmed';

  factory CheckoutResult.fromJson(Map<String, dynamic> json) => CheckoutResult(
        state: (json['state'] ?? '').toString(),
        url: json['url'] as String?,
      );
}

/// UI-only payment method options inside `PaymentSimulationScreen`.
enum SimulatedPaymentMethod {
  card,
  wallet,
  fawry,
}
