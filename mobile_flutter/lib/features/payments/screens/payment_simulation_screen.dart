import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/payment_models.dart';
import '../../../data/services/payment_gateway.dart';
import '../../../shared/widgets/state_views.dart';

enum _PaymentStage { form, processing, verifiedSuccess, failure }

/// In-app simulated payment checkout screen replacing Paymob WebView for now.
/// - Lets the guest pick Card / Mobile Wallet / Fawry (UI-only selection) with mock fields
/// - Displays an active checkout countdown timer
/// - On "Pay", calls the REAL backend simulation endpoint via [PaymentGateway]:
///   - Stay booking: `POST /api/v1/payments/:id/simulate`
///   - Experience: `POST /api/v1/experiences/reservations/:id/simulate`
/// - Re-fetches authoritative booking status from backend (`GET /api/v1/bookings` or
///   `GET /api/v1/experiences/reservations`) before declaring confirmed success.
class PaymentSimulationScreen extends ConsumerStatefulWidget {
  const PaymentSimulationScreen({
    super.key,
    required this.targetId,
    this.isExperience = false,
    this.amount,
    this.title,
  });

  final String targetId;
  final bool isExperience;
  final double? amount;
  final String? title;

  @override
  ConsumerState<PaymentSimulationScreen> createState() =>
      _PaymentSimulationScreenState();
}

class _PaymentSimulationScreenState
    extends ConsumerState<PaymentSimulationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cardNumberCtrl = TextEditingController(text: '4242 4242 4242 4242');
  final _cardHolderCtrl = TextEditingController(text: 'RAGAB PAY GUEST');
  final _expiryCtrl = TextEditingController(text: '12/28');
  final _cvvCtrl = TextEditingController(text: '123');
  final _walletPhoneCtrl = TextEditingController(text: '+201001234567');

  SimulatedPaymentMethod _method = SimulatedPaymentMethod.card;
  _PaymentStage _stage = _PaymentStage.form;
  String? _errorMessage;
  int _remainingSeconds = 600; // 10-minute checkout session timer
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() => _remainingSeconds = 0);
      } else {
        setState(() => _remainingSeconds--);
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _cardNumberCtrl.dispose();
    _cardHolderCtrl.dispose();
    _expiryCtrl.dispose();
    _cvvCtrl.dispose();
    _walletPhoneCtrl.dispose();
    super.dispose();
  }

  String get _formattedTimer {
    final mins = (_remainingSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _submitPayment() async {
    if (_stage == _PaymentStage.processing) return;
    if (_method != SimulatedPaymentMethod.fawry &&
        !(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final i18n = ref.read(i18nProvider);
    final gateway = ref.read(paymentGatewayProvider);

    setState(() {
      _stage = _PaymentStage.processing;
      _errorMessage = null;
    });

    try {
      // 1. Verify backend simulation capability is actually enabled.
      final caps = await gateway.getCapabilities(forceRefresh: true);
      if (!caps.simulation) {
        if (!mounted) return;
        setState(() {
          _stage = _PaymentStage.failure;
          _errorMessage = i18n.isArabic
              ? 'محاكاة الدفع غير مفعّلة على الخادم حالياً.'
              : 'Simulated payment is currently disabled on the server.';
        });
        return;
      }

      // Brief processing delay so the payment processing animation feels realistic.
      await Future<void>.delayed(const Duration(milliseconds: 900));

      // 2. Call the real backend /simulate endpoint to confirm the booking.
      await gateway.pay(
        targetId: widget.targetId,
        isExperience: widget.isExperience,
        phone: _method == SimulatedPaymentMethod.wallet
            ? _walletPhoneCtrl.text.trim()
            : null,
      );

      // 3. Re-fetch booking state from backend API (never trust UI state alone).
      final confirmed = await gateway.verifyConfirmedFromBackend(
        targetId: widget.targetId,
        isExperience: widget.isExperience,
      );

      if (!mounted) return;
      if (confirmed) {
        _countdownTimer?.cancel();
        setState(() => _stage = _PaymentStage.verifiedSuccess);
      } else {
        setState(() {
          _stage = _PaymentStage.failure;
          _errorMessage = i18n.text('payments.pending');
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _stage = _PaymentStage.failure;
        _errorMessage = i18n.text('payments.error');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final isAr = i18n.isArabic;

    return Directionality(
      textDirection: i18n.direction,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          title: Text(isAr ? 'إتمام الدفع التجريبي' : 'Simulated Checkout'),
          leading: IconButton(
            onPressed: _stage == _PaymentStage.processing
                ? null
                : () => Navigator.of(context).pop(_stage == _PaymentStage.verifiedSuccess),
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
        ),
        body: AnimatedSwitcher(
          duration: AppMotion.standard,
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          child: switch (_stage) {
            _PaymentStage.form => _buildCheckoutForm(i18n),
            _PaymentStage.processing => _buildProcessingView(i18n),
            _PaymentStage.verifiedSuccess => _buildSuccessView(i18n),
            _PaymentStage.failure => _buildFailureView(i18n),
          },
        ),
      ),
    );
  }

  Widget _buildCheckoutForm(I18nState i18n) {
    final isAr = i18n.isArabic;
    return ListView(
      key: const ValueKey('form'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        // Order Summary & Session Timer Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  StatusBadge(
                    label: isAr ? 'بوابة دفع تجريبية' : 'Test Payment Gateway',
                    tone: StatusTone.verified,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const AppIcon(AppIconName.clock, size: 16, color: AppColors.warningText),
                      const SizedBox(width: 6),
                      Text(
                        _formattedTimer,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.warningText,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (widget.title != null && widget.title!.isNotEmpty) ...[
                Text(
                  widget.title!,
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                '${isAr ? 'رقم الحجز' : 'Booking ID'}: ${widget.targetId}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
              ),
              if (widget.amount != null) ...[
                const Divider(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isAr ? 'المبلغ المستحق' : 'Amount due',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.muted,
                      ),
                    ),
                    Text(
                      CairoTime.formatEgp(widget.amount!, i18n),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.navy,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 18),

        // Payment Method Selector (UI Only)
        Text(
          isAr ? 'اختر طريقة الدفع' : 'Select payment method',
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MethodOptionCard(
                selected: _method == SimulatedPaymentMethod.card,
                icon: Icons.credit_card_rounded,
                label: isAr ? 'بطاقة بنكية' : 'Card',
                onTap: () => setState(() => _method = SimulatedPaymentMethod.card),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MethodOptionCard(
                selected: _method == SimulatedPaymentMethod.wallet,
                icon: Icons.account_balance_wallet_outlined,
                label: isAr ? 'محفظة إلكترونية' : 'Wallet',
                onTap: () => setState(() => _method = SimulatedPaymentMethod.wallet),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MethodOptionCard(
                selected: _method == SimulatedPaymentMethod.fawry,
                icon: Icons.receipt_long_rounded,
                label: isAr ? 'فوري' : 'Fawry',
                onTap: () => setState(() => _method = SimulatedPaymentMethod.fawry),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Method-specific mock inputs
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
          ),
          child: Form(
            key: _formKey,
            child: switch (_method) {
              SimulatedPaymentMethod.card => _buildCardInputs(isAr),
              SimulatedPaymentMethod.wallet => _buildWalletInputs(isAr),
              SimulatedPaymentMethod.fawry => _buildFawryPreview(isAr),
            },
          ),
        ),
        const SizedBox(height: 12),

        Text(
          isAr
              ? 'بيانات البطاقة/المحفظة تجريبية للعرض فقط؛ الضغط على "ادفع الآن" يؤكد الحجز مباشرة عبر خادم التجربة.'
              : 'Payment fields are for simulation display only; tapping Pay confirms the booking directly on the backend.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 18),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: _remainingSeconds > 0 ? _submitPayment : null,
            icon: const Icon(Icons.lock_outline_rounded, size: 18),
            label: Text(
              widget.amount != null
                  ? (isAr
                      ? 'ادفع ${CairoTime.formatEgp(widget.amount!, i18n)}'
                      : 'Pay ${CairoTime.formatEgp(widget.amount!, i18n)}')
                  : (isAr ? 'ادفع الآن' : 'Pay now'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCardInputs(bool isAr) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: _cardNumberCtrl,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d\s]'))],
          decoration: InputDecoration(
            labelText: isAr ? 'رقم البطاقة (تجريبي)' : 'Card number (test)',
            hintText: '4242 4242 4242 4242',
          ),
          validator: (v) {
            final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
            if (digits.length < 12) {
              return isAr ? 'أدخل رقم بطاقة تجريبي صحيح' : 'Enter a valid test card number';
            }
            return null;
          },
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _cardHolderCtrl,
          decoration: InputDecoration(
            labelText: isAr ? 'الاسم على البطاقة' : 'Cardholder name',
          ),
          validator: (v) =>
              (v ?? '').trim().length < 2 ? (isAr ? 'أدخل الاسم' : 'Enter name') : null,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextFormField(
                controller: _expiryCtrl,
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: isAr ? 'تاريخ الانتهاء' : 'Expiry (MM/YY)',
                  hintText: '12/28',
                ),
                validator: (v) => (v ?? '').trim().length < 4
                    ? (isAr ? 'مطلوب' : 'Required')
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: _cvvCtrl,
                textDirection: TextDirection.ltr,
                keyboardType: TextInputType.number,
                obscureText: true,
                maxLength: 4,
                decoration: InputDecoration(
                  labelText: 'CVV',
                  counterText: '',
                ),
                validator: (v) => (v ?? '').trim().length < 3
                    ? (isAr ? 'مطلوب' : 'Required')
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWalletInputs(bool isAr) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextFormField(
          controller: _walletPhoneCtrl,
          textDirection: TextDirection.ltr,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(
            labelText: isAr ? 'رقم المحفظة الإلكترونية' : 'Mobile wallet number',
            hintText: '+201001234567',
          ),
          validator: (v) {
            final clean = (v ?? '').trim();
            if (clean.length < 10) {
              return isAr ? 'أدخل رقم هاتف صحيح' : 'Enter a valid mobile number';
            }
            return null;
          },
        ),
        const SizedBox(height: 10),
        Text(
          isAr
              ? 'يدعم فودافون كاش / اتصالات كاش / أورنج كاش / محفظة البنك (محاكاة فورية).'
              : 'Supports Vodafone Cash / Etisalat Cash / Orange Cash / Bank Wallet (instant simulation).',
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _buildFawryPreview(bool isAr) {
    final pseudoRef = widget.targetId.hashCode.abs().toString().padLeft(9, '7').substring(0, 9);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isAr ? 'الرقم المرجعي التجريبي لفوري' : 'Simulated Fawry reference code',
          style: const TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
          decoration: BoxDecoration(
            color: AppColors.surfaceSubtle,
            borderRadius: AppRadius.buttonRadius,
            border: Border.all(color: AppColors.line),
          ),
          child: Text(
            pseudoRef,
            textAlign: TextAlign.center,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              letterSpacing: 3,
              color: AppColors.navy,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          isAr
              ? 'اضغط على زر الدفع لمحاكاة تأكيد السداد الفوري عبر فوري.'
              : 'Tap Pay below to simulate instant Fawry settlement confirmation.',
          style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _buildProcessingView(I18nState i18n) {
    final isAr = i18n.isArabic;
    return Center(
      key: const ValueKey('processing'),
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 58,
              height: 58,
              child: CircularProgressIndicator(
                strokeWidth: 4,
                color: AppColors.blue,
              ),
            ),
            const SizedBox(height: 22),
            Text(
              isAr ? 'جاري تنفيذ الدفع والتحقق من الحجز…' : 'Processing payment & verifying booking…',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isAr
                  ? 'نؤكد حالة الحجز مباشرة من الخادم لضمان التسجيل.'
                  : 'Confirming authoritative booking status directly from the server.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessView(I18nState i18n) {
    final isAr = i18n.isArabic;
    return Center(
      key: const ValueKey('success'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.4, end: 1.0),
                duration: const Duration(milliseconds: 420),
                curve: Curves.elasticOut,
                builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    color: AppColors.successBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: AppIcon(AppIconName.check, size: 36, color: AppColors.successText),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                isAr ? 'تم تأكيد الدفع والحجز بنجاح' : 'Payment & Booking Confirmed',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                isAr
                    ? 'تم التحقق من حالة الحجز المؤكدة من الخادم بنجاح.'
                    : 'Your confirmed booking status has been verified from the backend.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: Text(isAr ? 'تم' : 'Done'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFailureView(I18nState i18n) {
    final isAr = i18n.isArabic;
    return Center(
      key: const ValueKey('failure'),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.errorBorder),
            boxShadow: AppShadows.card,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: const BoxDecoration(
                  color: AppColors.errorBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.close_rounded,
                  size: 36,
                  color: AppColors.errorText,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isAr ? 'تعذّر إتمام الدفع' : 'Payment Failed',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppColors.errorText,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ?? i18n.text('payments.error'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: Text(isAr ? 'إغلاق' : 'Close'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => setState(() => _stage = _PaymentStage.form),
                      child: Text(i18n.text('state.retry')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MethodOptionCard extends StatelessWidget {
  const _MethodOptionCard({
    required this.selected,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final bool selected;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.buttonRadius,
      child: AnimatedContainer(
        duration: AppMotion.fast,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.surfaceTint : AppColors.surface,
          borderRadius: AppRadius.buttonRadius,
          border: Border.all(
            color: selected ? AppColors.blue : AppColors.line,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: selected ? AppColors.blue : AppColors.muted),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? AppColors.blue : AppColors.ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
