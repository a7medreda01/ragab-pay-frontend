import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/booking_service.dart';
import '../../../data/services/negotiation_service.dart';
import '../../../shared/widgets/cairo_date_picker.dart';
import '../../../shared/widgets/state_views.dart';
import '../../payments/widgets/checkout_actions_widget.dart';

/// Matches `src/app/catalog/booking-form/booking-form.ts` & `.html`:
/// - Check-in / Check-out Gregorian Cairo date pickers + guests + optional coupon code
/// - `POST /bookings/quote` -> if available & signed in, auto-reserves via `POST /bookings`
///   with per-attempt UUID `Idempotency-Key` and `Expected-Total` header
/// - Handles HTTP 412 (`booking.priceChanged`, resets attempt & quote) and 409 (`booking.datesUnavailable`)
/// - Checks `GET /negotiations/enabled/:id` so guests can submit a price offer (`POST /negotiations`)
/// - Embeds [CheckoutActionsWidget] for held bookings so guests can complete simulated payment right away
class BookingFormWidget extends ConsumerStatefulWidget {
  const BookingFormWidget({
    super.key,
    required this.listing,
  });

  final Listing listing;

  @override
  ConsumerState<BookingFormWidget> createState() => _BookingFormWidgetState();
}

class _BookingFormWidgetState extends ConsumerState<BookingFormWidget> {
  static const _uuid = Uuid();

  final _couponCtrl = TextEditingController();
  final _offerCtrl = TextEditingController();

  late final String _todayIso;
  String? _checkIn;
  String? _checkOut;
  int _guests = 1;
  String _pricePeriod = 'Night';

  bool _saving = false;
  bool _negotiable = false;
  String? _errorKey;
  BookingQuote? _quote;
  BookingReceipt? _receipt;
  Set<String> _unavailableDates = const {};

  StayRequest? _attemptStay;
  String? _attemptIdempotencyKey;

  List<String> get _availablePeriods {
    final periods = <String>['Night'];
    if ((widget.listing.weeklyRate ?? 0) > 0) periods.add('Week');
    if ((widget.listing.monthlyRate ?? 0) > 0) periods.add('Month');
    if ((widget.listing.yearlyRate ?? 0) > 0) periods.add('Year');
    return periods;
  }

  String _initialPeriod() {
    final def = widget.listing.defaultPricePeriod;
    if (def != null && _availablePeriods.contains(def)) {
      return def;
    }
    return 'Night';
  }

  @override
  void initState() {
    super.initState();
    _todayIso = CairoTime.todayIso();
    _pricePeriod = _initialPeriod();
    _checkNegotiable();
    _loadAvailability();
  }

  @override
  void didUpdateWidget(covariant BookingFormWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listing.id != widget.listing.id) {
      _quote = null;
      _receipt = null;
      _errorKey = null;
      _attemptStay = null;
      _attemptIdempotencyKey = null;
      _unavailableDates = const {};
      _pricePeriod = _initialPeriod();
      _guests = _guests.clamp(1, widget.listing.guests);
      _checkNegotiable();
      _loadAvailability();
    }
  }

  @override
  void dispose() {
    _couponCtrl.dispose();
    _offerCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAvailability() async {
    try {
      final start = CairoTime.parseIsoDate(_todayIso) ?? DateTime.now().toUtc();
      final end = start.add(const Duration(days: 180));
      final blocked = await ref.read(bookingServiceProvider).availability(
            listingId: widget.listing.id,
            start: _todayIso,
            end: CairoTime.formatIsoDate(end),
          );
      if (mounted) {
        setState(() => _unavailableDates = blocked.toSet());
      }
    } catch (_) {}
  }

  Future<void> _checkNegotiable() async {
    try {
      final enabled = await ref.read(negotiationServiceProvider).isEnabled(widget.listing.id);
      if (mounted) setState(() => _negotiable = enabled);
    } catch (_) {
      if (mounted) setState(() => _negotiable = false);
    }
  }

  void _clearQuote() {
    if (_quote != null || _errorKey != null) {
      setState(() {
        _quote = null;
        _errorKey = null;
      });
    }
  }

  String _periodLabel(String period, I18nState i18n) {
    switch (period) {
      case 'Week':
        return i18n.isArabic ? 'أسبوع' : 'Week';
      case 'Month':
        return i18n.isArabic ? 'شهر' : 'Month';
      case 'Year':
        return i18n.isArabic ? 'سنة' : 'Year';
      default:
        return i18n.text('discover.night');
    }
  }

  double _periodRate(String period) {
    switch (period) {
      case 'Week':
        return widget.listing.weeklyRate ?? widget.listing.nightlyRate;
      case 'Month':
        return widget.listing.monthlyRate ?? widget.listing.nightlyRate;
      case 'Year':
        return widget.listing.yearlyRate ?? widget.listing.nightlyRate;
      default:
        return widget.listing.nightlyRate;
    }
  }

  Future<void> _submitQuoteAndBook() async {
    if (_saving) return;
    if (_checkIn == null || _checkOut == null || _checkOut!.compareTo(_checkIn!) <= 0) {
      setState(() => _errorKey = 'booking.invalidDates');
      return;
    }
    if (_guests < 1 || _guests > widget.listing.guests) {
      setState(() => _errorKey = 'booking.invalidCapacity');
      return;
    }

    final stay = StayRequest(
      listingId: widget.listing.id,
      checkIn: _checkIn!,
      checkOut: _checkOut!,
      guests: _guests,
      couponCode: _couponCtrl.text.trim().isEmpty ? null : _couponCtrl.text.trim(),
      pricePeriod: _pricePeriod,
    );

    if (_attemptStay?.fingerprint != stay.fingerprint) {
      _attemptStay = stay;
      _attemptIdempotencyKey = _uuid.v4();
    }

    setState(() {
      _saving = true;
      _quote = null;
      _errorKey = null;
    });

    try {
      final quote = await ref.read(bookingServiceProvider).quote(stay);
      if (!mounted) return;
      setState(() {
        _quote = quote;
        _saving = false;
      });

      final isSignedIn = ref.read(authProvider).isAuthenticated;
      if (quote.available && isSignedIn) {
        await _reserve(quote);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKey = 'booking.requestError';
        _saving = false;
      });
    }
  }

  Future<void> _reserve(BookingQuote quote) async {
    if (_attemptStay == null || _attemptIdempotencyKey == null || _saving) return;
    setState(() {
      _saving = true;
      _errorKey = null;
    });

    try {
      final receipt = await ref.read(bookingServiceProvider).reserve(
            stay: _attemptStay!,
            idempotencyKey: _attemptIdempotencyKey!,
            expectedTotal: quote.total,
          );
      if (!mounted) return;
      setState(() {
        _receipt = receipt;
        _saving = false;
      });
    } on DioException catch (err) {
      if (!mounted) return;
      final status = err.response?.statusCode;
      if (status == 412) {
        _attemptStay = null;
        _attemptIdempotencyKey = null;
      }
      setState(() {
        if (status == 412) _quote = null;
        _errorKey = status == 412
            ? 'booking.priceChanged'
            : (status == 409 ? 'booking.datesUnavailable' : 'booking.requestError');
        _saving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorKey = 'booking.requestError';
        _saving = false;
      });
    }
  }

  Future<void> _submitOffer() async {
    if (_saving || _attemptStay == null || !(_quote?.available ?? false)) return;
    final proposed = double.tryParse(_offerCtrl.text.trim());
    if (proposed == null || proposed < 1 || proposed > 30000000) {
      setState(() => _errorKey = 'offers.actionError');
      return;
    }

    setState(() {
      _saving = true;
      _errorKey = null;
    });
    try {
      final offer = await ref.read(negotiationServiceProvider).create(_attemptStay!, proposed);
      if (!mounted) return;
      setState(() => _saving = false);
      context.push('/offers/${Uri.encodeComponent(offer.id)}');
    } on DioException catch (err) {
      if (!mounted) return;
      final body = err.response?.data;
      final code = body is Map ? (body['code'] ?? body['error'] ?? '').toString() : '';
      final isBelowMin = code == 'OfferBelowMinimum' ||
          code.toLowerCase().contains('belowminimum') ||
          (body is String && body.contains('OfferBelowMinimum'));
      setState(() {
        _saving = false;
        _errorKey = isBelowMin ? 'offers.belowMinimum' : 'offers.actionError';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _errorKey = 'offers.actionError';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final auth = ref.watch(authProvider);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.bookingCardMobile),
        border: Border.all(color: AppColors.lineCard),
        boxShadow: AppShadows.card,
      ),
      child: _receipt != null
          ? _buildReceiptView(_receipt!, i18n)
          : _buildBookingForm(i18n, auth.isAuthenticated),
    );
  }

  Widget _buildReceiptView(BookingReceipt booking, I18nState i18n) {
    final isHeld = booking.status == 'Held' || booking.status == 'PendingPayment';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                i18n.text('booking.requestRecorded'),
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
            StatusBadge(
              label: i18n.text('trips.status.${booking.status}'),
              tone: StatusBadge.toneForStatus(booking.status),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          isHeld
              ? i18n.text('booking.pendingConfirmation')
              : i18n.text('trips.status.${booking.status}'),
          style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
        ),
        const Divider(height: 22),
        _SummaryRow(
          label: i18n.text('booking.total'),
          value: CairoTime.formatEgp(booking.total, i18n, decimalDigits: 2),
          bold: true,
        ),
        const SizedBox(height: 6),
        _SummaryRow(
          label: i18n.text('booking.reference'),
          value: booking.id,
        ),
        const SizedBox(height: 16),
        if (isHeld) ...[
          CheckoutActionsWidget(
            bookingId: booking.id,
            amount: booking.total,
            title: widget.listing.name,
            onConfirmed: () => context.go('/trips'),
          ),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => context.go('/trips'),
            child: Text(i18n.text('nav.trips')),
          ),
        ),
      ],
    );
  }

  Widget _buildBookingForm(I18nState i18n, bool isSignedIn) {
    final checkOutMin = CairoTime.nextDayIso(_checkIn ?? _todayIso);
    final periods = _availablePeriods;
    final activeRate = _periodRate(_pricePeriod);
    final activeUnit = _periodLabel(_pricePeriod, i18n);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              i18n.text('booking.requestStay'),
              style: const TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
            Text(
              '${CairoTime.formatEgp(activeRate, i18n)} / $activeUnit',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            ),
          ],
        ),
        if (periods.length > 1) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: periods.map((p) {
              final selected = _pricePeriod == p;
              return ChoiceChip(
                selected: selected,
                selectedColor: AppColors.verifiedBg,
                label: Text(
                  '${_periodLabel(p, i18n)} · ${CairoTime.formatEgp(_periodRate(p), i18n)}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? AppColors.blue : AppColors.ink,
                  ),
                ),
                onSelected: _saving
                    ? null
                    : (_) {
                        if (_pricePeriod != p) {
                          setState(() => _pricePeriod = p);
                          _clearQuote();
                        }
                      },
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: CairoDatePickerField(
                label: i18n.text('booking.checkIn'),
                value: _checkIn,
                minIso: _todayIso,
                required: true,
                enabled: !_saving,
                disabledDates: _unavailableDates,
                onChanged: (val) {
                  setState(() {
                    _checkIn = val;
                    if (_checkOut != null &&
                        val != null &&
                        _checkOut!.compareTo(val) <= 0) {
                      _checkOut = null;
                    }
                  });
                  _clearQuote();
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CairoDatePickerField(
                label: i18n.text('booking.checkOut'),
                value: _checkOut,
                minIso: checkOutMin,
                required: true,
                enabled: !_saving,
                disabledDates: _unavailableDates,
                onChanged: (val) {
                  setState(() => _checkOut = val);
                  _clearQuote();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Guests stepper
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${i18n.text('booking.guests')} (1–${widget.listing.guests})',
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
            Row(
              children: [
                IconButton(
                  onPressed: !_saving && _guests > 1
                      ? () {
                          setState(() => _guests--);
                          _clearQuote();
                        }
                      : null,
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                Text(
                  '$_guests',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
                IconButton(
                  onPressed: !_saving && _guests < widget.listing.guests
                      ? () {
                          setState(() => _guests++);
                          _clearQuote();
                        }
                      : null,
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),

        TextField(
          controller: _couponCtrl,
          enabled: !_saving,
          maxLength: 30,
          textDirection: TextDirection.ltr,
          onChanged: (_) => _clearQuote(),
          decoration: InputDecoration(
            labelText: i18n.text('booking.coupon'),
            counterText: '',
          ),
        ),
        const SizedBox(height: 14),

        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _saving ? null : _submitQuoteAndBook,
            child: Text(
              i18n.text(_saving ? 'booking.sending' : 'booking.submit'),
            ),
          ),
        ),

        if (_quote != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.canvas,
              borderRadius: AppRadius.buttonRadius,
              border: Border.all(color: AppColors.lineCard),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SummaryRow(
                  label: i18n.text('booking.subtotal'),
                  value: CairoTime.formatEgp(_quote!.subtotal, i18n, decimalDigits: 2),
                ),
                const SizedBox(height: 6),
                _SummaryRow(
                  label: i18n.text('booking.serviceFee'),
                  value: CairoTime.formatEgp(_quote!.serviceFee, i18n, decimalDigits: 2),
                ),
                if (_quote!.discount > 0) ...[
                  const SizedBox(height: 6),
                  _SummaryRow(
                    label: i18n.text('booking.discount'),
                    value: '-${CairoTime.formatEgp(_quote!.discount, i18n, decimalDigits: 2)}',
                  ),
                ],
                const Divider(height: 18),
                _SummaryRow(
                  label: i18n.text('booking.total'),
                  value: CairoTime.formatEgp(_quote!.total, i18n, decimalDigits: 2),
                  bold: true,
                ),
                const SizedBox(height: 12),
                if (!_quote!.available)
                  Text(
                    i18n.text('booking.datesUnavailable'),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.errorText,
                    ),
                  )
                else if (!isSignedIn)
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => context.push(
                        '/account/login?returnUrl=${Uri.encodeComponent('/stay/${widget.listing.id}')}',
                      ),
                      child: Text(i18n.text('booking.signInToBook')),
                    ),
                  )
                else if (_negotiable) ...[
                  const Divider(height: 20),
                  TextField(
                    controller: _offerCtrl,
                    enabled: !_saving,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: i18n.text('offers.amount'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _saving ? null : _submitOffer,
                      child: Text(i18n.text('offers.create')),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        if (_errorKey != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.errorBg,
              borderRadius: AppRadius.buttonRadius,
              border: Border.all(color: AppColors.errorBorder),
            ),
            child: Text(
              i18n.text(_errorKey!),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppColors.errorText,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final String value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: bold ? 14.5 : 13.5,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            color: bold ? AppColors.ink : AppColors.muted,
          ),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: bold ? 15.5 : 13.5,
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              color: bold ? AppColors.navy : AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
