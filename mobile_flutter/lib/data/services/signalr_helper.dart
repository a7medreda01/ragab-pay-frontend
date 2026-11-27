import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:signalr_netcore/signalr_client.dart';
import '../../core/config/api_config.dart';
import 'auth_service.dart';

/// Creates an ASP.NET Core SignalR [HubConnection] restricted strictly to
/// `HttpTransportType.LongPolling` with automatic reconnect and 30-second
/// pre-expiry token refresh (mirrors `offers.ts` & `tickets.ts`).
class SignalRFactory {
  SignalRFactory(this._ref);
  final Ref _ref;

  HubConnection buildLongPollingHub(String hubUrl) {
    final options = HttpConnectionOptions(
      transport: HttpTransportType.LongPolling,
      accessTokenFactory: () async {
        final authState = _ref.read(authProvider);
        final user = authState.user;
        if (user != null && user.isExpiringWithin(ApiConfig.tokenRefreshBuffer)) {
          await _ref.read(authProvider.notifier).refreshSession();
        }
        return _ref.read(authProvider).accessToken ?? '';
      },
    );

    return HubConnectionBuilder()
        .withUrl(hubUrl, options: options)
        .withAutomaticReconnect()
        .build();
  }
}

final signalRFactoryProvider = Provider<SignalRFactory>((ref) {
  return SignalRFactory(ref);
});
