import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../data/services/auth_service.dart';
import '../features/account/screens/account_profile_screen.dart';
import '../features/account/screens/corporate_contracts_screen.dart';
import '../features/account/screens/login_register_screen.dart';
import '../features/account/screens/notifications_screen.dart';
import '../features/account/screens/password_reset_screen.dart';
import '../features/account/screens/verification_screen.dart';
import '../features/assistant/screens/assistant_screen.dart';
import '../features/catalog/screens/discover_screen.dart';
import '../features/catalog/screens/favorites_screen.dart';
import '../features/catalog/screens/guest_review_screen.dart';
import '../features/catalog/screens/listing_detail_screen.dart';
import '../features/catalog/screens/listing_section_screen.dart';
import '../features/catalog/screens/region_map_screen.dart';
import '../features/experiences/screens/experience_reservations_screen.dart';
import '../features/experiences/screens/experiences_screen.dart';
import '../features/host/screens/access_scanner_screen.dart';
import '../features/host/screens/host_booking_detail_screen.dart';
import '../features/host/screens/host_bookings_screen.dart';
import '../features/host/screens/host_dashboard_screen.dart';
import '../features/host/screens/host_earnings_screen.dart';
import '../features/host/screens/host_experiences_screen.dart';
import '../features/host/screens/host_listings_screen.dart';
import '../features/negotiations/screens/offers_screen.dart';
import '../features/support/screens/respondent_disputes_screen.dart';
import '../features/support/screens/support_tickets_screen.dart';
import '../features/trips/screens/trips_screen.dart';
import '../shared/widgets/app_shell.dart';
import '../shared/widgets/web_only_role_screen.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  void refresh() => notifyListeners();
}

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');
final _shellNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'shell');

bool _isWebOnlyStaffRoute(String path) {
  return path == '/admin' ||
      path.startsWith('/admin/') ||
      path == '/finance' ||
      path.startsWith('/finance/') ||
      path == '/support/desk' ||
      path.startsWith('/support/desk/');
}

bool _isPublicAccountRoute(String path) {
  return path == '/account/login' ||
      path == '/account/register' ||
      path == '/account/forgot-password' ||
      path == '/account/reset-password';
}

bool _requiresAuth(String path) {
  if (_isPublicAccountRoute(path)) return false;
  return path == '/trips' ||
      path.startsWith('/trips/') ||
      path == '/favorites' ||
      path.startsWith('/favorites/') ||
      path == '/offers' ||
      path.startsWith('/offers/') ||
      path == '/experiences/reservations' ||
      path == '/support' ||
      path.startsWith('/support/') ||
      path == '/account' ||
      path.startsWith('/account/') ||
      path == '/corporate/contracts' ||
      path == '/host' ||
      path.startsWith('/host/');
}

bool _requiresHost(String path) {
  return path == '/host' || path.startsWith('/host/');
}

final routerProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();
  ref.listen<AuthState>(authProvider, (_, __) {
    refreshNotifier.refresh();
  });
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final path = state.uri.path;

      // Web-only staff paths (/admin/*, /finance/*, /support/desk)
      if (_isWebOnlyStaffRoute(path)) {
        if (auth.initialized && !auth.isAuthenticated) {
          return '/account/login?returnUrl=${Uri.encodeComponent(state.uri.toString())}';
        }
        return '/web-only';
      }

      // Signed-in Admin / Finance / Support staff are restricted to WebOnlyRoleScreen
      if (auth.isAuthenticated && auth.isWebOnlyStaff) {
        if (path != '/web-only') {
          return '/web-only';
        }
        return null;
      }

      // Non-staff user landing on /web-only goes back to Discover
      if (path == '/web-only' && auth.initialized) {
        return '/';
      }

      // Authenticated guest/host visiting login/register redirects to returnUrl or home
      if (auth.isAuthenticated &&
          (path == '/account/login' || path == '/account/register')) {
        final returnUrl = state.uri.queryParameters['returnUrl'];
        if (returnUrl != null &&
            returnUrl.startsWith('/') &&
            !returnUrl.startsWith('//') &&
            !returnUrl.startsWith('/account/login') &&
            !returnUrl.startsWith('/account/register')) {
          return returnUrl;
        }
        return auth.isHost ? '/host' : '/';
      }

      // Auth guard (waits for restoreOnStartup so valid sessions don't flash login)
      if (_requiresAuth(path)) {
        if (!auth.initialized) return null;
        if (!auth.isAuthenticated) {
          return '/account/login?returnUrl=${Uri.encodeComponent(state.uri.toString())}';
        }
      }

      // Host role guard
      if (_requiresHost(path) && auth.initialized && auth.isAuthenticated && !auth.isHost) {
        return '/account/verification';
      }

      return null;
    },
    routes: [
      // Must be declared before ShellRoute's `/experiences/:id` so `reservations` is not captured as `:id`.
      GoRoute(
        path: '/experiences/reservations',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const ExperienceReservationsScreen(),
      ),

      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (context, state, child) => AppShell(
          location: state.uri.path,
          child: child,
        ),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: DiscoverScreen(
                initialCategory: state.uri.queryParameters['category'],
              ),
            ),
          ),
          GoRoute(
            path: '/favorites',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const FavoritesScreen(),
            ),
          ),
          GoRoute(
            path: '/assistant',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const AssistantScreen(),
            ),
          ),
          GoRoute(
            path: '/trips',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: TripsScreen(
                bookingId: state.uri.queryParameters['bookingId'] ??
                    state.uri.queryParameters['booking'],
              ),
            ),
          ),
          GoRoute(
            path: '/offers',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const OffersScreen(),
            ),
          ),
          GoRoute(
            path: '/offers/:id',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: OffersScreen(
                initialOfferId: state.pathParameters['id'],
              ),
            ),
          ),
          GoRoute(
            path: '/account',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: const AccountProfileScreen(),
            ),
          ),
          GoRoute(
            path: '/experiences',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: ExperiencesScreen(
                initialCategory: state.uri.queryParameters['category'],
                initialCity: state.uri.queryParameters['city'],
              ),
            ),
          ),
          GoRoute(
            path: '/experiences/:id',
            pageBuilder: (context, state) => NoTransitionPage(
              key: state.pageKey,
              child: ExperiencesScreen(
                initialExperienceId: state.pathParameters['id'],
                initialCategory: state.uri.queryParameters['category'],
                initialCity: state.uri.queryParameters['city'],
              ),
            ),
          ),
        ],
      ),

      // Catalog detail & map routes (standalone Scaffold + AppBar)
      GoRoute(
        path: '/map',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => RegionMapScreen(
          initialRegionSlug: state.uri.queryParameters['region'],
          initialCategory: state.uri.queryParameters['category'],
          focusedStayId: state.uri.queryParameters['stay'],
        ),
      ),
      GoRoute(
        path: '/stay/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ListingDetailScreen(
          listingId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/stay/:id/amenities',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ListingSectionScreen(
          listingId: state.pathParameters['id']!,
          section: ListingSectionType.amenities,
        ),
      ),
      GoRoute(
        path: '/stay/:id/about',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ListingSectionScreen(
          listingId: state.pathParameters['id']!,
          section: ListingSectionType.about,
        ),
      ),
      GoRoute(
        path: '/stay/:id/reviews',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => ListingSectionScreen(
          listingId: state.pathParameters['id']!,
          section: ListingSectionType.reviews,
        ),
      ),

      // Guest post-stay review
      GoRoute(
        path: '/trips/:id/review',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => GuestReviewScreen(
          bookingId: state.pathParameters['id']!,
        ),
      ),

      // Support & disputes (Guest / Host side)
      GoRoute(
        path: '/support',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => SupportTicketsScreen(
          initialTicketId: state.uri.queryParameters['ticket'],
          prefillBookingId: state.uri.queryParameters['booking'],
        ),
      ),
      GoRoute(
        path: '/support/disputes',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const RespondentDisputesScreen(),
      ),

      // Account & Auth routes
      GoRoute(
        path: '/account/login',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => LoginRegisterScreen(
          initialRegister: false,
          returnUrl: state.uri.queryParameters['returnUrl'],
        ),
      ),
      GoRoute(
        path: '/account/register',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => LoginRegisterScreen(
          initialRegister: true,
          returnUrl: state.uri.queryParameters['returnUrl'],
        ),
      ),
      GoRoute(
        path: '/account/forgot-password',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PasswordResetScreen(
          resetting: false,
        ),
      ),
      GoRoute(
        path: '/account/reset-password',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => PasswordResetScreen(
          resetting: true,
          token: state.uri.queryParameters['token'],
        ),
      ),
      GoRoute(
        path: '/account/verification',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const VerificationScreen(),
      ),
      GoRoute(
        path: '/account/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/corporate/contracts',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const CorporateContractsScreen(),
      ),

      // Host portal routes
      GoRoute(
        path: '/host',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const HostDashboardScreen(),
      ),
      GoRoute(
        path: '/host/listings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const HostListingsScreen(),
      ),
      GoRoute(
        path: '/host/bookings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => HostBookingsScreen(
          listingId: state.uri.queryParameters['listingId'] ??
              state.uri.queryParameters['listing'],
          bookingId: state.uri.queryParameters['bookingId'] ??
              state.uri.queryParameters['booking'],
        ),
      ),
      GoRoute(
        path: '/host/bookings/:id',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => HostBookingDetailScreen(
          bookingId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: '/host/check-in',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const AccessScannerScreen(),
      ),
      GoRoute(
        path: '/host/earnings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const HostEarningsScreen(),
      ),
      GoRoute(
        path: '/host/experiences',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const HostExperiencesScreen(),
      ),

      // Web-only staff barrier
      GoRoute(
        path: '/web-only',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const WebOnlyRoleScreen(),
      ),
    ],
  );
});
