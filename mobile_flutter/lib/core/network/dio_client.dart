import 'dart:io';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import '../config/api_config.dart';

/// Callback signature used by [AuthDioInterceptor] to read/refresh tokens without circular imports.
typedef AccessTokenReader = String? Function();
typedef SessionRefresher = Future<bool> Function();

/// Holds a persistent [PersistCookieJar] mirroring browser `withCredentials: true`
/// so HttpOnly refresh cookies work identically to Angular web.
class CookieJarHolder {
  CookieJarHolder(this.jar);
  final CookieJar jar;

  static Future<CookieJarHolder> initialize() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final cookieDir = Directory('${dir.path}/ragabpay_cookies');
      if (!cookieDir.existsSync()) {
        cookieDir.createSync(recursive: true);
      }
      return CookieJarHolder(
        PersistCookieJar(
          ignoreExpires: false,
          storage: FileStorage(cookieDir.path),
        ),
      );
    } catch (_) {
      return CookieJarHolder(CookieJar());
    }
  }
}

/// Must be overridden in `ProviderScope(overrides: [...])` from `main.dart`.
final cookieJarProvider = Provider<CookieJarHolder>((ref) {
  return CookieJarHolder(CookieJar());
});

/// Mutable bridge wired by `AuthNotifier` so [AuthDioInterceptor] stays decoupled.
class AuthInterceptorBridge {
  AccessTokenReader readToken = () => null;
  SessionRefresher refreshSession = () async => false;
}

final authInterceptorBridgeProvider = Provider<AuthInterceptorBridge>((ref) {
  return AuthInterceptorBridge();
});

/// Replicates `src/app/core/auth/auth.interceptor.ts`:
/// 1. Attaches `Authorization: Bearer <token>` on all API calls when available.
/// 2. On HTTP 401 (excluding `/auth/*` routes), performs a single-flight session refresh
///    and retries the original request once with the refreshed Bearer token.
class AuthDioInterceptor extends Interceptor {
  AuthDioInterceptor({
    required Dio dio,
    required AuthInterceptorBridge bridge,
  })  : _dio = dio,
        _bridge = bridge;

  final Dio _dio;
  final AuthInterceptorBridge _bridge;
  static const String _retriedKey = '_authRetried';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _bridge.readToken();
    if (token != null && token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final statusCode = err.response?.statusCode;
    final path = err.requestOptions.path;
    final alreadyRetried = err.requestOptions.extra[_retriedKey] == true;

    final isAuthEndpoint = path.startsWith('/auth/') || path.contains('/api/v1/auth/');
    if (statusCode != 401 || isAuthEndpoint || alreadyRetried) {
      return handler.next(err);
    }

    final originalHeader = err.requestOptions.headers['Authorization'] as String?;
    final originalToken = originalHeader?.replaceFirst('Bearer ', '');
    final latestToken = _bridge.readToken();

    String? tokenToUse;
    if (latestToken != null && latestToken.isNotEmpty && latestToken != originalToken) {
      tokenToUse = latestToken;
    } else {
      final refreshed = await _bridge.refreshSession();
      final updated = _bridge.readToken();
      if (refreshed && updated != null && updated.isNotEmpty) {
        tokenToUse = updated;
      }
    }

    if (tokenToUse == null) {
      return handler.next(err);
    }

    try {
      final retryOptions = err.requestOptions;
      retryOptions.headers['Authorization'] = 'Bearer $tokenToUse';
      retryOptions.extra[_retriedKey] = true;
      final response = await _dio.fetch<dynamic>(retryOptions);
      return handler.resolve(response);
    } on DioException catch (retryError) {
      return handler.next(retryError);
    }
  }
}

/// Returns true when a [DioException] indicates an offline / unreachable network state.
bool isNetworkOfflineError(Object error) {
  if (error is DioException) {
    return error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.error is SocketException;
  }
  return error is SocketException;
}

final dioProvider = Provider<Dio>((ref) {
  final cookieHolder = ref.watch(cookieJarProvider);
  final bridge = ref.watch(authInterceptorBridgeProvider);

  final dio = Dio(
    BaseOptions(
      baseUrl: ApiConfig.apiV1BaseUrl,
      connectTimeout: ApiConfig.connectTimeout,
      receiveTimeout: ApiConfig.receiveTimeout,
      sendTimeout: ApiConfig.sendTimeout,
      headers: const {
        'Accept': 'application/json',
      },
      extra: const {'withCredentials': true},
    ),
  );

  dio.interceptors.addAll([
    CookieManager(cookieHolder.jar),
    AuthDioInterceptor(dio: dio, bridge: bridge),
  ]);

  return dio;
});
