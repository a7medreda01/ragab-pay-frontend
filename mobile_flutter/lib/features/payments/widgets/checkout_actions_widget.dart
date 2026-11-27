import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/services/payment_gateway.dart';
import '../screens/payment_simulation_screen.dart';

/// Drop-in checkout action widget wired through [PaymentGateway] & [paymentCapabilitiesProvider].
/// - Checks `GET /api/v1/payments/capabilities`
/// - When `capabilities.simulation` is true, opens [PaymentSimulationScreen]
/// - When `capabilities.simulation` is false, displays a clear unavailability notice
/// - Emits [onConfirmed] ONLY after the backend confirms payment via fresh API re-fetch
class CheckoutActionsWidget extends ConsumerWidget {
  const CheckoutActionsWidget({
    super.key,
    required this.bookingId,
    this.isExperience = false,
    this.amount,
    this.title,
    this.onConfirmed,
  });

  final String bookingId;
  final bool isExperience;
  final double? amount;
  final String? title;
  final VoidCallback? onConfirmed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final i18n = ref.watch(i18nProvider);
    final capsAsync = ref.watch(paymentCapabilitiesProvider);

    return capsAsync.when(
      loading: () => const SizedBox(
        height: AppSpacing.minTapTarget,
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.blue),
          ),
        ),
      ),
      error: (_, __) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.errorBg,
          borderRadius: AppRadius.buttonRadius,
          border: Border.all(color: AppColors.errorBorder),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                i18n.text('payments.error'),
                style: const TextStyle(fontSize: 13, color: AppColors.errorText),
              ),
            ),
            TextButton(
              onPressed: () => ref.invalidate(paymentCapabilitiesProvider),
              child: Text(i18n.text('state.retry')),
            ),
          ],
        ),
      ),
      data: (caps) {
        if (!caps.simulation) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warningBg,
              borderRadius: AppRadius.buttonRadius,
            ),
            child: Text(
              i18n.isArabic
                  ? 'الدفع التجريبي غير مفعّل حالياً على الخادم. يرجى مراجعة إعدادات الدفع.'
                  : 'Simulated checkout is currently disabled on the server. Please check payment settings.',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.warningText,
              ),
            ),
          );
        }

        return SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: () async {
              final confirmed = await Navigator.of(context).push<bool>(
                MaterialPageRoute<bool>(
                  builder: (_) => PaymentSimulationScreen(
                    targetId: bookingId,
                    isExperience: isExperience,
                    amount: amount,
                    title: title,
                  ),
                ),
              );
              if (confirmed == true) {
                onConfirmed?.call();
              }
            },
            icon: const Icon(Icons.payment_rounded, size: 18),
            label: Text(i18n.text('trips.simulatePayment')),
          ),
        );
      },
    );
  }
}
