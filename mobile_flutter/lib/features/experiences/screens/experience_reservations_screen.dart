import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/experience_models.dart';
import '../../../data/services/experience_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';
import '../../payments/widgets/checkout_actions_widget.dart';

/// Matches `src/app/experiences/reservations.ts`:
/// - Lists guest experience reservations (`GET /experiences/reservations`)
/// - Embeds [CheckoutActionsWidget] (`isExperience: true`) for held reservations
/// - Allows cancelling unpaid holds (`POST /experiences/reservations/:id/cancel`)
/// - Displays voucher code once confirmed
class ExperienceReservationsScreen extends ConsumerStatefulWidget {
  const ExperienceReservationsScreen({super.key});

  @override
  ConsumerState<ExperienceReservationsScreen> createState() =>
      _ExperienceReservationsScreenState();
}

class _ExperienceReservationsScreenState
    extends ConsumerState<ExperienceReservationsScreen> {
  List<ExperienceReservation> _rows = const [];
  bool _loading = true;
  Object? _error;
  final Set<String> _cancellingIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await ref.read(experienceServiceProvider).listReservations();
      if (!mounted) return;
      setState(() {
        _rows = rows;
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

  Future<void> _cancel(String id) async {
    if (_cancellingIds.contains(id)) return;
    setState(() => _cancellingIds.add(id));
    try {
      await ref.read(experienceServiceProvider).cancelReservation(id);
      if (!mounted) return;
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ref.read(i18nProvider).text('trips.cancelError'))),
        );
      }
    } finally {
      if (mounted) setState(() => _cancellingIds.remove(id));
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
                context.go('/experiences');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('experience.mine')),
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: _load,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: SkeletonLoader(variant: SkeletonVariant.rows, count: 4),
                )
              : _error != null
                  ? ErrorStateView(
                      message: i18n.text('experience.failed'),
                      error: _error,
                      onRetry: _load,
                    )
                  : _rows.isEmpty
                      ? EmptyStateView(
                          title: i18n.text('experience.emptyReservations'),
                          icon: AppIconName.ticket,
                          actionLabel: i18n.text('experience.explore'),
                          onAction: () => context.go('/experiences'),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
                          itemCount: _rows.length,
                          itemBuilder: (_, idx) {
                            final row = _rows[idx];
                            final isHeld = row.state == 'Held' || row.state == 'PendingPayment';
                            return Container(
                              margin: const EdgeInsets.only(bottom: 14),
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
                                    children: [
                                      Expanded(
                                        child: Text(
                                          row.title,
                                          style: const TextStyle(
                                            fontSize: 16,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.ink,
                                          ),
                                        ),
                                      ),
                                      StatusBadge(
                                        label: row.state,
                                        tone: StatusBadge.toneForStatus(row.state),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    CairoTime.formatDateTime(row.startsAt, i18n.language),
                                    style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
                                  ),
                                  const SizedBox(height: 6),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${i18n.text('experience.attendees')}: ${row.attendees}',
                                        style: const TextStyle(fontSize: 13, color: AppColors.muted),
                                      ),
                                      Text(
                                        CairoTime.formatEgp(row.total, i18n, decimalDigits: 2),
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.navy,
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (row.voucherCode != null && row.voucherCode!.isNotEmpty) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppColors.successBg,
                                        borderRadius: AppRadius.buttonRadius,
                                      ),
                                      child: Text(
                                        '${i18n.text('experience.voucher')}: ${row.voucherCode}',
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.successText,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (isHeld) ...[
                                    const SizedBox(height: 10),
                                    Text(
                                      '${i18n.text('experience.holdEnds')}: ${CairoTime.formatDateTime(row.expiresAt, i18n.language)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.warningText,
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    CheckoutActionsWidget(
                                      bookingId: row.id,
                                      isExperience: true,
                                      amount: row.total,
                                      title: row.title,
                                      onConfirmed: _load,
                                    ),
                                    const SizedBox(height: 8),
                                    SizedBox(
                                      width: double.infinity,
                                      child: OutlinedButton(
                                        onPressed: _cancellingIds.contains(row.id)
                                            ? null
                                            : () => _cancel(row.id),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: AppColors.errorText,
                                          side: const BorderSide(color: AppColors.errorBorder),
                                        ),
                                        child: Text(i18n.text('trips.cancel')),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ),
    );
  }
}
