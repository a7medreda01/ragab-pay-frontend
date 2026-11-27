import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/i18n/i18n_service.dart';
import '../../core/icons/app_icons.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/services/account_service.dart';
import '../../data/services/auth_service.dart';
import 'ragab_image.dart';
import 'state_views.dart';

/// Shared application shell matching the redesigned Ragab Bay mobile UI (`app.html` & `app.ts`):
/// - Top bar with transparent Ragab Bay logo, notification bell with 30s unread badge,
///   globe language toggle, and menu + avatar pill opening a role-aware drawer sheet
/// - Live offline connectivity banner (`connectivity_plus`)
/// - Collapsible bottom navigation bar with scroll hysteresis (`> 112px` / `< 28px`)
///   and frosted blue elevated active pill
class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.location,
    required this.child,
  });

  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _compactNav = false;
  bool _offline = false;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySub;

  @override
  void initState() {
    super.initState();
    _initConnectivity();
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location != widget.location && _compactNav) {
      setState(() => _compactNav = false);
    }
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    super.dispose();
  }

  Future<void> _initConnectivity() async {
    final connectivity = Connectivity();
    try {
      final current = await connectivity.checkConnectivity();
      _applyConnectivity(current);
    } catch (_) {}
    _connectivitySub = connectivity.onConnectivityChanged.listen(
      _applyConnectivity,
      onError: (_) {},
    );
  }

  void _applyConnectivity(List<ConnectivityResult> results) {
    final isOffline =
        results.isEmpty || results.every((r) => r == ConnectivityResult.none);
    if (mounted && isOffline != _offline) {
      setState(() => _offline = isOffline);
    }
  }

  bool _handleScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical || notification.depth != 0) {
      return false;
    }
    final pixels = notification.metrics.pixels;
    if (!_compactNav && pixels > AppMotion.navCompactEnterOffset) {
      setState(() => _compactNav = true);
    } else if (_compactNav && pixels < AppMotion.navCompactExitOffset) {
      setState(() => _compactNav = false);
    }
    return false;
  }

  String _initialsFor(String? fullName, String? email) {
    final source = (fullName?.trim().isNotEmpty == true ? fullName! : email ?? '').trim();
    if (source.isEmpty) return '';
    return source.substring(0, 1).toUpperCase();
  }

  void _openUserMenu(BuildContext context, I18nState i18n, AuthState auth) {
    if (!auth.isAuthenticated) {
      context.push('/account/login');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: AppRadius.sheetTopRadius),
      builder: (sheetCtx) {
        final user = auth.user!;
        final isHost = auth.isHost;
        return Directionality(
          textDirection: i18n.direction,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.line,
                        borderRadius: AppRadius.pillRadius,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _UserAvatar(
                        imageUrl: user.profileImageUrl,
                        initial: _initialsFor(user.fullName, user.email),
                        size: 42,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.fullName.isNotEmpty ? user.fullName : user.email,
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.ink,
                              ),
                            ),
                            Text(
                              user.email,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(fontSize: 12.5, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 22),
                  if (isHost) ...[
                    _MenuTile(
                      icon: AppIconName.home,
                      label: i18n.text('owner.dashboard'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.push('/host');
                      },
                    ),
                    _MenuTile(
                      icon: AppIconName.calendar,
                      label: i18n.text('hostBookings.title'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.push('/host/bookings');
                      },
                    ),
                    _MenuTile(
                      icon: AppIconName.city,
                      label: i18n.text('owner.listings'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.push('/host/listings');
                      },
                    ),
                    _MenuTile(
                      icon: AppIconName.trips,
                      label: i18n.text('earnings.title'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.push('/host/earnings');
                      },
                    ),
                    _MenuTile(
                      icon: AppIconName.star,
                      label: i18n.text('experience.host'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.push('/host/experiences');
                      },
                    ),
                  ] else ...[
                    _MenuTile(
                      icon: AppIconName.trips,
                      label: i18n.text('nav.trips'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.go('/trips');
                      },
                    ),
                    _MenuTile(
                      icon: AppIconName.heart,
                      label: i18n.text('favorites.title'),
                      onTap: () {
                        Navigator.of(sheetCtx).pop();
                        context.go('/favorites');
                      },
                    ),
                  ],
                  _MenuTile(
                    icon: AppIconName.priceTag,
                    label: i18n.text('offers.title'),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      context.go('/offers');
                    },
                  ),
                  _MenuTile(
                    icon: AppIconName.bell,
                    label: i18n.text('notice.title'),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      context.push('/account/notifications');
                    },
                  ),
                  _MenuTile(
                    icon: AppIconName.person,
                    label: i18n.text('account.profile'),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      context.go('/account');
                    },
                  ),
                  _MenuTile(
                    icon: AppIconName.messages,
                    label: i18n.text('support.title'),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      context.push('/support');
                    },
                  ),
                  const Divider(height: 14),
                  _MenuTile(
                    icon: AppIconName.close,
                    label: i18n.text('account.logout'),
                    destructive: true,
                    onTap: () async {
                      Navigator.of(sheetCtx).pop();
                      await ref.read(authProvider.notifier).logout();
                      if (context.mounted) context.go('/account/login');
                    },
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = ref.watch(i18nProvider);
    final auth = ref.watch(authProvider);
    final unreadCount = ref.watch(unreadNotificationsProvider);
    final loc = widget.location;

    final navItems = <_ShellNavItem>[
      _ShellNavItem(
        route: '/',
        icon: AppIconName.home,
        label: i18n.text('nav.discover'),
        active: loc == '/' || loc.startsWith('/experiences') || loc.startsWith('/map'),
      ),
      _ShellNavItem(
        route: '/favorites',
        icon: AppIconName.heart,
        label: i18n.text('favorites.title'),
        active: loc.startsWith('/favorites'),
      ),
      _ShellNavItem(
        route: '/assistant',
        icon: AppIconName.assistant,
        label: i18n.text('nav.assistant'),
        active: loc.startsWith('/assistant'),
      ),
      if (auth.isAuthenticated) ...[
        _ShellNavItem(
          route: auth.isHost ? '/host/bookings' : '/trips',
          icon: AppIconName.trips,
          label: i18n.text(auth.isHost ? 'hostBookings.title' : 'nav.trips'),
          active: auth.isHost ? loc.startsWith('/host/bookings') : loc.startsWith('/trips'),
        ),
        _ShellNavItem(
          route: '/support',
          icon: AppIconName.messages,
          label: i18n.text('nav.messages'),
          active: loc.startsWith('/support') || loc.startsWith('/offers'),
        ),
      ],
      _ShellNavItem(
        route: auth.isAuthenticated ? '/account' : '/account/login',
        icon: AppIconName.person,
        label: i18n.text('account.profile'),
        active: loc.startsWith('/account'),
      ),
    ];

    final initials = _initialsFor(auth.user?.fullName, auth.user?.email);

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: Column(
        children: [
          _ShellTopBar(
            isAuthenticated: auth.isAuthenticated,
            unreadNotifications: unreadCount,
            initials: initials,
            profileImageUrl: auth.user?.profileImageUrl,
            onBrandTap: () => context.go('/'),
            onNotificationsTap: () => context.push('/account/notifications'),
            onLanguageTap: () => ref.read(i18nProvider.notifier).toggleLanguage(),
            onMenuTap: () => _openUserMenu(context, i18n, auth),
          ),
          if (_offline) const OfflineBanner(),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScroll,
              child: widget.child,
            ),
          ),
        ],
      ),
      bottomNavigationBar: _CollapsibleBottomNav(
        compact: _compactNav,
        items: navItems,
        onSelect: (route) {
          if (route == '/host/bookings' || route == '/support') {
            context.push(route);
            return;
          }
          if (route != loc) {
            context.go(route);
          }
        },
      ),
    );
  }
}

class _ShellTopBar extends StatelessWidget {
  const _ShellTopBar({
    required this.isAuthenticated,
    required this.unreadNotifications,
    required this.initials,
    required this.profileImageUrl,
    required this.onBrandTap,
    required this.onNotificationsTap,
    required this.onLanguageTap,
    required this.onMenuTap,
  });

  final bool isAuthenticated;
  final int unreadNotifications;
  final String initials;
  final String? profileImageUrl;
  final VoidCallback onBrandTap;
  final VoidCallback onNotificationsTap;
  final VoidCallback onLanguageTap;
  final VoidCallback onMenuTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      child: Container(
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: AppColors.lineLight)),
        ),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  InkWell(
                    onTap: onBrandTap,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                      child: Image.asset(
                        'assets/images/logo-blue.png',
                        height: 36,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (isAuthenticated) ...[
                    InkWell(
                      onTap: onNotificationsTap,
                      borderRadius: AppRadius.pillRadius,
                      child: SizedBox(
                        width: 40,
                        height: 40,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            const AppIcon(AppIconName.bell, size: 22, color: AppColors.ink),
                            if (unreadNotifications > 0)
                              Positioned(
                                top: 5,
                                right: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  constraints: const BoxConstraints(minWidth: 17, minHeight: 17),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFD93025),
                                    shape: BoxShape.rectangle,
                                    borderRadius: AppRadius.pillRadius,
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    unreadNotifications > 9 ? '9+' : '$unreadNotifications',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  InkWell(
                    onTap: onLanguageTap,
                    borderRadius: AppRadius.pillRadius,
                    child: const SizedBox(
                      width: 40,
                      height: 40,
                      child: Center(
                        child: AppIcon(AppIconName.globe, size: 22, color: AppColors.blue),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  InkWell(
                    onTap: onMenuTap,
                    borderRadius: AppRadius.pillRadius,
                    child: Container(
                      height: 40,
                      padding: const EdgeInsetsDirectional.only(start: 10, end: 5),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: AppRadius.pillRadius,
                        border: Border.all(color: AppColors.lineLight),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AppIcon(AppIconName.menu, size: 19, color: AppColors.ink),
                          const SizedBox(width: 8),
                          _UserAvatar(
                            imageUrl: profileImageUrl,
                            initial: isAuthenticated ? initials : '',
                            size: 30,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _UserAvatar extends StatelessWidget {
  const _UserAvatar({
    required this.imageUrl,
    required this.initial,
    required this.size,
  });

  final String? imageUrl;
  final String initial;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.trim().isNotEmpty;
    if (hasImage) {
      return ClipOval(
        child: RagabImage(
          url: imageUrl!,
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: initial.isNotEmpty ? const Color(0xFFEAF2FC) : AppColors.canvas,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.lineLight),
      ),
      alignment: Alignment.center,
      child: initial.isNotEmpty
          ? Text(
              initial,
              style: TextStyle(
                fontSize: size * 0.42,
                fontWeight: FontWeight.w700,
                color: AppColors.navy,
              ),
            )
          : AppIcon(AppIconName.person, size: size * 0.56, color: AppColors.muted),
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.destructive = false,
  });

  final AppIconName icon;
  final String label;
  final VoidCallback onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.errorText : AppColors.ink;
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6),
      leading: AppIcon(icon, size: 20, color: destructive ? AppColors.errorText : AppColors.blue),
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      onTap: onTap,
    );
  }
}

class _ShellNavItem {
  const _ShellNavItem({
    required this.route,
    required this.icon,
    required this.label,
    required this.active,
  });

  final String route;
  final AppIconName icon;
  final String label;
  final bool active;
}

class _CollapsibleBottomNav extends StatelessWidget {
  const _CollapsibleBottomNav({
    required this.compact,
    required this.items,
    required this.onSelect,
  });

  final bool compact;
  final List<_ShellNavItem> items;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF4F8FC),
      child: Container(
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.lineLight)),
          boxShadow: [
            BoxShadow(
              color: Color(0x1412395B),
              blurRadius: 18,
              offset: Offset(0, -4),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: AnimatedContainer(
            duration: AppMotion.standard,
            curve: AppMotion.standardEase,
            padding: EdgeInsets.symmetric(
              horizontal: 6,
              vertical: compact ? 6 : 8,
            ),
            child: Row(
              children: [
                for (final item in items)
                  Expanded(
                    child: InkWell(
                      onTap: () => onSelect(item.route),
                      borderRadius: BorderRadius.circular(18),
                      child: AnimatedContainer(
                        duration: AppMotion.fast,
                        curve: AppMotion.standardEase,
                        padding: EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: compact ? 6 : 6,
                        ),
                        decoration: item.active
                            ? BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [Color(0xFFFFFFFF), Color(0xFFE7F2FE)],
                                ),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: const Color(0xFFC8E0FA)),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x1C0B5ED7),
                                    blurRadius: 10,
                                    offset: Offset(0, 3),
                                  ),
                                ],
                              )
                            : const BoxDecoration(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedScale(
                              scale: item.active ? 1.08 : 1.0,
                              duration: AppMotion.fast,
                              curve: AppMotion.standardEase,
                              child: AppIcon(
                                item.icon,
                                size: 22,
                                color: item.active ? AppColors.blue : AppColors.muted,
                                filled: item.active && item.icon == AppIconName.heart,
                              ),
                            ),
                            AnimatedSize(
                              duration: AppMotion.standard,
                              curve: AppMotion.standardEase,
                              child: compact
                                  ? const SizedBox.shrink()
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 3),
                                      child: Text(
                                        item.label,
                                        maxLines: 2,
                                        textAlign: TextAlign.center,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          height: 1.15,
                                          fontWeight: item.active
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: item.active
                                              ? AppColors.blue
                                              : AppColors.muted,
                                        ),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
