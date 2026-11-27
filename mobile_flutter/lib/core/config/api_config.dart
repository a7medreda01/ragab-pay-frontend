/// Central API configuration for Ragab Pay mobile application.
/// Override at build/run time using:
/// `flutter run --dart-define=API_BASE_URL=https://ragabpay.runasp.net`
class ApiConfig {
  ApiConfig._();

  static const String _rawBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://ragabpay.runasp.net',
  );

  /// Normalized origin without a trailing slash (e.g. `https://ragabpay.runasp.net`).
  static String get origin {
    var value = _rawBaseUrl.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.endsWith('/api/v1')) {
      value = value.substring(0, value.length - '/api/v1'.length);
    }
    return value;
  }

  /// Single `/api/v1` base URL used by Dio (`https://ragabpay.runasp.net/api/v1`).
  static String get apiV1BaseUrl => '$origin/api/v1';

  /// SignalR Live Hubs (LongPolling only).
  static String get negotiationsHubUrl => '$apiV1BaseUrl/negotiations/live';
  static String get supportHubUrl => '$apiV1BaseUrl/support/live';

  /// Resolves relative media URLs returned by the backend (e.g. `/uploads/...`)
  /// while keeping local bundled asset paths intact.
  static String resolveMediaUrl(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return '';
    final url = rawUrl.trim();
    if (url.startsWith('https://') || url.startsWith('http://')) return url;
    if (url.startsWith('/assets/') || url.startsWith('assets/')) return url;
    final normalizedPath = url.startsWith('/') ? url : '/$url';
    return '$origin$normalizedPath';
  }

  static const Duration connectTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 25);
  static const Duration sendTimeout = Duration(seconds: 30);

  /// Pre-expiry refresh buffer for SignalR accessTokenFactory (matches Angular 30_000 ms).
  static const Duration tokenRefreshBuffer = Duration(seconds: 30);

  /// Polling fallback interval when SignalR is disconnected (matches Angular 15_000 ms).
  static const Duration liveFallbackInterval = Duration(seconds: 15);

  static const String defaultCurrency = 'EGP';
  static const String cairoTimezone = 'Africa/Cairo';
  static const int maxAttachmentBytes = 5 * 1024 * 1024; // 5 MB (support evidence)
  static const int maxQrImageBytes = 8 * 1024 * 1024; // 8 MB (host QR upload)
}
