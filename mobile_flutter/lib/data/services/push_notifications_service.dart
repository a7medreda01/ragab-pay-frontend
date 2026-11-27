import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Ready-to-wire Push Notifications scaffold.
/// Currently the backend exposes `/api/v1/notifications` polling only (no FCM
/// device-token registration endpoint in the Angular codebase yet).
/// Once a backend registration endpoint is added, plug `firebase_messaging` here
/// without touching any UI screens.
abstract class PushNotificationService {
  Future<void> initialize();
  Future<void> registerDeviceTokenIfSupported(String userId);
  Future<void> unregisterOnLogout();
}

class NoopPushNotificationService implements PushNotificationService {
  @override
  Future<void> initialize() async {}

  @override
  Future<void> registerDeviceTokenIfSupported(String userId) async {
    // TODO: Wire FCM token upload once backend adds a device token endpoint.
  }

  @override
  Future<void> unregisterOnLogout() async {}
}

final pushNotificationServiceProvider = Provider<PushNotificationService>(
  (ref) => NoopPushNotificationService(),
);
