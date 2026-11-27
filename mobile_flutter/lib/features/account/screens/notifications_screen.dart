import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/i18n/i18n_service.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/cairo_time.dart';
import '../../../data/models/account_models.dart';
import '../../../data/services/account_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';
import '../../../shared/widgets/state_views.dart';

/// Matches `src/app/account/notifications.ts` & `.html`:
/// - Lists notifications (`GET /notifications?before=`) with unread counter & load-more pagination
/// - Marks single notice or all notices as read (`POST /notifications/read`)
/// - Marks opened on tap (`markOpened`) and syncs `unreadNotificationsProvider`
/// - Routes every notification kind to its exact destination screen
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  List<NotificationNotice> _items = const [];
  int _unread = 0;
  bool _more = false;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load(loadMore: false));
  }

  Future<void> _load({required bool loadMore}) async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final before = loadMore && _items.isNotEmpty ? _items.last.id : null;
      final inbox = await ref
          .read(accountServiceProvider)
          .getNotifications(before: before);
      if (!mounted) return;
      setState(() {
        _items = loadMore ? [..._items, ...inbox.items] : inbox.items;
        _unread = inbox.unread;
        _more = inbox.more;
        _loading = false;
      });
      ref.read(unreadNotificationsProvider.notifier).setCount(inbox.unread);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  Future<void> _mark({int? id}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      await ref.read(accountServiceProvider).markNotificationRead(id: id);
      if (!mounted) return;
      await _load(loadMore: false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _loading = false;
      });
    }
  }

  void _markOpened(NotificationNotice item) {
    if (!item.isUnread) return;
    ref.read(accountServiceProvider).markNotificationRead(id: item.id).then((_) {
      ref.read(unreadNotificationsProvider.notifier).refresh();
    }).catchError((_) {});
  }

  String _destinationFor(NotificationNotice item) {
    final refId = Uri.encodeComponent(item.reference);
    if (item.kind == 'AccountWelcome') return '/account';
    if (item.kind == 'PayoutApproved' || item.kind == 'PayoutRejected') {
      return '/host/earnings';
    }
    if (item.kind == 'KycApproved' || item.kind == 'KycRejected') {
      return '/account/verification';
    }
    if (item.kind == 'ListingPublished' || item.kind == 'ListingPaused') {
      return '/host/listings';
    }
    if (item.kind == 'HostBookingNew') {
      return item.reference.isNotEmpty
          ? '/host/bookings?bookingId=$refId'
          : '/host/bookings';
    }
    if (item.kind == 'HostBookingAccepted' || item.kind == 'BookingPaid') {
      return item.reference.isNotEmpty ? '/trips?bookingId=$refId' : '/trips';
    }
    if (item.kind.startsWith('Offer')) {
      return '/offers/$refId';
    }
    if (item.kind == 'DisputeFiled' || item.kind == 'DisputeDecisionForRespondent') {
      return '/support/disputes';
    }
    if (item.kind.contains('Support') || item.kind.contains('Dispute')) {
      const ticketParamKinds = {
        'SupportReply',
        'DisputeDecision',
        'DisputeResponse',
        'DisputeSettled',
      };
      if (ticketParamKinds.contains(item.kind) && item.reference.isNotEmpty) {
        return '/support?ticket=$refId';
      }
      return '/support';
    }
    if (item.kind == 'ExperiencePaid') {
      return '/experiences/reservations';
    }
    return '/trips';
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
                context.go('/account');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.text('notice.title')),
          actions: [
            if (_unread > 0)
              TextButton(
                onPressed: _loading ? null : () => _mark(),
                child: Text(i18n.text('notice.markAll')),
              ),
          ],
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: () => _load(loadMore: false),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            children: [
              if (_unread > 0) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: StatusBadge(
                    label: i18n.text('notice.count', {'count': _unread}),
                    tone: StatusTone.verified,
                  ),
                ),
              ],
              if (_loading && _items.isEmpty)
                const SkeletonLoader(variant: SkeletonVariant.rows, count: 4)
              else if (_failed)
                ErrorStateView(
                  message: i18n.text('state.error'),
                  onRetry: () => _load(loadMore: false),
                )
              else if (_items.isEmpty)
                EmptyStateView(
                  title: i18n.text('notice.empty'),
                  icon: AppIconName.bell,
                )
              else ...[
                ..._items.map(
                  (item) => Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: item.isUnread
                          ? AppColors.surfaceTint
                          : AppColors.surface,
                      borderRadius: AppRadius.cardRadius,
                      border: Border.all(
                        color: item.isUnread
                            ? AppColors.blue
                            : AppColors.lineCard,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: AppRadius.cardRadius,
                      onTap: () {
                        _markOpened(item);
                        context.push(_destinationFor(item));
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (item.isUnread)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsetsDirectional.only(end: 8),
                                    decoration: const BoxDecoration(
                                      color: AppColors.blue,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    i18n.text('notice.${item.kind}'),
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: item.isUnread
                                          ? FontWeight.w700
                                          : FontWeight.w600,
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
                                  CairoTime.formatDateTime(
                                    item.createdAt,
                                    i18n.language,
                                  ),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                                if (item.isUnread)
                                  TextButton(
                                    onPressed:
                                        _loading ? null : () => _mark(id: item.id),
                                    child: Text(i18n.text('notice.mark')),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (_more)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Center(
                      child: OutlinedButton(
                        onPressed:
                            _loading ? null : () => _load(loadMore: true),
                        child: Text(i18n.text('policy.older')),
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
