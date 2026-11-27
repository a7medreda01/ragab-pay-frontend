import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/models/listing_models.dart';
import '../../../data/services/host_service.dart';
import '../../../shared/widgets/ragab_image.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/host/bookings/booking-detail.ts` (`/host/bookings/:id`):
/// - Loads booking by `?bookingId=&range=all`
/// - Loads associated unit details from `/host/listings`
/// - Allows owner to accept pending booking (`POST /host/bookings/:id/accept`)
class HostBookingDetailScreen extends ConsumerStatefulWidget {
  const HostBookingDetailScreen({super.key, required this.bookingId});

  final String bookingId;

  @override
  ConsumerState<HostBookingDetailScreen> createState() =>
      _HostBookingDetailScreenState();
}

class _HostBookingDetailScreenState
    extends ConsumerState<HostBookingDetailScreen> {
  HostBooking? _booking;
  ManagedListing? _unit;
  bool _loading = true;
  bool _failed = false;
  bool _accepting = false;
  bool _acceptError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(covariant HostBookingDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookingId != widget.bookingId) {
      _load();
    }
  }

  int _nightsCount(HostBooking booking) {
    final start = CairoTime.parseIsoDate(booking.checkIn);
    final end = CairoTime.parseIsoDate(booking.checkOut);
    if (start == null || end == null || !end.isAfter(start)) return 0;
    return end.difference(start).inDays;
  }

  Future<void> _load() async {
    if (widget.bookingId.trim().isEmpty) {
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }

    setState(() {
      _loading = true;
      _failed = false;
      _acceptError = false;
    });

    try {
      final i18n = ref.read(i18nProvider);
      final host = ref.read(hostServiceProvider);
      final rows = await host.listHostBookings(
        bookingId: widget.bookingId,
        range: 'all',
        language: i18n.language.code,
      );
      final match = rows.isNotEmpty ? rows.first : null;
      ManagedListing? unit;
      if (match != null && match.listingId.isNotEmpty) {
        try {
          final listings = await host.listListings();
          for (final l in listings) {
            if (l.id == match.listingId) {
              unit = l;
              break;
            }
          }
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _booking = match;
        _unit = unit;
        _loading = false;
        _failed = match == null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _acceptBooking() async {
    final item = _booking;
    if (item == null || _accepting || !item.canAccept) return;
    setState(() {
      _accepting = true;
      _acceptError = false;
    });
    try {
      await ref.read(hostServiceProvider).acceptBooking(item.id);
      if (!mounted) return;
      setState(() {
        _booking = item.copyWith(acceptedByOwner: true, canAccept: false);
        _accepting = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _accepting = false;
        _acceptError = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return Directionality(
      textDirection: i18n.direction,
      child: Scaffold(
        backgroundColor: AppColors.canvas,
        appBar: AppBar(
          leading: IconButton(
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/host/bookings');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.isArabic ? 'تفاصيل الحجز' : 'Booking details'),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: _load,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SkeletonLoader(variant: SkeletonVariant.rows, count: 4),
                )
              : _failed || _booking == null
                  ? ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        ErrorStateView(
                          message: i18n.text('state.error'),
                          onRetry: _load,
                        ),
                      ],
                    )
                  : _buildContent(_booking!, i18n),
        ),
      ),
    );
  }

  Widget _buildContent(HostBooking booking, I18nState i18n) {
    final nights = _nightsCount(booking);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      children: [
        // Unit Summary Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadius.cardRadius,
            border: Border.all(color: AppColors.lineCard),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            children: [
              if (_unit != null && _unit!.imageUrl.isNotEmpty) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: RagabImage(
                    url: _unit!.imageUrl,
                    width: 78,
                    height: 78,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.listingName,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    if (_unit != null && _unit!.location.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        _unit!.location,
                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
                      ),
                    ],
                    if (_unit != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${CairoTime.formatEgp(_unit!.nightlyRate, i18n)} / ${i18n.text('discover.night')}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.navy,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Booking Metadata Card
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
                  Text(
                    i18n.text('booking.reference'),
                    style: const TextStyle(fontSize: 13, color: AppColors.muted),
                  ),
                  StatusBadge(
                    label: i18n.text('trips.status.${booking.status}'),
                    tone: StatusBadge.toneForStatus(booking.status),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              SelectableText(
                booking.id,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
              const Divider(height: 22),
              _DetailRow(
                label: i18n.text('booking.checkIn'),
                value: CairoTime.formatShortDate(booking.checkIn, i18n.language),
              ),
              const SizedBox(height: 8),
              _DetailRow(
                label: i18n.text('booking.checkOut'),
                value: CairoTime.formatShortDate(booking.checkOut, i18n.language),
              ),
              if (nights > 0) ...[
                const SizedBox(height: 8),
                _DetailRow(
                  label: i18n.isArabic ? 'عدد الليالي' : 'Nights',
                  value: '$nights',
                ),
              ],
              const SizedBox(height: 8),
              _DetailRow(
                label: i18n.text('booking.guests'),
                value: i18n.text('discover.guests', {'count': booking.guests}),
              ),
              if (booking.acceptedByOwner) ...[
                const SizedBox(height: 12),
                StatusBadge(
                  label: i18n.isArabic ? 'تم قبول الحجز من المالك' : 'Accepted by owner',
                  tone: StatusTone.confirmed,
                ),
              ],
              if (booking.checkedInAt != null && booking.checkedInAt!.isNotEmpty) ...[
                const SizedBox(height: 10),
                StatusBadge(
                  label:
                      '${i18n.text('access.checkedIn')} · ${CairoTime.formatDateTime(booking.checkedInAt, i18n.language)}',
                  tone: StatusTone.confirmed,
                ),
              ],
              if (booking.passRevoked) ...[
                const SizedBox(height: 10),
                StatusBadge(
                  label: i18n.text('access.revoked'),
                  tone: StatusTone.error,
                ),
              ],
            ],
          ),
        ),

        if (_acceptError) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.errorBg,
              borderRadius: AppRadius.buttonRadius,
              border: Border.all(color: AppColors.errorBorder),
            ),
            child: Text(
              i18n.text('operations.failed'),
              style: const TextStyle(
                color: AppColors.errorText,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],

        const SizedBox(height: 16),
        if (booking.canAccept) ...[
          ElevatedButton.icon(
            onPressed: _accepting ? null : _acceptBooking,
            icon: const AppIcon(
              AppIconName.checkCircle,
              size: 18,
              color: AppColors.surface,
            ),
            label: Text(
              _accepting
                  ? (i18n.isArabic ? 'جاري القبول…' : 'Accepting…')
                  : (i18n.isArabic ? 'قبول الحجز' : 'Accept booking'),
            ),
          ),
          const SizedBox(height: 10),
        ],
        OutlinedButton.icon(
          onPressed: () => context.push(
            '/support?booking=${Uri.encodeComponent(booking.id)}',
          ),
          icon: const AppIcon(AppIconName.messages, size: 16, color: AppColors.blue),
          label: Text(i18n.text('support.bookingHelp')),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 13.5, color: AppColors.muted)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
      ],
    );
  }
}
