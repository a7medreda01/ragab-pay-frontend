import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/booking_models.dart';
import '../../../data/services/booking_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../../payments/widgets/access_pass_sheet.dart';
import '../../payments/widgets/checkout_actions_widget.dart';

/// Matches `src/app/trips/trips.ts` & `.html`:
/// - Lists guest bookings (`GET /bookings?offset=&limit=20`) with pull-to-refresh & pagination
/// - Displays [CheckoutActionsWidget] for held bookings
/// - Allows cancelling unpaid holds (`POST /bookings/:id/cancel`)
/// - Allows previewing & confirming paid refunds (`GET/POST /bookings/:id/refund`)
/// - Opens QR [AccessPassSheet] for confirmed bookings
/// - Links to Stay detail, Guest Review (`/trips/:id/review`), Support Help (`/support?booking=:id`),
///   and Experience Reservations (`/experiences/reservations`)
class TripsScreen extends ConsumerStatefulWidget {
  const TripsScreen({super.key, this.bookingId, this.scrollController});

  final String? bookingId;
  final ScrollController? scrollController;

  @override
  ConsumerState<TripsScreen> createState() => _TripsScreenState();
}

class _TripsScreenState extends ConsumerState<TripsScreen> {
  static const int _pageSize = 20;

  List<BookingReceipt> _bookings = const [];
  BookingReceipt? _highlightedBooking;
  int _offset = 0;
  bool _hasNext = false;
  bool _loading = true;
  Object? _error;

  final Set<String> _busyIds = {};
  final Map<String, Refund> _refundPreviews = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(offset: 0));
  }

  @override
  void didUpdateWidget(covariant TripsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookingId != widget.bookingId) {
      _load(offset: 0);
    }
  }

  Future<void> _load({required int offset}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final service = ref.read(bookingServiceProvider);
      final rows = await service.list(offset: offset, limit: _pageSize);
      BookingReceipt? focused;
      final targetId = widget.bookingId?.trim();
      if (targetId != null && targetId.isNotEmpty) {
        for (final row in rows) {
          if (row.id == targetId) {
            focused = row;
            break;
          }
        }
        if (focused == null) {
          try {
            focused = await service.getById(targetId);
          } catch (_) {}
        }
      }
      if (!mounted) return;
      final combined = focused != null && !rows.any((r) => r.id == focused!.id)
          ? [focused, ...rows]
          : rows;
      setState(() {
        _bookings = combined;
        _highlightedBooking = focused;
        _offset = offset;
        _hasNext = rows.length >= _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _cancelUnpaid(BookingReceipt booking) async {
    if (_busyIds.contains(booking.id)) return;
    setState(() => _busyIds.add(booking.id));
    try {
      await ref.read(bookingServiceProvider).cancelUnpaid(booking.id);
      if (!mounted) return;
      await _load(offset: _offset);
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('trips.cancelError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(booking.id));
    }
  }

  Future<void> _previewRefund(BookingReceipt booking) async {
    if (_busyIds.contains(booking.id)) return;
    setState(() => _busyIds.add(booking.id));
    try {
      final refund = await ref.read(bookingServiceProvider).previewRefund(booking.id);
      if (!mounted) return;
      setState(() => _refundPreviews[booking.id] = refund);
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('refund.error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(booking.id));
    }
  }

  Future<void> _confirmPaidRefund(BookingReceipt booking, Refund preview) async {
    if (_busyIds.contains(booking.id)) return;
    setState(() => _busyIds.add(booking.id));
    try {
      await ref
          .read(bookingServiceProvider)
          .cancelPaidWithRefund(booking.id, preview.amount);
      if (!mounted) return;
      _refundPreviews.remove(booking.id);
      await _load(offset: _offset);
    } catch (_) {
      if (mounted) {
        final i18n = ref.read(i18nProvider);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(i18n.text('refund.error'))),
        );
      }
    } finally {
      if (mounted) setState(() => _busyIds.remove(booking.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);

    return RefreshIndicator(
      color: AppColors.blue,
      onRefresh: () => _load(offset: _offset),
      child: ListView(
        controller: widget.scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  i18n.text('nav.trips'),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: () => context.push('/experiences/reservations'),
                icon: const AppIcon(AppIconName.ticket, size: 16, color: AppColors.blue),
                label: Text(i18n.text('experience.mine')),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_loading)
            const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
          else if (_error != null)
            ErrorStateView(
              message: i18n.text('trips.error'),
              error: _error,
              onRetry: () => _load(offset: _offset),
            )
          else if (_bookings.isEmpty)
            EmptyStateView(
              title: i18n.text('trips.empty'),
              icon: AppIconName.trips,
              actionLabel: i18n.text('nav.discover'),
              onAction: () => context.go('/'),
            )
          else ...[
            ..._bookings.map((booking) => _buildBookingCard(booking, i18n)),
            if (_offset > 0 || _hasNext)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  OutlinedButton(
                    onPressed: _offset > 0
                        ? () => _load(offset: (_offset - _pageSize).clamp(0, 100000))
                        : null,
                    child: Text(i18n.text('trips.previous')),
                  ),
                  OutlinedButton(
                    onPressed: _hasNext ? () => _load(offset: _offset + _pageSize) : null,
                    child: Text(i18n.text('trips.next')),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildBookingCard(BookingReceipt booking, I18nState i18n) {
    final isBusy = _busyIds.contains(booking.id);
    final refundPreview = _refundPreviews[booking.id];
    final isHeld = booking.status == 'Held' || booking.status == 'PendingPayment';
    final isHighlighted = _highlightedBooking?.id == booking.id;
    final statusLabel = i18n.text('trips.status.${booking.status}');

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isHighlighted ? const Color(0xFFF3F8FF) : AppColors.surface,
        borderRadius: AppRadius.cardRadius,
        border: Border.all(
          color: isHighlighted ? AppColors.blue : AppColors.lineCard,
          width: isHighlighted ? 1.5 : 1,
        ),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${i18n.text('trips.bookingReference')}: ${booking.id}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.navy,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(
                label: statusLabel,
                tone: StatusBadge.toneForStatus(booking.status),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const AppIcon(AppIconName.calendar, size: 16, color: AppColors.blue),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${CairoTime.formatShortDate(booking.checkIn, i18n.language)} → ${CairoTime.formatShortDate(booking.checkOut, i18n.language)}',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                i18n.text('discover.guests', {'count': booking.guests}),
                style: const TextStyle(fontSize: 13, color: AppColors.muted),
              ),
              Text(
                CairoTime.formatEgp(booking.total, i18n, decimalDigits: 2),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppColors.navy,
                ),
              ),
            ],
          ),
          if (booking.holdExpiresAt != null && isHeld) ...[
            const SizedBox(height: 6),
            Text(
              '${i18n.text('experience.holdEnds')}: ${CairoTime.formatDateTime(booking.holdExpiresAt, i18n.language)}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.warningText),
            ),
          ],
          if (booking.refund != null) ...[
            const SizedBox(height: 8),
            StatusBadge(
              label:
                  '${i18n.text('refund.state.${booking.refund!.state}')} (${CairoTime.formatEgp(booking.refund!.amount, i18n, decimalDigits: 2)})',
              tone: StatusBadge.toneForStatus(booking.refund!.state),
            ),
          ],
          const Divider(height: 20),

          // Simulated Payment Checkout for held stays
          if (isHeld) ...[
            CheckoutActionsWidget(
              bookingId: booking.id,
              amount: booking.total,
              onConfirmed: () => _load(offset: _offset),
            ),
            const SizedBox(height: 8),
          ],

          // Paid refund confirmation preview box
          if (refundPreview != null) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningBg,
                borderRadius: AppRadius.buttonRadius,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${i18n.text('refund.amount')}: ${CairoTime.formatEgp(refundPreview.amount, i18n, decimalDigits: 2)}',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: AppColors.warningText,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: isBusy
                              ? null
                              : () => setState(() => _refundPreviews.remove(booking.id)),
                          child: Text(i18n.text('refund.dismiss')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isBusy
                              ? null
                              : () => _confirmPaidRefund(booking, refundPreview),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.errorText,
                          ),
                          child: Text(i18n.text('refund.confirm')),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Action Chips / Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () =>
                    context.push('/stay/${Uri.encodeComponent(booking.listingId)}'),
                icon: const AppIcon(AppIconName.home, size: 15, color: AppColors.blue),
                label: Text(i18n.text('trips.viewStay')),
              ),
              if (booking.isConfirmed)
                ElevatedButton.icon(
                  onPressed: () => showAccessPassSheet(context, booking.id),
                  icon: const AppIcon(
                    AppIconName.ticket,
                    size: 16,
                    color: AppColors.surface,
                  ),
                  label: Text(i18n.text('access.show')),
                ),
              if (isHeld)
                OutlinedButton(
                  onPressed: isBusy ? null : () => _cancelUnpaid(booking),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorText,
                    side: const BorderSide(color: AppColors.errorBorder),
                  ),
                  child: Text(i18n.text('trips.cancel')),
                ),
              if (booking.canCancelPaid == true && refundPreview == null)
                OutlinedButton(
                  onPressed: isBusy ? null : () => _previewRefund(booking),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.errorText,
                    side: const BorderSide(color: AppColors.errorBorder),
                  ),
                  child: Text(i18n.text('refund.preview')),
                ),
              if (booking.reviewEligible == true)
                OutlinedButton.icon(
                  onPressed: () => context
                      .push('/trips/${Uri.encodeComponent(booking.id)}/review'),
                  icon: const AppIcon(AppIconName.star, size: 15, color: AppColors.star),
                  label: Text(i18n.text('reviews.write')),
                ),
              TextButton.icon(
                onPressed: () => context
                    .push('/support?booking=${Uri.encodeComponent(booking.id)}'),
                icon: const AppIcon(AppIconName.messages, size: 15, color: AppColors.blue),
                label: Text(i18n.text('support.bookingHelp')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
