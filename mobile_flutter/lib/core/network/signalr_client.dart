import 'package:signalr_netcore/http_connection_options.dart';
import 'package:signalr_netcore/hub_connection.dart';
import 'package:signalr_netcore/hub_connection_builder.dart';
import 'package:signalr_netcore/itransport.dart';

/// Builds a SignalR [HubConnection] strictly using `HttpTransportType.LongPolling`
/// with automatic reconnect and dynamic `accessTokenFactory` (matching Angular `offers.ts` & `tickets.ts`).
HubConnection createRagabHubConnection({
  required String hubUrl,
  required Future<String> Function() accessTokenFactory,
}) {
  return HubConnectionBuilder()
      .withUrl(
        hubUrl,
        options: HttpConnectionOptions(
          transport: HttpTransportType.LongPolling,
          accessTokenFactory: accessTokenFactory,
        ),
      )
      .withAutomaticReconnect()
      .build();
}
