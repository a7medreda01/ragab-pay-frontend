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
import '../../../data/services/host_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/host/bookings/bookings.ts` & `.html` (`/host/bookings`):
/// - Filter by range (`upcoming`, `past`, `all`) and optional `?listingId=`
/// - Paginated list (`offset`, 20/page)
/// - Revoke guest access pass with two-step inline confirmation (`POST /access-passes/:id/revoke`)
/// - Link to QR Check-in Scanner (`/host/check-in`) and Booking Support (`/support?booking=:id`)
class HostBookingsScreen extends ConsumerStatefulWidget {
  const HostBookingsScreen({super.key, this.listingId, this.bookingId});

  final String? listingId;
  final String? bookingId;

  @override
  ConsumerState<HostBookingsScreen> createState() => _HostBookingsScreenState();
}

class _HostBookingsScreenState extends ConsumerState<HostBookingsScreen> {
  static const int _pageSize = 20;
  static const List<String> _ranges = ['upcoming', 'past', 'all'];

  String _range = 'upcoming';
  int _offset = 0;
  bool _more = false;
  List<HostBooking> _rows = const [];
  bool _loading = true;
  bool _failed = false;
  bool _revoking = false;
  bool _revokeError = false;
  String? _confirmRevokeId;
  String? _acceptingId;

  @override
  void initState() {
    super.initState();
    if (widget.bookingId != null && widget.bookingId!.isNotEmpty) {
      _range = 'all';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(0));
  }

  @override
  void didUpdateWidget(covariant HostBookingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listingId != widget.listingId ||
        oldWidget.bookingId != widget.bookingId) {
      if (widget.bookingId != null && widget.bookingId!.isNotEmpty) {
        _range = 'all';
      }
      _load(0);
    }
  }

  Future<void> _load(int offset) async {
    final i18n = ref.read(i18nProvider);
    setState(() {
      _loading = true;
      _failed = false;
      _revokeError = false;
    });
    try {
      final list = await ref.read(hostServiceProvider).listHostBookings(
            offset: offset,
            range: _range,
            language: i18n.language.code,
            listingId: widget.listingId ?? '',
            bookingId: widget.bookingId ?? '',
          );
      if (!mounted) return;
      setState(() {
        _rows = list.take(_pageSize).toList(growable: false);
        _offset = offset;
        _more = list.length > _pageSize;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _accept(String bookingId) async {
    if (_acceptingId != null) return;
    setState(() {
      _acceptingId = bookingId;
      _revokeError = false;
    });
    try {
      await ref.read(hostServiceProvider).acceptBooking(bookingId);
      if (!mounted) return;
      setState(() {
        _rows = _rows
            .map(
              (r) => r.id == bookingId
                  ? r.copyWith(acceptedByOwner: true, canAccept: false)
                  : r,
            )
            .toList(growable: false);
        _acceptingId = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _revokeError = true;
        _acceptingId = null;
      });
    }
  }

  Future<void> _revoke(String bookingId) async {
    if (_revoking) return;
    setState(() {
      _revoking = true;
      _revokeError = false;
    });
    try {
      await ref.read(bookingServiceProvider).revokeAccessPass(bookingId);
      if (!mounted) return;
      setState(() {
        _rows = _rows
            .map(
              (r) => r.id == bookingId
                  ? r.copyWith(passRevoked: true, canRevoke: false)
                  : r,
            )
            .toList(growable: false);
        _confirmRevokeId = null;
        _revoking = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _revokeError = true;
        _revoking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final hasListingFilter =
        widget.listingId != null && widget.listingId!.isNotEmpty;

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
                context.go('/host');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('hostBookings.title')),
          actions: [
            IconButton(
              tooltip: i18n.text('access.scan'),
              onPressed: () => context.push('/host/check-in'),
              icon: const AppIcon(AppIconName.ticket, size: 20, color: AppColors.blue),
            ),
          ],
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: () => _load(_offset),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 36),
            children: [
              // Filter Chips + Clear Listing Filter
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      children: _ranges
                          .map(
                            (r) => ChoiceChip(
                              selected: _range == r,
                              label: Text(i18n.text('hostBookings.$r')),
                              selectedColor: AppColors.verifiedBg,
                              onSelected: (_loading || _revoking)
                                  ? null
                                  : (_) {
                                      if (_range != r) {
                                        setState(() => _range = r);
                                        _load(0);
                                      }
                                    },
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  if (hasListingFilter)
                    TextButton(
                      onPressed: () => context.go('/host/bookings'),
                      child: Text(i18n.text('hostBookings.allListings')),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              if (_revokeError) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: AppRadius.buttonRadius,
                  ),
                  child: Text(
                    i18n.text('access.error'),
                    style: const TextStyle(
                      color: AppColors.errorText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],

              if (_loading)
                const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
              else if (_failed)
                ErrorStateView(
                  message: i18n.text('state.error'),
                  onRetry: () => _load(_offset),
                )
              else if (_rows.isEmpty)
                EmptyStateView(
                  title: i18n.text('hostBookings.empty'),
                  icon: AppIconName.trips,
                )
              else ...[
                ..._rows.map((row) => _buildBookingCard(row, i18n)),
                if (_offset > 0 || _more)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      OutlinedButton(
                        onPressed: !_revoking && _offset > 0
                            ? () => _load((_offset - _pageSize).clamp(0, 100000))
                            : null,
                        child: Text(i18n.text('trips.previous')),
                      ),
                      Text('${(_offset ~/ _pageSize) + 1}'),
                      OutlinedButton(
                        onPressed:
                            !_revoking && _more ? () => _load(_offset + _pageSize) : null,
                        child: Text(i18n.text('trips.next')),
                      ),
                    ],
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBookingCard(HostBooking row, I18nState i18n) {
    final confirming = _confirmRevokeId == row.id;
    final acceptingThis = _acceptingId == row.id;

    return InkWell(
      onTap: () => context.push('/host/bookings/${Uri.encodeComponent(row.id)}'),
      borderRadius: AppRadius.cardRadius,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadius.cardRadius,
          border: Border.all(
            color: row.canAccept ? const Color(0xFFF0B429) : AppColors.lineCard,
            width: row.canAccept ? 1.4 : 1,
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
                    row.listingName,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                StatusBadge(
                  label: i18n.text('trips.status.${row.status}'),
                  tone: StatusBadge.toneForStatus(row.status),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '${CairoTime.formatShortDate(row.checkIn, i18n.language)} – ${CairoTime.formatShortDate(row.checkOut, i18n.language)} · ${i18n.text('discover.guests', {'count': row.guests})}',
              style: const TextStyle(fontSize: 13.5, color: AppColors.ink),
            ),
            const SizedBox(height: 4),
            Text(
              '${i18n.text('booking.reference')}: ${row.id}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            if (row.acceptedByOwner) ...[
              const SizedBox(height: 8),
              StatusBadge(
                label: i18n.isArabic ? 'مقبول من المالك' : 'Accepted by owner',
                tone: StatusTone.confirmed,
              ),
            ],
            if (row.checkedInAt != null && row.checkedInAt!.isNotEmpty) ...[
              const SizedBox(height: 8),
              StatusBadge(
                label:
                    '${i18n.text('access.checkedIn')} · ${CairoTime.formatDateTime(row.checkedInAt, i18n.language)}',
                tone: StatusTone.confirmed,
              ),
            ],
            if (row.passRevoked) ...[
              const SizedBox(height: 8),
              StatusBadge(
                label: i18n.text('access.revoked'),
                tone: StatusTone.error,
              ),
            ],
            const Divider(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (row.canAccept)
                  ElevatedButton.icon(
                    onPressed: _acceptingId != null ? null : () => _accept(row.id),
                    icon: const AppIcon(
                      AppIconName.checkCircle,
                      size: 15,
                      color: AppColors.surface,
                    ),
                    label: Text(
                      acceptingThis
                          ? (i18n.isArabic ? 'جاري القبول…' : 'Accepting…')
                          : (i18n.isArabic ? 'قبول الحجز' : 'Accept'),
                    ),
                  ),
                OutlinedButton(
                  onPressed: () =>
                      context.push('/host/bookings/${Uri.encodeComponent(row.id)}'),
                  child: Text(i18n.isArabic ? 'التفاصيل' : 'Details'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push(
                    '/support?booking=${Uri.encodeComponent(row.id)}',
                  ),
                  icon: const AppIcon(AppIconName.messages, size: 15, color: AppColors.blue),
                  label: Text(i18n.text('support.bookingHelp')),
                ),
                if (row.canRevoke && !confirming)
                  OutlinedButton(
                    onPressed: _revoking
                        ? null
                        : () => setState(() => _confirmRevokeId = row.id),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.errorText,
                      side: const BorderSide(color: AppColors.errorBorder),
                    ),
                    child: Text(i18n.text('access.revoke')),
                  ),
                if (confirming) ...[
                  ElevatedButton(
                    onPressed: _revoking ? null : () => _revoke(row.id),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.errorText,
                    ),
                    child: Text(i18n.text('hostBookings.confirmRevoke')),
                  ),
                  OutlinedButton(
                    onPressed: _revoking
                        ? null
                        : () => setState(() => _confirmRevokeId = null),
                    child: Text(i18n.text('host.cancel')),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
