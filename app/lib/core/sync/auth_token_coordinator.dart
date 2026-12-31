import 'dart:async';

import '../contracts/contracts.dart';
import '../network/network.dart';
import '../storage/cashew_database.dart';
import '../storage/session_storage_repository.dart';

/// Single-flight 401 token refresh coordinator shared across `SyncEngine` and
/// online controller commands so concurrent 401s never trigger refresh-token
/// reuse revocation, and token refreshes NEVER overwrite `server_sessions.sync_epoch`.
class AuthTokenCoordinator {
  AuthTokenCoordinator({
    required CashewApiClient apiClient,
    required SessionStorageRepository sessionRepository,
  }) : _api = apiClient,
       _sessionRepo = sessionRepository;

  final CashewApiClient _api;
  final SessionStorageRepository _sessionRepo;
  final Map<String, Future<ServerSession>> _inFlight = {};

  static String _key(ServerSession session) =>
      '${session.instanceId}|${session.userId}';

  /// Runs [action] with the latest persisted session; on HTTP 401 refreshes the
  /// token once via single-flight [refreshOnce] and retries [action].
  Future<T> runAuthenticated<T>(
    ServerSession initialSession,
    Future<T> Function(ServerSession current) action,
  ) async {
    final current = await _latestMatchingSession(initialSession);
    try {
      return await action(current);
    } on CashewApiException catch (e) {
      if (e.statusCode != 401) rethrow;
      final refreshed = await refreshOnce(current);
      return action(refreshed);
    }
  }

  /// Refreshes [staleSession] using single-flight locking. If another caller
  /// already rotated the token while we were waiting, returns the newer stored
  /// session without re-submitting the revoked refresh token.
  Future<ServerSession> refreshOnce(ServerSession staleSession) {
    final key = _key(staleSession);
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _runRefresh(key, staleSession);
    _inFlight[key] = future;
    return future;
  }

  Future<ServerSession> _runRefresh(
    String key,
    ServerSession staleSession,
  ) async {
    try {
      return await _performRefresh(staleSession);
    } finally {
      unawaited(_inFlight.remove(key));
    }
  }

  Future<ServerSession> _latestMatchingSession(ServerSession fallback) async {
    final active = await _sessionRepo.getActiveSession();
    if (active != null &&
        active.instanceId == fallback.instanceId &&
        active.userId == fallback.userId) {
      return active;
    }
    return fallback;
  }

  Future<ServerSession> _performRefresh(ServerSession staleSession) async {
    final latest = await _latestMatchingSession(staleSession);
    if (latest.accessToken != staleSession.accessToken &&
        latest.accessToken.isNotEmpty) {
      return latest;
    }

    final refreshed = await _api.refresh(
      latest.serverUrl,
      RefreshTokenRequest(refreshToken: latest.refreshToken),
    );
    // CRITICAL: Do NOT overwrite sync_epoch during token refresh!
    // Only SyncEngine._commitStagedRoundAtomically advances sync_epoch after
    // completing a full rebuild on the new epoch.
    await _sessionRepo.updateSessionTokens(
      instanceId: latest.instanceId,
      userId: latest.userId,
      accessToken: refreshed.accessToken,
      refreshToken: refreshed.refreshToken,
      authEpoch: refreshed.authEpoch,
    );
    return (await _latestMatchingSession(latest)).copyWith(
      accessToken: refreshed.accessToken,
      refreshToken: refreshed.refreshToken,
      authEpoch: refreshed.authEpoch,
    );
  }
}
