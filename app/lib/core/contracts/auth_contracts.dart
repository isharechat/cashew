import 'domain_contracts.dart';
import 'primitives.dart';

class MetaResponse {
  const MetaResponse({
    required this.instanceId,
    required this.protocolVersion,
    required this.minimumClientVersion,
    required this.syncEpoch,
    required this.health,
    required this.timezone,
    required this.currency,
    required this.openRegistration,
  });

  final String instanceId;
  final int protocolVersion;
  final String minimumClientVersion;
  final String syncEpoch;
  final String health;
  final String timezone;
  final String currency;
  final bool openRegistration;

  factory MetaResponse.fromJson(Map<String, dynamic> json) {
    return MetaResponse(
      instanceId: json['instance_id'] as String,
      protocolVersion: json['protocol_version'] as int,
      minimumClientVersion: json['minimum_client_version'] as String,
      syncEpoch: Uint64String.requireValid(
        json['sync_epoch'] as String,
        fieldName: 'sync_epoch',
      ),
      health: json['health'] as String,
      timezone: json['timezone'] as String,
      currency: json['currency'] as String,
      openRegistration: json['open_registration'] as bool,
    );
  }

  Map<String, dynamic> toJson() => {
    'instance_id': instanceId,
    'protocol_version': protocolVersion,
    'minimum_client_version': minimumClientVersion,
    'sync_epoch': syncEpoch,
    'health': health,
    'timezone': timezone,
    'currency': currency,
    'open_registration': openRegistration,
  };
}

class UserProfileDto {
  const UserProfileDto({
    required this.id,
    required this.email,
    required this.nickname,
    required this.isAdmin,
    required this.createdAt,
  });

  final String id;
  final String email;
  final String nickname;
  final bool isAdmin;
  final String createdAt;

  factory UserProfileDto.fromJson(Map<String, dynamic> json) {
    return UserProfileDto(
      id: json['id'] as String,
      email: json['email'] as String,
      nickname: json['nickname'] as String,
      isAdmin: json['is_admin'] as bool,
      createdAt: json['created_at'] as String,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'nickname': nickname,
    'is_admin': isAdmin,
    'created_at': createdAt,
  };
}

class UserProfileResponse {
  const UserProfileResponse({
    required this.user,
    required this.authEpoch,
    required this.instanceId,
    required this.syncEpoch,
  });

  final UserProfileDto user;
  final String authEpoch;
  final String instanceId;
  final String syncEpoch;

  factory UserProfileResponse.fromJson(Map<String, dynamic> json) {
    return UserProfileResponse(
      user: UserProfileDto.fromJson(
        Map<String, dynamic>.from(json['user'] as Map<dynamic, dynamic>),
      ),
      authEpoch: Uint64String.requireValid(
        json['auth_epoch'] as String,
        fieldName: 'auth_epoch',
      ),
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(
        json['sync_epoch'] as String,
        fieldName: 'sync_epoch',
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'user': user.toJson(),
    'auth_epoch': authEpoch,
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
  };
}

class RegisterRequest {
  const RegisterRequest({
    required this.email,
    required this.password,
    required this.nickname,
    this.inviteCode,
  });

  final String email;
  final String password;
  final String nickname;
  final String? inviteCode;

  factory RegisterRequest.fromJson(Map<String, dynamic> json) {
    return RegisterRequest(
      email: json['email'] as String,
      password: json['password'] as String,
      nickname: json['nickname'] as String,
      inviteCode: json['invite_code'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'email': email,
    'password': password,
    'nickname': nickname,
    'invite_code': inviteCode,
  };
}

class LoginRequest {
  const LoginRequest({required this.email, required this.password});

  final String email;
  final String password;

  factory LoginRequest.fromJson(Map<String, dynamic> json) {
    return LoginRequest(
      email: json['email'] as String,
      password: json['password'] as String,
    );
  }

  Map<String, dynamic> toJson() => {'email': email, 'password': password};
}

class RefreshTokenRequest {
  const RefreshTokenRequest({required this.refreshToken});

  final String refreshToken;

  factory RefreshTokenRequest.fromJson(Map<String, dynamic> json) {
    return RefreshTokenRequest(refreshToken: json['refresh_token'] as String);
  }

  Map<String, dynamic> toJson() => {'refresh_token': refreshToken};
}

class LogoutRequest {
  const LogoutRequest({required this.refreshToken});

  final String refreshToken;

  factory LogoutRequest.fromJson(Map<String, dynamic> json) {
    return LogoutRequest(refreshToken: json['refresh_token'] as String);
  }

  Map<String, dynamic> toJson() => {'refresh_token': refreshToken};
}

class AuthTokenResponse {
  const AuthTokenResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresInSeconds,
    required this.instanceId,
    required this.syncEpoch,
    required this.authEpoch,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresInSeconds;
  final String instanceId;
  final String syncEpoch;
  final String authEpoch;
  final UserProfileDto user;

  factory AuthTokenResponse.fromJson(Map<String, dynamic> json) {
    return AuthTokenResponse(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      tokenType: json['token_type'] as String,
      expiresInSeconds: json['expires_in_seconds'] as int,
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(
        json['sync_epoch'] as String,
        fieldName: 'sync_epoch',
      ),
      authEpoch: Uint64String.requireValid(
        json['auth_epoch'] as String,
        fieldName: 'auth_epoch',
      ),
      user: UserProfileDto.fromJson(
        Map<String, dynamic>.from(json['user'] as Map<dynamic, dynamic>),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'token_type': tokenType,
    'expires_in_seconds': expiresInSeconds,
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'auth_epoch': authEpoch,
    'user': user.toJson(),
  };
}

class AuthRegisterResponse {
  const AuthRegisterResponse({
    required this.accessToken,
    required this.refreshToken,
    required this.tokenType,
    required this.expiresInSeconds,
    required this.instanceId,
    required this.syncEpoch,
    required this.authEpoch,
    required this.user,
    required this.initialLedger,
  });

  final String accessToken;
  final String refreshToken;
  final String tokenType;
  final int expiresInSeconds;
  final String instanceId;
  final String syncEpoch;
  final String authEpoch;
  final UserProfileDto user;
  final LedgerSummaryDto initialLedger;

  factory AuthRegisterResponse.fromJson(Map<String, dynamic> json) {
    return AuthRegisterResponse(
      accessToken: json['access_token'] as String,
      refreshToken: json['refresh_token'] as String,
      tokenType: json['token_type'] as String,
      expiresInSeconds: json['expires_in_seconds'] as int,
      instanceId: json['instance_id'] as String,
      syncEpoch: Uint64String.requireValid(
        json['sync_epoch'] as String,
        fieldName: 'sync_epoch',
      ),
      authEpoch: Uint64String.requireValid(
        json['auth_epoch'] as String,
        fieldName: 'auth_epoch',
      ),
      user: UserProfileDto.fromJson(
        Map<String, dynamic>.from(json['user'] as Map<dynamic, dynamic>),
      ),
      initialLedger: LedgerSummaryDto.fromJson(
        Map<String, dynamic>.from(
          json['initial_ledger'] as Map<dynamic, dynamic>,
        ),
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'token_type': tokenType,
    'expires_in_seconds': expiresInSeconds,
    'instance_id': instanceId,
    'sync_epoch': syncEpoch,
    'auth_epoch': authEpoch,
    'user': user.toJson(),
    'initial_ledger': initialLedger.toJson(),
  };
}

class ChangePasswordRequest {
  const ChangePasswordRequest({
    required this.currentPassword,
    required this.newPassword,
  });

  final String currentPassword;
  final String newPassword;

  Map<String, dynamic> toJson() => {
    'current_password': currentPassword,
    'new_password': newPassword,
  };
}

class ChangePasswordResponse {
  const ChangePasswordResponse({
    required this.ok,
    required this.revokedAllSessions,
  });

  final bool ok;
  final bool revokedAllSessions;

  factory ChangePasswordResponse.fromJson(Map<String, dynamic> json) {
    return ChangePasswordResponse(
      ok: json['ok'] as bool,
      revokedAllSessions: json['revoked_all_sessions'] as bool,
    );
  }
}

class CreateRegistrationInviteRequest {
  const CreateRegistrationInviteRequest({this.expiresAt, this.note});

  final String? expiresAt;
  final String? note;

  Map<String, dynamic> toJson() => {
    if (expiresAt != null) 'expires_at': expiresAt,
    if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
  };
}

class RegistrationInviteDto {
  const RegistrationInviteDto({
    required this.id,
    required this.code,
    this.note,
    required this.createdBy,
    required this.createdAt,
    this.expiresAt,
    this.revokedAt,
    required this.usedCount,
  });

  final String id;
  final String code;
  final String? note;
  final String createdBy;
  final String createdAt;
  final String? expiresAt;
  final String? revokedAt;
  final int usedCount;

  bool get isRevoked => revokedAt != null;

  factory RegistrationInviteDto.fromJson(Map<String, dynamic> json) {
    return RegistrationInviteDto(
      id: json['id'] as String,
      code: json['code'] as String,
      note: json['note'] as String?,
      createdBy: json['created_by'] as String,
      createdAt: json['created_at'] as String,
      expiresAt: json['expires_at'] as String?,
      revokedAt: json['revoked_at'] as String?,
      usedCount: json['used_count'] as int,
    );
  }
}
