import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction for secure access token, session-hint & language preference persistence.
abstract class TokenStore {
  Future<String?> readAccessToken();
  Future<void> writeAccessToken(String token);
  Future<String?> readAccessTokenExpiry();
  Future<void> writeAccessTokenExpiry(String expiresAtUtc);
  Future<bool> readSessionHint();
  Future<void> writeSessionHint(bool hasSession);
  Future<String?> readLanguage();
  Future<void> writeLanguage(String languageCode);
  Future<void> clear();
}

/// Encrypted Keychain (iOS) / Keystore (Android) implementation of [TokenStore].
class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  static const String _accessTokenKey = 'ragabpay.auth.accessToken';
  static const String _expiryKey = 'ragabpay.auth.accessTokenExpiresAtUtc';
  static const String _sessionHintKey = 'ragabpay.auth.session';
  static const String _languageKey = 'ragabpay.i18n.language';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readAccessToken() async {
    try {
      return await _storage.read(key: _accessTokenKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeAccessToken(String token) async {
    try {
      await _storage.write(key: _accessTokenKey, value: token);
    } catch (_) {
      // Ignore storage failures so in-memory session continues cleanly.
    }
  }

  @override
  Future<String?> readAccessTokenExpiry() async {
    try {
      return await _storage.read(key: _expiryKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeAccessTokenExpiry(String expiresAtUtc) async {
    try {
      await _storage.write(key: _expiryKey, value: expiresAtUtc);
    } catch (_) {}
  }

  @override
  Future<bool> readSessionHint() async {
    try {
      return (await _storage.read(key: _sessionHintKey)) == '1';
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> writeSessionHint(bool hasSession) async {
    try {
      if (hasSession) {
        await _storage.write(key: _sessionHintKey, value: '1');
      } else {
        await _storage.delete(key: _sessionHintKey);
      }
    } catch (_) {}
  }

  @override
  Future<String?> readLanguage() async {
    try {
      return await _storage.read(key: _languageKey);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> writeLanguage(String languageCode) async {
    try {
      await _storage.write(key: _languageKey, value: languageCode);
    } catch (_) {}
  }

  @override
  Future<void> clear() async {
    try {
      await Future.wait([
        _storage.delete(key: _accessTokenKey),
        _storage.delete(key: _expiryKey),
        _storage.delete(key: _sessionHintKey),
      ]);
    } catch (_) {}
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());
