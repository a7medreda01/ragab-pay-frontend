import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/dio_client.dart';
import '../../core/storage/token_store.dart';
import '../models/auth_models.dart';

class AuthState {
  const AuthState({
    this.user,
    this.initialized = false,
  });

  final AuthUser? user;
  final bool initialized;

  bool get isAuthenticated => user != null;
  String? get accessToken => user?.accessToken;
  bool get isHost => user?.isHost ?? false;
  bool get isWebOnlyStaff => user?.isWebOnlyStaff ?? false;

  bool hasRole(Iterable<String> roles) => user?.hasAnyRole(roles) ?? false;

  AuthState copyWith({
    AuthUser? user,
    bool clearUser = false,
    bool? initialized,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      initialized: initialized ?? this.initialized,
    );
  }
}

/// Replicates `src/app/core/auth/auth.service.ts` with `TokenStore` (Secure Storage),
/// `PersistCookieJar` (`CookieManager`), single-flight refresh locking,
/// 30s proactive token refresh, and 401/403-only session clearing.
class AuthNotifier extends Notifier<AuthState> {
  Future<bool>? _refreshWork;
  bool _loggingOut = false;
  Timer? _refreshTimer;

  @override
  AuthState build() {
    final bridge = ref.read(authInterceptorBridgeProvider);
    bridge.readToken = () => state.accessToken;
    bridge.refreshSession = refreshSession;
    ref.onDispose(() {
      _refreshTimer?.cancel();
      _refreshTimer = null;
    });
    return const AuthState();
  }

  Dio get _dio => ref.read(dioProvider);
  TokenStore get _store => ref.read(tokenStoreProvider);

  /// Restores session at app boot if a session hint exists (mirrors `app.ts`).
  Future<void> restoreOnStartup() async {
    if (state.initialized) return;
    final hint = await _store.readSessionHint();
    if (hint) {
      await refreshSession();
    }
    state = state.copyWith(initialized: true);
  }

  /// Called when the app returns to the foreground (mirrors `startSessionMaintenance`).
  Future<void> resumeSession() async {
    if (_loggingOut) return;
    final hasSession = state.user != null || await _store.readSessionHint();
    if (hasSession) {
      await ensureSession();
    }
  }

  Future<AuthUser> login(String email, String password) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/login',
      data: {'email': email, 'password': password},
    );
    final user = AuthUser.fromJson(response.data!);
    await _accept(user);
    return user;
  }

  Future<AuthUser> register(RegisterInput input) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/auth/register',
      data: input.toJson(),
    );
    final user = AuthUser.fromJson(response.data!);
    await _accept(user);
    return user;
  }

  Future<void> requestPasswordReset(String email) async {
    await _dio.post<void>('/auth/password-reset', data: {'email': email});
  }

  Future<void> resetPassword(String token, String password) async {
    await _dio.post<void>(
      '/auth/password-reset/confirm',
      data: {'token': token, 'password': password},
    );
  }

  Future<List<String>> fetchRoles() async {
    final response = await _dio.get<Map<String, dynamic>>('/auth/me');
    return (response.data?['roles'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList(growable: false);
  }

  void updateProfileImage(String profileImageUrl) {
    final current = state.user;
    if (current != null) {
      state = state.copyWith(user: current.copyWith(profileImageUrl: profileImageUrl));
    }
  }

  bool _hasUnexpiredToken() {
    final expires = state.user?.accessTokenExpiresAtUtc;
    if (expires == null || expires.isEmpty) return false;
    final dt = DateTime.tryParse(expires)?.toUtc();
    return dt != null && dt.isAfter(DateTime.now().toUtc());
  }

  void _scheduleRefresh(Duration delay) {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(delay, () {
      if (!_loggingOut) {
        refreshSession();
      }
    });
  }

  Future<bool> ensureSession() async {
    final user = state.user;
    if (user != null && !user.isExpiringWithin(const Duration(seconds: 30))) {
      return true;
    }
    final refreshed = await refreshSession();
    return refreshed || _hasUnexpiredToken();
  }

  Future<bool> refreshSession() {
    if (_loggingOut) return Future.value(false);
    _refreshWork ??= _performRefresh().whenComplete(() {
      _refreshWork = null;
    });
    return _refreshWork!;
  }

  Future<bool> _performRefresh() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>('/auth/refresh', data: const {});
      if (response.data == null) {
        await _clear();
        return false;
      }
      final user = AuthUser.fromJson(response.data!);
      await _accept(user);
      return true;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 401 || status == 403) {
        await _clear();
      } else if (state.user != null || await _store.readSessionHint()) {
        // Transient network/server failure — keep session and retry in 20s (matches Angular).
        _scheduleRefresh(const Duration(seconds: 20));
      }
      return false;
    } catch (_) {
      if (state.user != null || await _store.readSessionHint()) {
        _scheduleRefresh(const Duration(seconds: 20));
      }
      return false;
    }
  }

  Future<void> logout() async {
    if (_loggingOut) return;
    _loggingOut = true;
    _refreshTimer?.cancel();
    try {
      await _refreshWork;
      await _dio.post<void>('/auth/logout', data: const {});
    } catch (_) {
      // Clear local session even if server logout call fails offline.
    } finally {
      await _clear();
      await ref.read(cookieJarProvider).jar.deleteAll();
      _loggingOut = false;
    }
  }

  Future<void> _accept(AuthUser user) async {
    state = state.copyWith(user: user, initialized: true);
    await Future.wait([
      _store.writeAccessToken(user.accessToken),
      _store.writeAccessTokenExpiry(user.accessTokenExpiresAtUtc),
      _store.writeSessionHint(true),
    ]);
    final expires = DateTime.tryParse(user.accessTokenExpiresAtUtc)?.toUtc();
    if (expires != null) {
      final ms = expires.difference(DateTime.now().toUtc()).inMilliseconds - 30000;
      _scheduleRefresh(Duration(milliseconds: ms < 1000 ? 1000 : ms));
    }
  }

  Future<void> _clear() async {
    _refreshTimer?.cancel();
    state = state.copyWith(clearUser: true, initialized: true);
    await _store.clear();
  }
}

final authProvider = NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
