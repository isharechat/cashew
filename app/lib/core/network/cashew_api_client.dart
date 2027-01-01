import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../contracts/contracts.dart';

enum CashewApiErrorKind {
  invalidUrl,
  networkUnreachable,
  protocolIncompatible,
  clientUpgradeRequired,
  httpError,
  invalidPayload,
}

enum ServerCompatibilityIssue { appUpgrade, serverUpgrade, unverified }

class CashewApiException implements Exception {
  const CashewApiException({
    required this.kind,
    required this.message,
    this.statusCode,
    this.errorResponse,
    this.compatibilityIssue,
  });

  final CashewApiErrorKind kind;
  final ServerCompatibilityIssue? compatibilityIssue;
  final String message;
  final int? statusCode;
  final ErrorResponse? errorResponse;

  @override
  String toString() =>
      'CashewApiException($kind, status=$statusCode): $message';
}

/// Shared OpenAPI HTTP client for `/api/v1/meta`, auth, and ledger read endpoints.
class CashewApiClient {
  CashewApiClient({
    http.Client? httpClient,
    this.clientVersion = currentClientVersion,
    this.clientProtocolVersion = supportedProtocolVersion,
    this.requestTimeout = const Duration(seconds: 15),
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null;

  static const int supportedProtocolVersion = 1;
  static const String currentClientVersion = '1.1.0';

  final http.Client _httpClient;
  final bool _ownsClient;
  final String clientVersion;
  final int clientProtocolVersion;
  final Duration requestTimeout;

  void close() {
    if (_ownsClient) {
      _httpClient.close();
    }
  }

  static String _seg(String raw) => Uri.encodeComponent(raw);

  /// Normalizes a user-supplied server URL (strips trailing slashes, enforces http/https).
  static String normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.invalidUrl,
        message: '请输入服务器地址（例如 https://cashew.example.com）',
      );
    }
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !uri.hasScheme ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.invalidUrl,
        message: '服务器地址格式无效，请使用不含认证信息、查询参数或锚点的 http:// 或 https:// 地址',
      );
    }
    return trimmed.replaceFirst(RegExp(r'/+$'), '');
  }

  /// Returns `true` when [current] >= [minimum] using SemVer 2.0 ordering
  /// (including prerelease identifiers such as `1.0.0-alpha.1 < 1.0.0`).
  static bool isClientVersionCompatible(String current, String minimum) {
    final cur = _parseSemver(current);
    final min = _parseSemver(minimum);
    if (cur == null || min == null) {
      return false;
    }
    for (var i = 0; i < 3; i++) {
      if (cur.core[i] != min.core[i]) {
        return cur.core[i] > min.core[i];
      }
    }
    if (cur.prerelease.isEmpty && min.prerelease.isEmpty) return true;
    if (cur.prerelease.isEmpty) return true; // stable > prerelease
    if (min.prerelease.isEmpty) return false; // prerelease < stable
    final common = cur.prerelease.length < min.prerelease.length
        ? cur.prerelease.length
        : min.prerelease.length;
    for (var i = 0; i < common; i++) {
      final a = cur.prerelease[i];
      final b = min.prerelease[i];
      if (a == b) continue;
      final aNum = int.tryParse(a);
      final bNum = int.tryParse(b);
      if (aNum != null && bNum != null) return aNum > bNum;
      if (aNum != null) return false; // numeric < alphanumeric
      if (bNum != null) return true;
      return a.compareTo(b) > 0;
    }
    return cur.prerelease.length >= min.prerelease.length;
  }

  static ({List<int> core, List<String> prerelease})? _parseSemver(String raw) {
    final withoutBuild = raw.trim().split('+').first;
    final dashIdx = withoutBuild.indexOf('-');
    final coreStr = dashIdx >= 0
        ? withoutBuild.substring(0, dashIdx)
        : withoutBuild;
    final preStr = dashIdx >= 0 ? withoutBuild.substring(dashIdx + 1) : '';
    final parts = coreStr.split('.');
    if (parts.length != 3) return null;
    final nums = <int>[];
    for (final p in parts) {
      final n = int.tryParse(p);
      if (n == null || n < 0) return null;
      nums.add(n);
    }
    final pre = preStr.isEmpty ? const <String>[] : preStr.split('.');
    if (pre.any((id) => id.isEmpty)) return null;
    return (core: nums, prerelease: pre);
  }

  /// Calls `GET /api/v1/meta` and validates protocol + minimum client version compatibility.
  Future<MetaResponse> testConnection(
    String rawBaseUrl, {
    String? expectedInstanceId,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/meta'),
    );
    final meta = _parsePayload(() => MetaResponse.fromJson(json));

    if (expectedInstanceId != null && meta.instanceId != expectedInstanceId) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.invalidPayload,
        message: '服务器实例标识已变化，请先退出登录后重新配置',
      );
    }
    if (meta.protocolVersion < 1 ||
        _parseSemver(meta.minimumClientVersion) == null) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.invalidPayload,
        message: '服务端返回的版本信息无效，请重试连接。',
      );
    }
    if (meta.protocolVersion != clientProtocolVersion) {
      final needsAppUpdate = meta.protocolVersion > clientProtocolVersion;
      throw CashewApiException(
        kind: CashewApiErrorKind.protocolIncompatible,
        compatibilityIssue: needsAppUpdate
            ? ServerCompatibilityIssue.appUpgrade
            : ServerCompatibilityIssue.serverUpgrade,
        message: needsAppUpdate
            ? '服务端协议版本较新，请先升级金小满。'
            : '服务端协议版本较旧，请联系管理员升级服务端。',
      );
    }
    if (!isClientVersionCompatible(clientVersion, meta.minimumClientVersion)) {
      throw CashewApiException(
        kind: CashewApiErrorKind.clientUpgradeRequired,
        compatibilityIssue: ServerCompatibilityIssue.appUpgrade,
        message:
            '服务端要求客户端最低版本为 v${meta.minimumClientVersion}，当前版本为 v$clientVersion，请先升级金小满。',
      );
    }
    return meta;
  }

  /// Explains a rejected sync handshake using the current server metadata.
  Future<({ServerCompatibilityIssue issue, String message})>
  _explainSyncUpgrade(String serverUrl, {required String instanceId}) async {
    try {
      await testConnection(serverUrl, expectedInstanceId: instanceId);
    } on CashewApiException catch (e) {
      final issue = e.compatibilityIssue;
      if (issue != null) return (issue: issue, message: e.message);
    }
    return (
      issue: ServerCompatibilityIssue.unverified,
      message: '无法确认版本兼容性，请重试同步。',
    );
  }

  Future<AuthRegisterResponse> register(
    String rawBaseUrl,
    RegisterRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/auth/register'),
      body: request.toJson(),
    );
    return _parsePayload(() => AuthRegisterResponse.fromJson(json));
  }

  Future<AuthTokenResponse> login(
    String rawBaseUrl,
    LoginRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/auth/login'),
      body: request.toJson(),
    );
    return _parsePayload(() => AuthTokenResponse.fromJson(json));
  }

  Future<AuthTokenResponse> refresh(
    String rawBaseUrl,
    RefreshTokenRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/auth/refresh'),
      body: request.toJson(),
    );
    return _parsePayload(() => AuthTokenResponse.fromJson(json));
  }

  Future<SimpleSuccessResponse> logout(
    String rawBaseUrl, {
    required String accessToken,
    required LogoutRequest request,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/auth/logout'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => SimpleSuccessResponse.fromJson(json));
  }

  Future<UserProfileResponse> fetchProfile(
    String rawBaseUrl,
    String accessToken,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/auth/me'),
      accessToken: accessToken,
    );
    return _parsePayload(() => UserProfileResponse.fromJson(json));
  }

  Future<ChangePasswordResponse> changePassword(
    String rawBaseUrl,
    String accessToken,
    ChangePasswordRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/auth/change-password'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => ChangePasswordResponse.fromJson(json));
  }

  Future<List<RegistrationInviteDto>> listRegistrationInvites(
    String rawBaseUrl,
    String accessToken,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/admin/registration-invites'),
      accessToken: accessToken,
    );
    return _parsePayload(() {
      final rawList = json['invites'] as List<dynamic>? ?? const [];
      return rawList
          .map(
            (item) => RegistrationInviteDto.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
  }

  Future<RegistrationInviteDto> createRegistrationInvite(
    String rawBaseUrl,
    String accessToken, {
    CreateRegistrationInviteRequest? request,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/admin/registration-invites'),
      accessToken: accessToken,
      body: request?.toJson() ?? const <String, dynamic>{},
    );
    return _parsePayload(() => RegistrationInviteDto.fromJson(json));
  }

  Future<RegistrationInviteDto> revokeRegistrationInvite(
    String rawBaseUrl,
    String accessToken,
    String inviteId,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/admin/registration-invites/${_seg(inviteId)}/revoke',
      ),
      accessToken: accessToken,
      body: const <String, dynamic>{},
    );
    return _parsePayload(() => RegistrationInviteDto.fromJson(json));
  }

  Future<List<LedgerSummaryDto>> fetchLedgers(
    String rawBaseUrl,
    String accessToken,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/ledgers'),
      accessToken: accessToken,
    );
    return _parsePayload(() {
      final rawList = json['ledgers'] as List<dynamic>? ?? const [];
      return rawList
          .map(
            (item) => LedgerSummaryDto.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
  }

  Future<List<CategoryDto>> fetchCategories(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/categories'),
      accessToken: accessToken,
    );
    return _parsePayload(() {
      final rawList = json['categories'] as List<dynamic>? ?? const [];
      return rawList
          .map(
            (item) => CategoryDto.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
  }

  /// `POST /api/v1/ledgers` — Command Class 1 create with preset categories.
  Future<LedgerCommandResponse> createLedger(
    String rawBaseUrl,
    String accessToken,
    CreateLedgerCommandRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => LedgerCommandResponse.fromJson(json));
  }

  /// `PATCH /api/v1/ledgers/{ledger_id}` — owner edits name/cover/type without reseeding.
  Future<LedgerCommandResponse> updateLedger(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    UpdateLedgerCommandRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'PATCH',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => LedgerCommandResponse.fromJson(json));
  }

  /// `POST /api/v1/ledgers/{ledger_id}/hide` — personal hidden_at toggle.
  Future<LedgerCommandResponse> setLedgerHidden(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    HideLedgerCommandRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/hide'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => LedgerCommandResponse.fromJson(json));
  }

  /// `POST /api/v1/ledgers/{ledger_id}/categories` — owner creates a category.
  Future<CategoryDto> createCategory(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/categories'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => CategoryDto.fromJson(json));
  }

  /// `PATCH /api/v1/ledgers/{ledger_id}/categories/{category_id}`.
  Future<CategoryDto> updateCategory(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    String categoryId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'PATCH',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/categories/${_seg(categoryId)}',
      ),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => CategoryDto.fromJson(json));
  }

  /// `DELETE /api/v1/ledgers/{ledger_id}/categories/{category_id}`.
  Future<CategoryDto> deleteCategory(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    String categoryId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'DELETE',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/categories/${_seg(categoryId)}',
      ),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => CategoryDto.fromJson(json));
  }

  /// `POST /api/v1/ledgers/{ledger_id}/categories/{category_id}/archive`.
  Future<CategoryArchiveResponse> archiveCategory(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    String categoryId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/categories/${_seg(categoryId)}/archive',
      ),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => CategoryArchiveResponse.fromJson(json));
  }

  Future<LedgerMemberListResponse> listLedgerMembers(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/members'),
      accessToken: accessToken,
    );
    return _parsePayload(() => LedgerMemberListResponse.fromJson(json));
  }

  Future<LedgerBoundAccountListResponse> listLedgerBoundAccounts(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/accounts'),
      accessToken: accessToken,
    );
    return _parsePayload(() => LedgerBoundAccountListResponse.fromJson(json));
  }

  Future<LedgerBoundAccountCommandResponse> bindLedgerAccount(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    BindLedgerAccountCommandRequest req,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/accounts'),
      accessToken: accessToken,
      body: req.toJson(),
    );
    return _parsePayload(
      () => LedgerBoundAccountCommandResponse.fromJson(json),
    );
  }

  Future<LedgerBoundAccountCommandResponse> unbindLedgerAccount(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    String accountId,
    UnbindLedgerAccountCommandRequest req,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/accounts/${_seg(accountId)}/unbind',
      ),
      accessToken: accessToken,
      body: req.toJson(),
    );
    return _parsePayload(
      () => LedgerBoundAccountCommandResponse.fromJson(json),
    );
  }

  Future<List<LedgerInviteDto>> listLedgerInvites(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/invites'),
      accessToken: accessToken,
    );
    return _parsePayload(() {
      final rawList = json['invites'] as List<dynamic>? ?? const [];
      return rawList
          .map(
            (item) => LedgerInviteDto.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
  }

  Future<LedgerInviteCommandResponse> createLedgerInvite(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    CreateLedgerInviteCommandRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/invites'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => LedgerInviteCommandResponse.fromJson(json));
  }

  Future<LedgerInviteCommandResponse> revokeLedgerInvite(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
    String inviteId,
    StandardLedgerCommandBase request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/invites/${_seg(inviteId)}/revoke',
      ),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => LedgerInviteCommandResponse.fromJson(json));
  }

  Future<LedgerCommandResponse> joinLedger(
    String rawBaseUrl,
    String accessToken,
    JoinLedgerCommandRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/join'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => LedgerCommandResponse.fromJson(json));
  }

  Future<LedgerExitSummary> leaveLedger(
    String url,
    String token,
    String ledgerId,
    StandardLedgerCommandBase request,
  ) => _exit(url, token, ledgerId, 'leave', request.toJson());

  Future<LedgerExitSummary> removeLedgerMember(
    String url,
    String token,
    String ledgerId,
    String userId,
    StandardLedgerCommandBase request,
  ) => _exit(
    url,
    token,
    ledgerId,
    'members/${_seg(userId)}/remove',
    request.toJson(),
  );

  Future<LedgerExitSummary> deleteLedger(
    String url,
    String token,
    String ledgerId,
    DestructiveLedgerCommandRequest request,
  ) => _exit(url, token, ledgerId, 'delete', request.toJson());

  Future<LedgerExitSummary> _exit(
    String url,
    String token,
    String ledgerId,
    String action,
    Map<String, dynamic> body,
  ) async {
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '${normalizeBaseUrl(url)}/api/v1/ledgers/${_seg(ledgerId)}/$action',
      ),
      accessToken: token,
      body: body,
    );
    return _parsePayload(
      () => LedgerExitSummary.fromJson(json, deletion: action == 'delete'),
    );
  }

  Future<LedgerCommandResponse> transferLedgerOwnership(
    String url,
    String token,
    String ledgerId,
    String newOwnerId,
    StandardLedgerCommandBase request,
  ) async {
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '${normalizeBaseUrl(url)}/api/v1/ledgers/${_seg(ledgerId)}/transfer-ownership',
      ),
      accessToken: token,
      body: {...request.toJson(), 'new_owner_user_id': newOwnerId},
    );
    return _parsePayload(() => LedgerCommandResponse.fromJson(json));
  }

  Future<List<AccountDto>> fetchAccounts(
    String rawBaseUrl,
    String accessToken,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/accounts'),
      accessToken: accessToken,
    );
    return _parsePayload(() {
      final rawList = json['accounts'] as List<dynamic>? ?? const [];
      return rawList
          .map(
            (item) => AccountDto.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
  }

  Future<AccountDto> createAccount(
    String rawBaseUrl,
    String accessToken,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/accounts'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => AccountDto.fromJson(json));
  }

  Future<AccountDto> updateAccount(
    String rawBaseUrl,
    String accessToken,
    String accountId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'PATCH',
      uri: Uri.parse('$baseUrl/api/v1/accounts/${_seg(accountId)}'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => AccountDto.fromJson(json));
  }

  Future<AccountDto> archiveAccount(
    String rawBaseUrl,
    String accessToken,
    String accountId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/accounts/${_seg(accountId)}/archive'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => AccountDto.fromJson(json));
  }

  Future<AccountDto> deleteAccount(
    String rawBaseUrl,
    String accessToken,
    String accountId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'DELETE',
      uri: Uri.parse('$baseUrl/api/v1/accounts/${_seg(accountId)}'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() => AccountDto.fromJson(json));
  }

  Future<List<TransactionDto>> fetchLedgerTransactions(
    String rawBaseUrl,
    String accessToken,
    String ledgerId,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'GET',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/transactions'),
      accessToken: accessToken,
    );
    return _parsePayload(() {
      final rawList = json['transactions'] as List<dynamic>? ?? const [];
      return rawList
          .map(
            (item) => TransactionDto.fromJson(
              Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
            ),
          )
          .toList(growable: false);
    });
  }

  Future<TransactionDto> createTransaction(
    String rawBaseUrl,
    String accessToken,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/transactions'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() {
      final txMap = Map<String, dynamic>.from(
        json['transaction'] as Map<dynamic, dynamic>,
      );
      return TransactionDto.fromJson(txMap);
    });
  }

  Future<TransactionDto> updateTransaction(
    String rawBaseUrl,
    String accessToken,
    String transactionId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'PATCH',
      uri: Uri.parse('$baseUrl/api/v1/transactions/${_seg(transactionId)}'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() {
      final txMap = Map<String, dynamic>.from(
        json['transaction'] as Map<dynamic, dynamic>,
      );
      return TransactionDto.fromJson(txMap);
    });
  }

  Future<TransactionDto> deleteTransaction(
    String rawBaseUrl,
    String accessToken,
    String transactionId,
    Map<String, dynamic> body,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'DELETE',
      uri: Uri.parse('$baseUrl/api/v1/transactions/${_seg(transactionId)}'),
      accessToken: accessToken,
      body: body,
    );
    return _parsePayload(() {
      final txMap = Map<String, dynamic>.from(
        json['transaction'] as Map<dynamic, dynamic>,
      );
      return TransactionDto.fromJson(txMap);
    });
  }

  Future<SyncHandshakeResponse> syncHandshake(
    String rawBaseUrl,
    String accessToken,
    SyncHandshakeRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    try {
      final json = await _sendJson(
        method: 'POST',
        uri: Uri.parse('$baseUrl/api/v1/sync/handshake'),
        accessToken: accessToken,
        body: request.toJson(),
      );
      return await _parsePayload(() => SyncHandshakeResponse.fromJson(json));
    } on CashewApiException catch (e) {
      if (e.statusCode != 426) rethrow;
      final upgrade = await _explainSyncUpgrade(
        baseUrl,
        instanceId: request.instanceId,
      );
      throw CashewApiException(
        kind: e.kind,
        message: upgrade.message,
        statusCode: e.statusCode,
        errorResponse: e.errorResponse,
        compatibilityIssue: upgrade.issue,
      );
    }
  }

  Future<SyncPushResponse> syncPush(
    String rawBaseUrl,
    String accessToken,
    SyncPushRequest request,
  ) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/sync/push'),
      accessToken: accessToken,
      body: request.toJson(),
    );
    return _parsePayload(() => SyncPushResponse.fromJson(json));
  }

  Future<SyncRoundResponse> openSyncRound(
    String rawBaseUrl,
    String accessToken, {
    required String instanceId,
    required String syncEpoch,
    List<String>? ledgerIds,
    String? userSinceSeq,
    Map<String, String>? ledgerSinceSeqs,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/sync/rounds'),
      accessToken: accessToken,
      body: {
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'ledger_ids': ?ledgerIds,
        'user_since_seq': ?userSinceSeq,
        'ledger_since_seqs': ?ledgerSinceSeqs,
      },
    );
    return _parsePayload(() => SyncRoundResponse.fromJson(json));
  }

  Future<SyncPullUserResponse> syncPullUser(
    String rawBaseUrl,
    String accessToken, {
    required String instanceId,
    required String syncEpoch,
    required String syncRoundId,
    required String sinceSeq,
    String? snapshotId,
    String? pageToken,
    int pageSize = 500,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/sync/pull/user'),
      accessToken: accessToken,
      body: {
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'sync_round_id': syncRoundId,
        'since_seq': sinceSeq,
        'snapshot_id': snapshotId,
        'page_token': pageToken,
        'page_size': pageSize,
      },
    );
    return _parsePayload(() => SyncPullUserResponse.fromJson(json));
  }

  Future<SyncPullLedgerResponse> syncPullLedger(
    String rawBaseUrl,
    String accessToken, {
    required String instanceId,
    required String syncEpoch,
    required String syncRoundId,
    required String ledgerId,
    required String membershipEpoch,
    required String contentEpoch,
    required String sinceSeq,
    String? snapshotId,
    String? pageToken,
    int pageSize = 500,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/sync/pull/ledger'),
      accessToken: accessToken,
      body: {
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'sync_round_id': syncRoundId,
        'ledger_id': ledgerId,
        'membership_epoch': membershipEpoch,
        'content_epoch': contentEpoch,
        'since_seq': sinceSeq,
        'snapshot_id': snapshotId,
        'page_token': pageToken,
        'page_size': pageSize,
      },
    );
    return _parsePayload(() => SyncPullLedgerResponse.fromJson(json));
  }

  Future<Map<String, dynamic>> previewClearLedger(
    String rawBaseUrl,
    String accessToken, {
    required String ledgerId,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    return _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/clear-transactions/preview',
      ),
      accessToken: accessToken,
      body: const {},
    );
  }

  Future<Map<String, dynamic>> clearLedgerTransactions(
    String rawBaseUrl,
    String accessToken, {
    required String ledgerId,
    required String commandId,
    required String syncEpoch,
    required String membershipEpoch,
    required String expectedLedgerVersion,
    required String contentEpoch,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    return _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/clear-transactions',
      ),
      accessToken: accessToken,
      body: {
        'command_id': commandId,
        'sync_epoch': syncEpoch,
        'membership_epoch': membershipEpoch,
        'expected_ledger_version': expectedLedgerVersion,
        'content_epoch': contentEpoch,
      },
    );
  }

  Future<Map<String, dynamic>> previewMigrateLedger(
    String rawBaseUrl,
    String accessToken, {
    required String sourceLedgerId,
    required String targetLedgerId,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    return _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/ledgers/${_seg(sourceLedgerId)}/migrate/preview',
      ),
      accessToken: accessToken,
      body: {'target_ledger_id': targetLedgerId},
    );
  }

  Future<Map<String, dynamic>> migrateLedger(
    String rawBaseUrl,
    String accessToken, {
    required String sourceLedgerId,
    required String targetLedgerId,
    required String commandId,
    required String syncEpoch,
    required String sourceMembershipEpoch,
    required String sourceExpectedLedgerVersion,
    required String sourceContentEpoch,
    required String targetMembershipEpoch,
    required String targetExpectedLedgerVersion,
    required String targetContentEpoch,
    bool unarchiveMatchingTargetCategories = true,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    return _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/ledgers/${_seg(sourceLedgerId)}/migrate'),
      accessToken: accessToken,
      body: {
        'command_id': commandId,
        'sync_epoch': syncEpoch,
        'target_ledger_id': targetLedgerId,
        'source_membership_epoch': sourceMembershipEpoch,
        'source_expected_ledger_version': sourceExpectedLedgerVersion,
        'source_content_epoch': sourceContentEpoch,
        'target_membership_epoch': targetMembershipEpoch,
        'target_expected_ledger_version': targetExpectedLedgerVersion,
        'target_content_epoch': targetContentEpoch,
        'unarchive_matching_target_categories':
            unarchiveMatchingTargetCategories,
      },
    );
  }

  Future<AccountDto> confirmCreditCardSplit(
    String rawBaseUrl,
    String accessToken, {
    required String accountId,
    required String commandId,
    required String instanceId,
    required String syncEpoch,
    required String baseSeq,
    required String baselineStatementDate,
    required int openingBilledDebtCent,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final json = await _sendJson(
      method: 'POST',
      uri: Uri.parse(
        '$baseUrl/api/v1/accounts/${_seg(accountId)}/credit-card-split',
      ),
      accessToken: accessToken,
      body: {
        'command_id': commandId,
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'base_seq': baseSeq,
        'baseline_statement_date': baselineStatementDate,
        'opening_billed_debt_cent': openingBilledDebtCent,
      },
    );
    return _parsePayload(() => AccountDto.fromJson(json));
  }

  Future<Map<String, dynamic>> createAccountAdjustment(
    String rawBaseUrl,
    String accessToken, {
    required String accountId,
    required String id,
    required String commandId,
    required String instanceId,
    required String syncEpoch,
    required String syncRoundId,
    required String targetBalanceCent,
    required String effectiveDate,
    String? reason,
    required String baselineAccountVersion,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    return _sendJson(
      method: 'POST',
      uri: Uri.parse('$baseUrl/api/v1/accounts/${_seg(accountId)}/adjustments'),
      accessToken: accessToken,
      body: {
        'id': id,
        'command_id': commandId,
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'sync_round_id': syncRoundId,
        'target_balance_cent': targetBalanceCent,
        'effective_date': effectiveDate,
        'reason': reason,
        'baseline_account_version': baselineAccountVersion,
      },
    );
  }

  Future<Map<String, dynamic>> deleteAccountAdjustment(
    String rawBaseUrl,
    String accessToken, {
    required String accountId,
    required String adjustmentId,
    required String commandId,
    required String instanceId,
    required String syncEpoch,
    required String baseSeq,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    return _sendJson(
      method: 'DELETE',
      uri: Uri.parse(
        '$baseUrl/api/v1/accounts/${_seg(accountId)}/adjustments/${_seg(adjustmentId)}',
      ),
      accessToken: accessToken,
      body: {
        'command_id': commandId,
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'base_seq': baseSeq,
      },
    );
  }

  Future<Map<String, dynamic>> precheckCsv(
    String rawBaseUrl,
    String accessToken, {
    required String csvText,
    String? ledgerId,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final uri = ledgerId != null
        ? Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/csv/precheck')
        : Uri.parse('$baseUrl/api/v1/personal/transfers/csv/precheck');
    return _sendMultipartCsv(
      uri: uri,
      accessToken: accessToken,
      csvText: csvText,
    );
  }

  Future<Map<String, dynamic>> importCsv(
    String rawBaseUrl,
    String accessToken, {
    required String csvText,
    required String commandId,
    required String instanceId,
    required String syncEpoch,
    String? ledgerId,
    String? membershipEpoch,
    String? expectedLedgerVersion,
    String? contentEpoch,
    bool confirmUnkeyedFingerprint = false,
    required String previewId,
    String? openingDateAdjustmentsJson,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final uri = ledgerId != null
        ? Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/csv/import')
        : Uri.parse('$baseUrl/api/v1/personal/transfers/csv/import');
    return _sendMultipartCsv(
      uri: uri,
      accessToken: accessToken,
      csvText: csvText,
      fields: {
        'command_id': commandId,
        'instance_id': instanceId,
        'sync_epoch': syncEpoch,
        'preview_id': previewId,
        'confirm_unkeyed_fingerprint': confirmUnkeyedFingerprint.toString(),
        if (ledgerId != null && membershipEpoch != null)
          'membership_epoch': membershipEpoch,
        if (ledgerId != null && expectedLedgerVersion != null)
          'expected_ledger_version': expectedLedgerVersion,
        if (ledgerId != null && contentEpoch != null)
          'content_epoch': contentEpoch,
        if (openingDateAdjustmentsJson != null &&
            openingDateAdjustmentsJson.isNotEmpty)
          'opening_date_adjustments_json': openingDateAdjustmentsJson,
      },
    );
  }

  /// Authoritative server-side CSV export (§13).
  ///
  /// The server resolves `effective_key` for refunds (including soft-deleted
  /// originals), masks other members' private accounts/saving plans and applies
  /// formula-injection escaping. The local snapshot cannot reproduce those.
  Future<String> exportCsv(
    String rawBaseUrl,
    String accessToken, {
    String? ledgerId,
  }) async {
    final baseUrl = normalizeBaseUrl(rawBaseUrl);
    final uri = ledgerId != null
        ? Uri.parse('$baseUrl/api/v1/ledgers/${_seg(ledgerId)}/csv/export')
        : Uri.parse('$baseUrl/api/v1/personal/transfers/csv/export');
    final request = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['accept'] = 'text/csv'
      ..headers['authorization'] = 'Bearer $accessToken';

    http.Response response;
    try {
      final streamed = await _httpClient.send(request).timeout(requestTimeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '连接服务器超时，请检查地址与网络状态',
      );
    } on SocketException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '无法连接服务器，请检查地址是否正确或服务是否已启动',
      );
    } on http.ClientException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '网络请求失败，无法访问该服务器地址',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final decodedText = utf8.decode(response.bodyBytes, allowMalformed: true);
      ErrorResponse? parsedError;
      try {
        final map = jsonDecode(decodedText);
        if (map is Map<dynamic, dynamic>) {
          parsedError = ErrorResponse.fromJson(Map<String, dynamic>.from(map));
        }
      } catch (_) {}
      throw CashewApiException(
        kind: CashewApiErrorKind.httpError,
        statusCode: response.statusCode,
        errorResponse: parsedError,
        message: parsedError?.message ?? '服务端导出失败（HTTP ${response.statusCode}）',
      );
    }
    return _parsePayload(() => utf8.decode(response.bodyBytes));
  }

  Future<Map<String, dynamic>> _sendMultipartCsv({
    required Uri uri,
    required String accessToken,
    required String csvText,
    Map<String, String> fields = const {},
  }) async {
    final req = http.MultipartRequest('POST', uri)
      ..followRedirects = false
      ..headers['authorization'] = 'Bearer $accessToken'
      ..headers['accept'] = 'application/json'
      ..fields.addAll(fields)
      ..files.add(
        http.MultipartFile.fromBytes(
          'file',
          utf8.encode(csvText),
          filename: 'cashew-import.csv',
        ),
      );
    http.Response response;
    try {
      final streamed = await _httpClient.send(req).timeout(requestTimeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '连接服务器超时，请检查地址与网络状态',
      );
    } on SocketException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '无法连接服务器，请检查地址是否正确或服务是否已启动',
      );
    } on http.ClientException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '网络请求失败，无法访问该服务器地址',
      );
    }
    final decodedText = utf8.decode(response.bodyBytes, allowMalformed: true);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      ErrorResponse? parsedError;
      try {
        final map = jsonDecode(decodedText);
        if (map is Map<dynamic, dynamic>) {
          parsedError = ErrorResponse.fromJson(Map<String, dynamic>.from(map));
        }
      } catch (_) {}
      throw CashewApiException(
        kind: CashewApiErrorKind.httpError,
        statusCode: response.statusCode,
        errorResponse: parsedError,
        message: parsedError?.message ?? '服务端返回错误（HTTP ${response.statusCode}）',
      );
    }
    final decoded = jsonDecode(decodedText);
    return Map<String, dynamic>.from(decoded as Map<dynamic, dynamic>);
  }

  T _parsePayload<T>(T Function() parser) {
    try {
      return parser();
    } catch (_) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.invalidPayload,
        message: '服务端响应格式异常，请检查服务器版本',
      );
    }
  }

  Future<Map<String, dynamic>> _sendJson({
    required String method,
    required Uri uri,
    String? accessToken,
    Map<String, dynamic>? body,
  }) async {
    if (method != 'GET' &&
        method != 'POST' &&
        method != 'PATCH' &&
        method != 'DELETE') {
      throw UnsupportedError('Unsupported HTTP method: $method');
    }
    final request = http.Request(method, uri)
      ..followRedirects = false
      ..headers['accept'] = 'application/json';
    if (accessToken != null) {
      request.headers['authorization'] = 'Bearer $accessToken';
    }
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    http.Response response;
    try {
      final streamed = await _httpClient.send(request).timeout(requestTimeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '连接服务器超时，请检查地址与网络状态',
      );
    } on SocketException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '无法连接服务器，请检查地址是否正确或服务是否已启动',
      );
    } on http.ClientException {
      throw const CashewApiException(
        kind: CashewApiErrorKind.networkUnreachable,
        message: '网络请求失败，无法访问该服务器地址',
      );
    }

    final decodedText = utf8.decode(response.bodyBytes, allowMalformed: true);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      ErrorResponse? parsedError;
      try {
        final map = jsonDecode(decodedText);
        if (map is Map<dynamic, dynamic>) {
          parsedError = ErrorResponse.fromJson(Map<String, dynamic>.from(map));
        }
      } catch (_) {
        // Non-standard error body; preserve raw status code below.
      }
      throw CashewApiException(
        kind: CashewApiErrorKind.httpError,
        statusCode: response.statusCode,
        errorResponse: parsedError,
        message: parsedError?.message ?? '服务端返回错误（HTTP ${response.statusCode}）',
      );
    }

    try {
      final decoded = jsonDecode(decodedText);
      if (decoded is! Map<dynamic, dynamic>) {
        throw const FormatException('Expected JSON object');
      }
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      throw const CashewApiException(
        kind: CashewApiErrorKind.invalidPayload,
        message: '服务端返回了无法解析的 JSON 数据',
      );
    }
  }
}
