import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

typedef StoredAuthTokens = ({String accessToken, String refreshToken});

/// Secure OS-backed credential store for JWT access & refresh tokens so they
/// are never written in plaintext to SQLite (`server_sessions`).
abstract interface class TokenSecureStore {
  Future<StoredAuthTokens?> readTokens(String instanceId, String userId);

  Future<void> writeTokens({
    required String instanceId,
    required String userId,
    required String accessToken,
    required String refreshToken,
  });

  Future<void> deleteTokens(String instanceId, String userId);
}

/// Platform Keychain / Android Keystore implementation via `flutter_secure_storage`.
class FlutterSecureTokenStore implements TokenSecureStore {
  FlutterSecureTokenStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
            mOptions: MacOsOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;
  final Map<String, StoredAuthTokens> _memoryFallback = {};

  static String _accessKey(String instanceId, String userId) =>
      'cashew.session.$instanceId.$userId.access_token';

  static String _refreshKey(String instanceId, String userId) =>
      'cashew.session.$instanceId.$userId.refresh_token';

  static String _memKey(String instanceId, String userId) =>
      '$instanceId|$userId';

  @override
  Future<StoredAuthTokens?> readTokens(String instanceId, String userId) async {
    try {
      final access = await _storage.read(key: _accessKey(instanceId, userId));
      final refresh = await _storage.read(key: _refreshKey(instanceId, userId));
      if (access != null &&
          access.isNotEmpty &&
          refresh != null &&
          refresh.isNotEmpty) {
        return (accessToken: access, refreshToken: refresh);
      }
      return null;
    } on MissingPluginException {
      return _memoryFallback[_memKey(instanceId, userId)];
    }
  }

  @override
  Future<void> writeTokens({
    required String instanceId,
    required String userId,
    required String accessToken,
    required String refreshToken,
  }) async {
    try {
      await _storage.write(
        key: _accessKey(instanceId, userId),
        value: accessToken,
      );
      await _storage.write(
        key: _refreshKey(instanceId, userId),
        value: refreshToken,
      );
    } on MissingPluginException {
      _memoryFallback[_memKey(instanceId, userId)] = (
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    }
  }

  @override
  Future<void> deleteTokens(String instanceId, String userId) async {
    try {
      await _storage.delete(key: _accessKey(instanceId, userId));
      await _storage.delete(key: _refreshKey(instanceId, userId));
    } on MissingPluginException {
      _memoryFallback.remove(_memKey(instanceId, userId));
    }
  }
}

/// Deterministic in-memory secure token store for unit and widget tests.
class InMemoryTokenSecureStore implements TokenSecureStore {
  final Map<String, StoredAuthTokens> _entries = {};

  static String _key(String instanceId, String userId) => '$instanceId|$userId';

  @override
  Future<StoredAuthTokens?> readTokens(String instanceId, String userId) async {
    return _entries[_key(instanceId, userId)];
  }

  @override
  Future<void> writeTokens({
    required String instanceId,
    required String userId,
    required String accessToken,
    required String refreshToken,
  }) async {
    _entries[_key(instanceId, userId)] = (
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }

  @override
  Future<void> deleteTokens(String instanceId, String userId) async {
    _entries.remove(_key(instanceId, userId));
  }
}
