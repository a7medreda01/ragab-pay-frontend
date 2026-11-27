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
import '../../../data/services/auth_service.dart';
import '../../../data/services/host_service.dart';
import '../../../shared/widgets/skeleton_loader.dart';

class _HostKpis {
  const _HostKpis({
    required this.held,
    required this.released,
    required this.totalListings,
    required this.published,
    required this.pendingAccept,
  });

  final double held;
  final double released;
  final int totalListings;
  final int published;
  final int pendingAccept;
}

class _WorkspaceLink {
  const _WorkspaceLink({
    required this.path,
    required this.icon,
    required this.titleKey,
    required this.hintKey,
  });

  final String path;
  final AppIconName icon;
  final String titleKey;
  final String hintKey;
}

/// Matches `src/app/host/host-dashboard.ts` (`/host`):
/// - 4 KPI cards: Released balance, Held balance, Published/Total listings, Pending Acceptance (amber alert when > 0)
/// - 6 owner workspace navigation tiles
class HostDashboardScreen extends ConsumerStatefulWidget {
  const HostDashboardScreen({super.key});

  @override
  ConsumerState<HostDashboardScreen> createState() => _HostDashboardScreenState();
}

class _HostDashboardScreenState extends ConsumerState<HostDashboardScreen> {
  static const List<_WorkspaceLink> _links = [
    _WorkspaceLink(
      path: '/host/listings',
      icon: AppIconName.home,
      titleKey: 'owner.listings',
      hintKey: 'owner.listingsHint',
    ),
    _WorkspaceLink(
      path: '/host/bookings',
      icon: AppIconName.calendar,
      titleKey: 'hostBookings.title',
      hintKey: 'owner.bookingsHint',
    ),
    _WorkspaceLink(
      path: '/host/earnings',
      icon: AppIconName.trips,
      titleKey: 'earnings.title',
      hintKey: 'owner.earningsHint',
    ),
    _WorkspaceLink(
      path: '/account/notifications',
      icon: AppIconName.messages,
      titleKey: 'notice.title',
      hintKey: 'owner.notificationsHint',
    ),
    _WorkspaceLink(
      path: '/host/experiences',
      icon: AppIconName.star,
      titleKey: 'experience.host',
      hintKey: 'owner.experiencesHint',
    ),
    _WorkspaceLink(
      path: '/host/check-in',
      icon: AppIconName.ticket,
      titleKey: 'access.scan',
      hintKey: 'owner.checkInHint',
    ),
  ];

  _HostKpis? _kpis;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final i18n = ref.read(i18nProvider);
    final host = ref.read(hostServiceProvider);

    List<HostBalance> balances = const [];
    List<ManagedListing> listings = const [];
    List<HostBooking> bookings = const [];

    await Future.wait([
      host.getEarnings().then((v) => balances = v).catchError((_) => const <HostBalance>[]),
      host.listListings().then((v) => listings = v).catchError((_) => const <ManagedListing>[]),
      host
          .listHostBookings(range: 'upcoming', language: i18n.language.code)
          .then((v) => bookings = v)
          .catchError((_) => const <HostBooking>[]),
    ]);

    if (!mounted) return;
    final held = balances.fold<double>(0, (s, b) => s + b.held);
    final released = balances.fold<double>(0, (s, b) => s + b.released);
    final published = listings.where((l) => l.status == 'Published').length;
    final pendingAccept = bookings.where((b) => b.canAccept).length;

    setState(() {
      _kpis = _HostKpis(
        held: held,
        released: released,
        totalListings: listings.length,
        published: published,
        pendingAccept: pendingAccept,
      );
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final auth = ref.watch(authProvider);
    final userName = auth.user?.displayName ?? '';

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
                context.go('/');
              }
            },
            icon: const AppIcon(AppIconName.back, size: 22, matchTextDirection: true),
          ),
          title: Text(i18n.isArabic ? 'لوحة المالك' : 'Host dashboard'),
          actions: [
            IconButton(
              tooltip: i18n.text('nav.discover'),
              onPressed: () => context.go('/'),
              icon: const AppIcon(AppIconName.home, size: 20, color: AppColors.blue),
            ),
          ],
        ),
        body: RefreshIndicator(
          color: AppColors.blue,
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
            children: [
              if (userName.isNotEmpty) ...[
                Text(
                  i18n.isArabic ? 'مرحباً، $userName' : 'Welcome, $userName',
                  style: const TextStyle(
                    fontSize: 21,
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                i18n.isArabic
                    ? 'إدارة وحداتك، حجوزات الضيوف، الأرباح والخدمات من مكان واحد.'
                    : 'Manage your listings, guest bookings, earnings, and services.',
                style: const TextStyle(fontSize: 13.5, color: AppColors.muted),
              ),
              const SizedBox(height: 16),

              if (_loading && _kpis == null)
                const SkeletonLoader(variant: SkeletonVariant.dashboard)
              else if (_kpis != null)
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                  children: [
                    _KpiCard(
                      label: i18n.text('earnings.released'),
                      value: CairoTime.formatEgp(_kpis!.released, i18n),
                      onTap: () => context.push('/host/earnings'),
                    ),
                    _KpiCard(
                      label: i18n.text('earnings.held'),
                      value: CairoTime.formatEgp(_kpis!.held, i18n),
                      onTap: () => context.push('/host/earnings'),
                    ),
                    _KpiCard(
                      label: i18n.isArabic ? 'الوحدات المنشورة' : 'Published listings',
                      value: '${_kpis!.published} / ${_kpis!.totalListings}',
                      onTap: () => context.push('/host/listings'),
                    ),
                    _KpiCard(
                      label: i18n.isArabic ? 'بانتظار القبول' : 'Pending acceptance',
                      value: '${_kpis!.pendingAccept}',
                      alert: _kpis!.pendingAccept > 0,
                      onTap: () => context.push('/host/bookings'),
                    ),
                  ],
                ),

              const SizedBox(height: 20),
              Text(
                i18n.isArabic ? 'مساحة العمل' : 'Workspace',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 10),

              ..._links.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InkWell(
                    onTap: () => context.push(item.path),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.lineCard),
                        boxShadow: AppShadows.card,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            alignment: Alignment.center,
                            child: AppIcon(item.icon, size: 22, color: AppColors.blue),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  i18n.text(item.titleKey),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.ink,
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  i18n.text(item.hintKey),
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const AppIcon(
                            AppIconName.forward,
                            size: 18,
                            color: AppColors.muted,
                            matchTextDirection: true,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.onTap,
    this.alert = false,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: alert ? const Color(0xFFFFFAF0) : AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: alert ? const Color(0xFFF0B429) : AppColors.lineCard,
            width: alert ? 1.4 : 1,
          ),
          boxShadow: AppShadows.card,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: AppColors.muted,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: alert ? const Color(0xFF9A5400) : AppColors.navy,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
