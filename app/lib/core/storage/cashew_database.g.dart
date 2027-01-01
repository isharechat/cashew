// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'cashew_database.dart';

// ignore_for_file: type=lint
class $LocalPreferencesTable extends LocalPreferences
    with TableInfo<$LocalPreferencesTable, LocalPreference> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalPreferencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _prefKeyMeta = const VerificationMeta(
    'prefKey',
  );
  @override
  late final GeneratedColumn<String> prefKey = GeneratedColumn<String>(
    'pref_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _prefValueMeta = const VerificationMeta(
    'prefValue',
  );
  @override
  late final GeneratedColumn<String> prefValue = GeneratedColumn<String>(
    'pref_value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [prefKey, prefValue, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_preferences';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalPreference> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('pref_key')) {
      context.handle(
        _prefKeyMeta,
        prefKey.isAcceptableOrUnknown(data['pref_key']!, _prefKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_prefKeyMeta);
    }
    if (data.containsKey('pref_value')) {
      context.handle(
        _prefValueMeta,
        prefValue.isAcceptableOrUnknown(data['pref_value']!, _prefValueMeta),
      );
    } else if (isInserting) {
      context.missing(_prefValueMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {prefKey};
  @override
  LocalPreference map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalPreference(
      prefKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pref_key'],
      )!,
      prefValue: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pref_value'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $LocalPreferencesTable createAlias(String alias) {
    return $LocalPreferencesTable(attachedDatabase, alias);
  }
}

class LocalPreference extends DataClass implements Insertable<LocalPreference> {
  final String prefKey;
  final String prefValue;
  final String updatedAt;
  const LocalPreference({
    required this.prefKey,
    required this.prefValue,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['pref_key'] = Variable<String>(prefKey);
    map['pref_value'] = Variable<String>(prefValue);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  LocalPreferencesCompanion toCompanion(bool nullToAbsent) {
    return LocalPreferencesCompanion(
      prefKey: Value(prefKey),
      prefValue: Value(prefValue),
      updatedAt: Value(updatedAt),
    );
  }

  factory LocalPreference.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalPreference(
      prefKey: serializer.fromJson<String>(json['prefKey']),
      prefValue: serializer.fromJson<String>(json['prefValue']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'prefKey': serializer.toJson<String>(prefKey),
      'prefValue': serializer.toJson<String>(prefValue),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  LocalPreference copyWith({
    String? prefKey,
    String? prefValue,
    String? updatedAt,
  }) => LocalPreference(
    prefKey: prefKey ?? this.prefKey,
    prefValue: prefValue ?? this.prefValue,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  LocalPreference copyWithCompanion(LocalPreferencesCompanion data) {
    return LocalPreference(
      prefKey: data.prefKey.present ? data.prefKey.value : this.prefKey,
      prefValue: data.prefValue.present ? data.prefValue.value : this.prefValue,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalPreference(')
          ..write('prefKey: $prefKey, ')
          ..write('prefValue: $prefValue, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(prefKey, prefValue, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalPreference &&
          other.prefKey == this.prefKey &&
          other.prefValue == this.prefValue &&
          other.updatedAt == this.updatedAt);
}

class LocalPreferencesCompanion extends UpdateCompanion<LocalPreference> {
  final Value<String> prefKey;
  final Value<String> prefValue;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const LocalPreferencesCompanion({
    this.prefKey = const Value.absent(),
    this.prefValue = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalPreferencesCompanion.insert({
    required String prefKey,
    required String prefValue,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : prefKey = Value(prefKey),
       prefValue = Value(prefValue),
       updatedAt = Value(updatedAt);
  static Insertable<LocalPreference> custom({
    Expression<String>? prefKey,
    Expression<String>? prefValue,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (prefKey != null) 'pref_key': prefKey,
      if (prefValue != null) 'pref_value': prefValue,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalPreferencesCompanion copyWith({
    Value<String>? prefKey,
    Value<String>? prefValue,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return LocalPreferencesCompanion(
      prefKey: prefKey ?? this.prefKey,
      prefValue: prefValue ?? this.prefValue,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (prefKey.present) {
      map['pref_key'] = Variable<String>(prefKey.value);
    }
    if (prefValue.present) {
      map['pref_value'] = Variable<String>(prefValue.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalPreferencesCompanion(')
          ..write('prefKey: $prefKey, ')
          ..write('prefValue: $prefValue, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ServerSessionsTable extends ServerSessions
    with TableInfo<$ServerSessionsTable, ServerSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ServerSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverUrlMeta = const VerificationMeta(
    'serverUrl',
  );
  @override
  late final GeneratedColumn<String> serverUrl = GeneratedColumn<String>(
    'server_url',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _emailMeta = const VerificationMeta('email');
  @override
  late final GeneratedColumn<String> email = GeneratedColumn<String>(
    'email',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nicknameMeta = const VerificationMeta(
    'nickname',
  );
  @override
  late final GeneratedColumn<String> nickname = GeneratedColumn<String>(
    'nickname',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isAdminMeta = const VerificationMeta(
    'isAdmin',
  );
  @override
  late final GeneratedColumn<bool> isAdmin = GeneratedColumn<bool>(
    'is_admin',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_admin" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _userCreatedAtMeta = const VerificationMeta(
    'userCreatedAt',
  );
  @override
  late final GeneratedColumn<String> userCreatedAt = GeneratedColumn<String>(
    'user_created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncEpochMeta = const VerificationMeta(
    'syncEpoch',
  );
  @override
  late final GeneratedColumn<String> syncEpoch = GeneratedColumn<String>(
    'sync_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authEpochMeta = const VerificationMeta(
    'authEpoch',
  );
  @override
  late final GeneratedColumn<String> authEpoch = GeneratedColumn<String>(
    'auth_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _protocolVersionMeta = const VerificationMeta(
    'protocolVersion',
  );
  @override
  late final GeneratedColumn<int> protocolVersion = GeneratedColumn<int>(
    'protocol_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _minimumClientVersionMeta =
      const VerificationMeta('minimumClientVersion');
  @override
  late final GeneratedColumn<String> minimumClientVersion =
      GeneratedColumn<String>(
        'minimum_client_version',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _accessTokenMeta = const VerificationMeta(
    'accessToken',
  );
  @override
  late final GeneratedColumn<String> accessToken = GeneratedColumn<String>(
    'access_token',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _refreshTokenMeta = const VerificationMeta(
    'refreshToken',
  );
  @override
  late final GeneratedColumn<String> refreshToken = GeneratedColumn<String>(
    'refresh_token',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isActiveMeta = const VerificationMeta(
    'isActive',
  );
  @override
  late final GeneratedColumn<bool> isActive = GeneratedColumn<bool>(
    'is_active',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_active" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    instanceId,
    userId,
    serverUrl,
    email,
    nickname,
    isAdmin,
    userCreatedAt,
    syncEpoch,
    authEpoch,
    protocolVersion,
    minimumClientVersion,
    accessToken,
    refreshToken,
    isActive,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'server_sessions';
  @override
  VerificationContext validateIntegrity(
    Insertable<ServerSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('server_url')) {
      context.handle(
        _serverUrlMeta,
        serverUrl.isAcceptableOrUnknown(data['server_url']!, _serverUrlMeta),
      );
    } else if (isInserting) {
      context.missing(_serverUrlMeta);
    }
    if (data.containsKey('email')) {
      context.handle(
        _emailMeta,
        email.isAcceptableOrUnknown(data['email']!, _emailMeta),
      );
    } else if (isInserting) {
      context.missing(_emailMeta);
    }
    if (data.containsKey('nickname')) {
      context.handle(
        _nicknameMeta,
        nickname.isAcceptableOrUnknown(data['nickname']!, _nicknameMeta),
      );
    } else if (isInserting) {
      context.missing(_nicknameMeta);
    }
    if (data.containsKey('is_admin')) {
      context.handle(
        _isAdminMeta,
        isAdmin.isAcceptableOrUnknown(data['is_admin']!, _isAdminMeta),
      );
    }
    if (data.containsKey('user_created_at')) {
      context.handle(
        _userCreatedAtMeta,
        userCreatedAt.isAcceptableOrUnknown(
          data['user_created_at']!,
          _userCreatedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_userCreatedAtMeta);
    }
    if (data.containsKey('sync_epoch')) {
      context.handle(
        _syncEpochMeta,
        syncEpoch.isAcceptableOrUnknown(data['sync_epoch']!, _syncEpochMeta),
      );
    } else if (isInserting) {
      context.missing(_syncEpochMeta);
    }
    if (data.containsKey('auth_epoch')) {
      context.handle(
        _authEpochMeta,
        authEpoch.isAcceptableOrUnknown(data['auth_epoch']!, _authEpochMeta),
      );
    } else if (isInserting) {
      context.missing(_authEpochMeta);
    }
    if (data.containsKey('protocol_version')) {
      context.handle(
        _protocolVersionMeta,
        protocolVersion.isAcceptableOrUnknown(
          data['protocol_version']!,
          _protocolVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_protocolVersionMeta);
    }
    if (data.containsKey('minimum_client_version')) {
      context.handle(
        _minimumClientVersionMeta,
        minimumClientVersion.isAcceptableOrUnknown(
          data['minimum_client_version']!,
          _minimumClientVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_minimumClientVersionMeta);
    }
    if (data.containsKey('access_token')) {
      context.handle(
        _accessTokenMeta,
        accessToken.isAcceptableOrUnknown(
          data['access_token']!,
          _accessTokenMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accessTokenMeta);
    }
    if (data.containsKey('refresh_token')) {
      context.handle(
        _refreshTokenMeta,
        refreshToken.isAcceptableOrUnknown(
          data['refresh_token']!,
          _refreshTokenMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_refreshTokenMeta);
    }
    if (data.containsKey('is_active')) {
      context.handle(
        _isActiveMeta,
        isActive.isAcceptableOrUnknown(data['is_active']!, _isActiveMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId};
  @override
  ServerSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ServerSession(
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      serverUrl: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_url'],
      )!,
      email: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}email'],
      )!,
      nickname: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}nickname'],
      )!,
      isAdmin: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_admin'],
      )!,
      userCreatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_created_at'],
      )!,
      syncEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_epoch'],
      )!,
      authEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}auth_epoch'],
      )!,
      protocolVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}protocol_version'],
      )!,
      minimumClientVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}minimum_client_version'],
      )!,
      accessToken: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}access_token'],
      )!,
      refreshToken: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}refresh_token'],
      )!,
      isActive: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_active'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ServerSessionsTable createAlias(String alias) {
    return $ServerSessionsTable(attachedDatabase, alias);
  }
}

class ServerSession extends DataClass implements Insertable<ServerSession> {
  final String instanceId;
  final String userId;
  final String serverUrl;
  final String email;
  final String nickname;
  final bool isAdmin;
  final String userCreatedAt;
  final String syncEpoch;
  final String authEpoch;
  final int protocolVersion;
  final String minimumClientVersion;
  final String accessToken;
  final String refreshToken;
  final bool isActive;
  final String updatedAt;
  const ServerSession({
    required this.instanceId,
    required this.userId,
    required this.serverUrl,
    required this.email,
    required this.nickname,
    required this.isAdmin,
    required this.userCreatedAt,
    required this.syncEpoch,
    required this.authEpoch,
    required this.protocolVersion,
    required this.minimumClientVersion,
    required this.accessToken,
    required this.refreshToken,
    required this.isActive,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['server_url'] = Variable<String>(serverUrl);
    map['email'] = Variable<String>(email);
    map['nickname'] = Variable<String>(nickname);
    map['is_admin'] = Variable<bool>(isAdmin);
    map['user_created_at'] = Variable<String>(userCreatedAt);
    map['sync_epoch'] = Variable<String>(syncEpoch);
    map['auth_epoch'] = Variable<String>(authEpoch);
    map['protocol_version'] = Variable<int>(protocolVersion);
    map['minimum_client_version'] = Variable<String>(minimumClientVersion);
    map['access_token'] = Variable<String>(accessToken);
    map['refresh_token'] = Variable<String>(refreshToken);
    map['is_active'] = Variable<bool>(isActive);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  ServerSessionsCompanion toCompanion(bool nullToAbsent) {
    return ServerSessionsCompanion(
      instanceId: Value(instanceId),
      userId: Value(userId),
      serverUrl: Value(serverUrl),
      email: Value(email),
      nickname: Value(nickname),
      isAdmin: Value(isAdmin),
      userCreatedAt: Value(userCreatedAt),
      syncEpoch: Value(syncEpoch),
      authEpoch: Value(authEpoch),
      protocolVersion: Value(protocolVersion),
      minimumClientVersion: Value(minimumClientVersion),
      accessToken: Value(accessToken),
      refreshToken: Value(refreshToken),
      isActive: Value(isActive),
      updatedAt: Value(updatedAt),
    );
  }

  factory ServerSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ServerSession(
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      serverUrl: serializer.fromJson<String>(json['serverUrl']),
      email: serializer.fromJson<String>(json['email']),
      nickname: serializer.fromJson<String>(json['nickname']),
      isAdmin: serializer.fromJson<bool>(json['isAdmin']),
      userCreatedAt: serializer.fromJson<String>(json['userCreatedAt']),
      syncEpoch: serializer.fromJson<String>(json['syncEpoch']),
      authEpoch: serializer.fromJson<String>(json['authEpoch']),
      protocolVersion: serializer.fromJson<int>(json['protocolVersion']),
      minimumClientVersion: serializer.fromJson<String>(
        json['minimumClientVersion'],
      ),
      accessToken: serializer.fromJson<String>(json['accessToken']),
      refreshToken: serializer.fromJson<String>(json['refreshToken']),
      isActive: serializer.fromJson<bool>(json['isActive']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'serverUrl': serializer.toJson<String>(serverUrl),
      'email': serializer.toJson<String>(email),
      'nickname': serializer.toJson<String>(nickname),
      'isAdmin': serializer.toJson<bool>(isAdmin),
      'userCreatedAt': serializer.toJson<String>(userCreatedAt),
      'syncEpoch': serializer.toJson<String>(syncEpoch),
      'authEpoch': serializer.toJson<String>(authEpoch),
      'protocolVersion': serializer.toJson<int>(protocolVersion),
      'minimumClientVersion': serializer.toJson<String>(minimumClientVersion),
      'accessToken': serializer.toJson<String>(accessToken),
      'refreshToken': serializer.toJson<String>(refreshToken),
      'isActive': serializer.toJson<bool>(isActive),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  ServerSession copyWith({
    String? instanceId,
    String? userId,
    String? serverUrl,
    String? email,
    String? nickname,
    bool? isAdmin,
    String? userCreatedAt,
    String? syncEpoch,
    String? authEpoch,
    int? protocolVersion,
    String? minimumClientVersion,
    String? accessToken,
    String? refreshToken,
    bool? isActive,
    String? updatedAt,
  }) => ServerSession(
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    serverUrl: serverUrl ?? this.serverUrl,
    email: email ?? this.email,
    nickname: nickname ?? this.nickname,
    isAdmin: isAdmin ?? this.isAdmin,
    userCreatedAt: userCreatedAt ?? this.userCreatedAt,
    syncEpoch: syncEpoch ?? this.syncEpoch,
    authEpoch: authEpoch ?? this.authEpoch,
    protocolVersion: protocolVersion ?? this.protocolVersion,
    minimumClientVersion: minimumClientVersion ?? this.minimumClientVersion,
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken ?? this.refreshToken,
    isActive: isActive ?? this.isActive,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ServerSession copyWithCompanion(ServerSessionsCompanion data) {
    return ServerSession(
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      serverUrl: data.serverUrl.present ? data.serverUrl.value : this.serverUrl,
      email: data.email.present ? data.email.value : this.email,
      nickname: data.nickname.present ? data.nickname.value : this.nickname,
      isAdmin: data.isAdmin.present ? data.isAdmin.value : this.isAdmin,
      userCreatedAt: data.userCreatedAt.present
          ? data.userCreatedAt.value
          : this.userCreatedAt,
      syncEpoch: data.syncEpoch.present ? data.syncEpoch.value : this.syncEpoch,
      authEpoch: data.authEpoch.present ? data.authEpoch.value : this.authEpoch,
      protocolVersion: data.protocolVersion.present
          ? data.protocolVersion.value
          : this.protocolVersion,
      minimumClientVersion: data.minimumClientVersion.present
          ? data.minimumClientVersion.value
          : this.minimumClientVersion,
      accessToken: data.accessToken.present
          ? data.accessToken.value
          : this.accessToken,
      refreshToken: data.refreshToken.present
          ? data.refreshToken.value
          : this.refreshToken,
      isActive: data.isActive.present ? data.isActive.value : this.isActive,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ServerSession(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('serverUrl: $serverUrl, ')
          ..write('email: $email, ')
          ..write('nickname: $nickname, ')
          ..write('isAdmin: $isAdmin, ')
          ..write('userCreatedAt: $userCreatedAt, ')
          ..write('syncEpoch: $syncEpoch, ')
          ..write('authEpoch: $authEpoch, ')
          ..write('protocolVersion: $protocolVersion, ')
          ..write('minimumClientVersion: $minimumClientVersion, ')
          ..write('accessToken: $accessToken, ')
          ..write('refreshToken: $refreshToken, ')
          ..write('isActive: $isActive, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    instanceId,
    userId,
    serverUrl,
    email,
    nickname,
    isAdmin,
    userCreatedAt,
    syncEpoch,
    authEpoch,
    protocolVersion,
    minimumClientVersion,
    accessToken,
    refreshToken,
    isActive,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ServerSession &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.serverUrl == this.serverUrl &&
          other.email == this.email &&
          other.nickname == this.nickname &&
          other.isAdmin == this.isAdmin &&
          other.userCreatedAt == this.userCreatedAt &&
          other.syncEpoch == this.syncEpoch &&
          other.authEpoch == this.authEpoch &&
          other.protocolVersion == this.protocolVersion &&
          other.minimumClientVersion == this.minimumClientVersion &&
          other.accessToken == this.accessToken &&
          other.refreshToken == this.refreshToken &&
          other.isActive == this.isActive &&
          other.updatedAt == this.updatedAt);
}

class ServerSessionsCompanion extends UpdateCompanion<ServerSession> {
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> serverUrl;
  final Value<String> email;
  final Value<String> nickname;
  final Value<bool> isAdmin;
  final Value<String> userCreatedAt;
  final Value<String> syncEpoch;
  final Value<String> authEpoch;
  final Value<int> protocolVersion;
  final Value<String> minimumClientVersion;
  final Value<String> accessToken;
  final Value<String> refreshToken;
  final Value<bool> isActive;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const ServerSessionsCompanion({
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.serverUrl = const Value.absent(),
    this.email = const Value.absent(),
    this.nickname = const Value.absent(),
    this.isAdmin = const Value.absent(),
    this.userCreatedAt = const Value.absent(),
    this.syncEpoch = const Value.absent(),
    this.authEpoch = const Value.absent(),
    this.protocolVersion = const Value.absent(),
    this.minimumClientVersion = const Value.absent(),
    this.accessToken = const Value.absent(),
    this.refreshToken = const Value.absent(),
    this.isActive = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ServerSessionsCompanion.insert({
    required String instanceId,
    required String userId,
    required String serverUrl,
    required String email,
    required String nickname,
    this.isAdmin = const Value.absent(),
    required String userCreatedAt,
    required String syncEpoch,
    required String authEpoch,
    required int protocolVersion,
    required String minimumClientVersion,
    required String accessToken,
    required String refreshToken,
    this.isActive = const Value.absent(),
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : instanceId = Value(instanceId),
       userId = Value(userId),
       serverUrl = Value(serverUrl),
       email = Value(email),
       nickname = Value(nickname),
       userCreatedAt = Value(userCreatedAt),
       syncEpoch = Value(syncEpoch),
       authEpoch = Value(authEpoch),
       protocolVersion = Value(protocolVersion),
       minimumClientVersion = Value(minimumClientVersion),
       accessToken = Value(accessToken),
       refreshToken = Value(refreshToken),
       updatedAt = Value(updatedAt);
  static Insertable<ServerSession> custom({
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? serverUrl,
    Expression<String>? email,
    Expression<String>? nickname,
    Expression<bool>? isAdmin,
    Expression<String>? userCreatedAt,
    Expression<String>? syncEpoch,
    Expression<String>? authEpoch,
    Expression<int>? protocolVersion,
    Expression<String>? minimumClientVersion,
    Expression<String>? accessToken,
    Expression<String>? refreshToken,
    Expression<bool>? isActive,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (serverUrl != null) 'server_url': serverUrl,
      if (email != null) 'email': email,
      if (nickname != null) 'nickname': nickname,
      if (isAdmin != null) 'is_admin': isAdmin,
      if (userCreatedAt != null) 'user_created_at': userCreatedAt,
      if (syncEpoch != null) 'sync_epoch': syncEpoch,
      if (authEpoch != null) 'auth_epoch': authEpoch,
      if (protocolVersion != null) 'protocol_version': protocolVersion,
      if (minimumClientVersion != null)
        'minimum_client_version': minimumClientVersion,
      if (accessToken != null) 'access_token': accessToken,
      if (refreshToken != null) 'refresh_token': refreshToken,
      if (isActive != null) 'is_active': isActive,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ServerSessionsCompanion copyWith({
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? serverUrl,
    Value<String>? email,
    Value<String>? nickname,
    Value<bool>? isAdmin,
    Value<String>? userCreatedAt,
    Value<String>? syncEpoch,
    Value<String>? authEpoch,
    Value<int>? protocolVersion,
    Value<String>? minimumClientVersion,
    Value<String>? accessToken,
    Value<String>? refreshToken,
    Value<bool>? isActive,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return ServerSessionsCompanion(
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      serverUrl: serverUrl ?? this.serverUrl,
      email: email ?? this.email,
      nickname: nickname ?? this.nickname,
      isAdmin: isAdmin ?? this.isAdmin,
      userCreatedAt: userCreatedAt ?? this.userCreatedAt,
      syncEpoch: syncEpoch ?? this.syncEpoch,
      authEpoch: authEpoch ?? this.authEpoch,
      protocolVersion: protocolVersion ?? this.protocolVersion,
      minimumClientVersion: minimumClientVersion ?? this.minimumClientVersion,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      isActive: isActive ?? this.isActive,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (serverUrl.present) {
      map['server_url'] = Variable<String>(serverUrl.value);
    }
    if (email.present) {
      map['email'] = Variable<String>(email.value);
    }
    if (nickname.present) {
      map['nickname'] = Variable<String>(nickname.value);
    }
    if (isAdmin.present) {
      map['is_admin'] = Variable<bool>(isAdmin.value);
    }
    if (userCreatedAt.present) {
      map['user_created_at'] = Variable<String>(userCreatedAt.value);
    }
    if (syncEpoch.present) {
      map['sync_epoch'] = Variable<String>(syncEpoch.value);
    }
    if (authEpoch.present) {
      map['auth_epoch'] = Variable<String>(authEpoch.value);
    }
    if (protocolVersion.present) {
      map['protocol_version'] = Variable<int>(protocolVersion.value);
    }
    if (minimumClientVersion.present) {
      map['minimum_client_version'] = Variable<String>(
        minimumClientVersion.value,
      );
    }
    if (accessToken.present) {
      map['access_token'] = Variable<String>(accessToken.value);
    }
    if (refreshToken.present) {
      map['refresh_token'] = Variable<String>(refreshToken.value);
    }
    if (isActive.present) {
      map['is_active'] = Variable<bool>(isActive.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ServerSessionsCompanion(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('serverUrl: $serverUrl, ')
          ..write('email: $email, ')
          ..write('nickname: $nickname, ')
          ..write('isAdmin: $isAdmin, ')
          ..write('userCreatedAt: $userCreatedAt, ')
          ..write('syncEpoch: $syncEpoch, ')
          ..write('authEpoch: $authEpoch, ')
          ..write('protocolVersion: $protocolVersion, ')
          ..write('minimumClientVersion: $minimumClientVersion, ')
          ..write('accessToken: $accessToken, ')
          ..write('refreshToken: $refreshToken, ')
          ..write('isActive: $isActive, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncCursorsTable extends SyncCursors
    with TableInfo<$SyncCursorsTable, SyncCursor> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncCursorsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeKeyMeta = const VerificationMeta(
    'scopeKey',
  );
  @override
  late final GeneratedColumn<String> scopeKey = GeneratedColumn<String>(
    'scope_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _syncEpochMeta = const VerificationMeta(
    'syncEpoch',
  );
  @override
  late final GeneratedColumn<String> syncEpoch = GeneratedColumn<String>(
    'sync_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _membershipEpochMeta = const VerificationMeta(
    'membershipEpoch',
  );
  @override
  late final GeneratedColumn<String> membershipEpoch = GeneratedColumn<String>(
    'membership_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  static const VerificationMeta _contentEpochMeta = const VerificationMeta(
    'contentEpoch',
  );
  @override
  late final GeneratedColumn<String> contentEpoch = GeneratedColumn<String>(
    'content_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  static const VerificationMeta _lastSyncedAtMeta = const VerificationMeta(
    'lastSyncedAt',
  );
  @override
  late final GeneratedColumn<String> lastSyncedAt = GeneratedColumn<String>(
    'last_synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSyncStatusMeta = const VerificationMeta(
    'lastSyncStatus',
  );
  @override
  late final GeneratedColumn<String> lastSyncStatus = GeneratedColumn<String>(
    'last_sync_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('initial'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    instanceId,
    userId,
    scopeKey,
    scope,
    ledgerId,
    syncEpoch,
    membershipEpoch,
    contentEpoch,
    lastSeq,
    lastSyncedAt,
    lastSyncStatus,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_cursors';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncCursor> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('scope_key')) {
      context.handle(
        _scopeKeyMeta,
        scopeKey.isAcceptableOrUnknown(data['scope_key']!, _scopeKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeKeyMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    }
    if (data.containsKey('sync_epoch')) {
      context.handle(
        _syncEpochMeta,
        syncEpoch.isAcceptableOrUnknown(data['sync_epoch']!, _syncEpochMeta),
      );
    } else if (isInserting) {
      context.missing(_syncEpochMeta);
    }
    if (data.containsKey('membership_epoch')) {
      context.handle(
        _membershipEpochMeta,
        membershipEpoch.isAcceptableOrUnknown(
          data['membership_epoch']!,
          _membershipEpochMeta,
        ),
      );
    }
    if (data.containsKey('content_epoch')) {
      context.handle(
        _contentEpochMeta,
        contentEpoch.isAcceptableOrUnknown(
          data['content_epoch']!,
          _contentEpochMeta,
        ),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    }
    if (data.containsKey('last_synced_at')) {
      context.handle(
        _lastSyncedAtMeta,
        lastSyncedAt.isAcceptableOrUnknown(
          data['last_synced_at']!,
          _lastSyncedAtMeta,
        ),
      );
    }
    if (data.containsKey('last_sync_status')) {
      context.handle(
        _lastSyncStatusMeta,
        lastSyncStatus.isAcceptableOrUnknown(
          data['last_sync_status']!,
          _lastSyncStatusMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {
    instanceId,
    userId,
    scopeKey,
    syncEpoch,
    membershipEpoch,
  };
  @override
  SyncCursor map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncCursor(
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      scopeKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope_key'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      ),
      syncEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_epoch'],
      )!,
      membershipEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}membership_epoch'],
      )!,
      contentEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_epoch'],
      )!,
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
      lastSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_synced_at'],
      ),
      lastSyncStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_sync_status'],
      )!,
    );
  }

  @override
  $SyncCursorsTable createAlias(String alias) {
    return $SyncCursorsTable(attachedDatabase, alias);
  }
}

class SyncCursor extends DataClass implements Insertable<SyncCursor> {
  final String instanceId;
  final String userId;
  final String scopeKey;
  final String scope;
  final String? ledgerId;
  final String syncEpoch;
  final String membershipEpoch;
  final String contentEpoch;
  final String lastSeq;
  final String? lastSyncedAt;
  final String lastSyncStatus;
  const SyncCursor({
    required this.instanceId,
    required this.userId,
    required this.scopeKey,
    required this.scope,
    this.ledgerId,
    required this.syncEpoch,
    required this.membershipEpoch,
    required this.contentEpoch,
    required this.lastSeq,
    this.lastSyncedAt,
    required this.lastSyncStatus,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['scope_key'] = Variable<String>(scopeKey);
    map['scope'] = Variable<String>(scope);
    if (!nullToAbsent || ledgerId != null) {
      map['ledger_id'] = Variable<String>(ledgerId);
    }
    map['sync_epoch'] = Variable<String>(syncEpoch);
    map['membership_epoch'] = Variable<String>(membershipEpoch);
    map['content_epoch'] = Variable<String>(contentEpoch);
    map['last_seq'] = Variable<String>(lastSeq);
    if (!nullToAbsent || lastSyncedAt != null) {
      map['last_synced_at'] = Variable<String>(lastSyncedAt);
    }
    map['last_sync_status'] = Variable<String>(lastSyncStatus);
    return map;
  }

  SyncCursorsCompanion toCompanion(bool nullToAbsent) {
    return SyncCursorsCompanion(
      instanceId: Value(instanceId),
      userId: Value(userId),
      scopeKey: Value(scopeKey),
      scope: Value(scope),
      ledgerId: ledgerId == null && nullToAbsent
          ? const Value.absent()
          : Value(ledgerId),
      syncEpoch: Value(syncEpoch),
      membershipEpoch: Value(membershipEpoch),
      contentEpoch: Value(contentEpoch),
      lastSeq: Value(lastSeq),
      lastSyncedAt: lastSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncedAt),
      lastSyncStatus: Value(lastSyncStatus),
    );
  }

  factory SyncCursor.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncCursor(
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      scopeKey: serializer.fromJson<String>(json['scopeKey']),
      scope: serializer.fromJson<String>(json['scope']),
      ledgerId: serializer.fromJson<String?>(json['ledgerId']),
      syncEpoch: serializer.fromJson<String>(json['syncEpoch']),
      membershipEpoch: serializer.fromJson<String>(json['membershipEpoch']),
      contentEpoch: serializer.fromJson<String>(json['contentEpoch']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
      lastSyncedAt: serializer.fromJson<String?>(json['lastSyncedAt']),
      lastSyncStatus: serializer.fromJson<String>(json['lastSyncStatus']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'scopeKey': serializer.toJson<String>(scopeKey),
      'scope': serializer.toJson<String>(scope),
      'ledgerId': serializer.toJson<String?>(ledgerId),
      'syncEpoch': serializer.toJson<String>(syncEpoch),
      'membershipEpoch': serializer.toJson<String>(membershipEpoch),
      'contentEpoch': serializer.toJson<String>(contentEpoch),
      'lastSeq': serializer.toJson<String>(lastSeq),
      'lastSyncedAt': serializer.toJson<String?>(lastSyncedAt),
      'lastSyncStatus': serializer.toJson<String>(lastSyncStatus),
    };
  }

  SyncCursor copyWith({
    String? instanceId,
    String? userId,
    String? scopeKey,
    String? scope,
    Value<String?> ledgerId = const Value.absent(),
    String? syncEpoch,
    String? membershipEpoch,
    String? contentEpoch,
    String? lastSeq,
    Value<String?> lastSyncedAt = const Value.absent(),
    String? lastSyncStatus,
  }) => SyncCursor(
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    scopeKey: scopeKey ?? this.scopeKey,
    scope: scope ?? this.scope,
    ledgerId: ledgerId.present ? ledgerId.value : this.ledgerId,
    syncEpoch: syncEpoch ?? this.syncEpoch,
    membershipEpoch: membershipEpoch ?? this.membershipEpoch,
    contentEpoch: contentEpoch ?? this.contentEpoch,
    lastSeq: lastSeq ?? this.lastSeq,
    lastSyncedAt: lastSyncedAt.present ? lastSyncedAt.value : this.lastSyncedAt,
    lastSyncStatus: lastSyncStatus ?? this.lastSyncStatus,
  );
  SyncCursor copyWithCompanion(SyncCursorsCompanion data) {
    return SyncCursor(
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      scopeKey: data.scopeKey.present ? data.scopeKey.value : this.scopeKey,
      scope: data.scope.present ? data.scope.value : this.scope,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      syncEpoch: data.syncEpoch.present ? data.syncEpoch.value : this.syncEpoch,
      membershipEpoch: data.membershipEpoch.present
          ? data.membershipEpoch.value
          : this.membershipEpoch,
      contentEpoch: data.contentEpoch.present
          ? data.contentEpoch.value
          : this.contentEpoch,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
      lastSyncedAt: data.lastSyncedAt.present
          ? data.lastSyncedAt.value
          : this.lastSyncedAt,
      lastSyncStatus: data.lastSyncStatus.present
          ? data.lastSyncStatus.value
          : this.lastSyncStatus,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncCursor(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('scopeKey: $scopeKey, ')
          ..write('scope: $scope, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('syncEpoch: $syncEpoch, ')
          ..write('membershipEpoch: $membershipEpoch, ')
          ..write('contentEpoch: $contentEpoch, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('lastSyncStatus: $lastSyncStatus')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    instanceId,
    userId,
    scopeKey,
    scope,
    ledgerId,
    syncEpoch,
    membershipEpoch,
    contentEpoch,
    lastSeq,
    lastSyncedAt,
    lastSyncStatus,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncCursor &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.scopeKey == this.scopeKey &&
          other.scope == this.scope &&
          other.ledgerId == this.ledgerId &&
          other.syncEpoch == this.syncEpoch &&
          other.membershipEpoch == this.membershipEpoch &&
          other.contentEpoch == this.contentEpoch &&
          other.lastSeq == this.lastSeq &&
          other.lastSyncedAt == this.lastSyncedAt &&
          other.lastSyncStatus == this.lastSyncStatus);
}

class SyncCursorsCompanion extends UpdateCompanion<SyncCursor> {
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> scopeKey;
  final Value<String> scope;
  final Value<String?> ledgerId;
  final Value<String> syncEpoch;
  final Value<String> membershipEpoch;
  final Value<String> contentEpoch;
  final Value<String> lastSeq;
  final Value<String?> lastSyncedAt;
  final Value<String> lastSyncStatus;
  final Value<int> rowid;
  const SyncCursorsCompanion({
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.scopeKey = const Value.absent(),
    this.scope = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.syncEpoch = const Value.absent(),
    this.membershipEpoch = const Value.absent(),
    this.contentEpoch = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.lastSyncStatus = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncCursorsCompanion.insert({
    required String instanceId,
    required String userId,
    required String scopeKey,
    required String scope,
    this.ledgerId = const Value.absent(),
    required String syncEpoch,
    this.membershipEpoch = const Value.absent(),
    this.contentEpoch = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.lastSyncStatus = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : instanceId = Value(instanceId),
       userId = Value(userId),
       scopeKey = Value(scopeKey),
       scope = Value(scope),
       syncEpoch = Value(syncEpoch);
  static Insertable<SyncCursor> custom({
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? scopeKey,
    Expression<String>? scope,
    Expression<String>? ledgerId,
    Expression<String>? syncEpoch,
    Expression<String>? membershipEpoch,
    Expression<String>? contentEpoch,
    Expression<String>? lastSeq,
    Expression<String>? lastSyncedAt,
    Expression<String>? lastSyncStatus,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (scopeKey != null) 'scope_key': scopeKey,
      if (scope != null) 'scope': scope,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (syncEpoch != null) 'sync_epoch': syncEpoch,
      if (membershipEpoch != null) 'membership_epoch': membershipEpoch,
      if (contentEpoch != null) 'content_epoch': contentEpoch,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (lastSyncedAt != null) 'last_synced_at': lastSyncedAt,
      if (lastSyncStatus != null) 'last_sync_status': lastSyncStatus,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncCursorsCompanion copyWith({
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? scopeKey,
    Value<String>? scope,
    Value<String?>? ledgerId,
    Value<String>? syncEpoch,
    Value<String>? membershipEpoch,
    Value<String>? contentEpoch,
    Value<String>? lastSeq,
    Value<String?>? lastSyncedAt,
    Value<String>? lastSyncStatus,
    Value<int>? rowid,
  }) {
    return SyncCursorsCompanion(
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      scopeKey: scopeKey ?? this.scopeKey,
      scope: scope ?? this.scope,
      ledgerId: ledgerId ?? this.ledgerId,
      syncEpoch: syncEpoch ?? this.syncEpoch,
      membershipEpoch: membershipEpoch ?? this.membershipEpoch,
      contentEpoch: contentEpoch ?? this.contentEpoch,
      lastSeq: lastSeq ?? this.lastSeq,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastSyncStatus: lastSyncStatus ?? this.lastSyncStatus,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (scopeKey.present) {
      map['scope_key'] = Variable<String>(scopeKey.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (syncEpoch.present) {
      map['sync_epoch'] = Variable<String>(syncEpoch.value);
    }
    if (membershipEpoch.present) {
      map['membership_epoch'] = Variable<String>(membershipEpoch.value);
    }
    if (contentEpoch.present) {
      map['content_epoch'] = Variable<String>(contentEpoch.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (lastSyncedAt.present) {
      map['last_synced_at'] = Variable<String>(lastSyncedAt.value);
    }
    if (lastSyncStatus.present) {
      map['last_sync_status'] = Variable<String>(lastSyncStatus.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncCursorsCompanion(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('scopeKey: $scopeKey, ')
          ..write('scope: $scope, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('syncEpoch: $syncEpoch, ')
          ..write('membershipEpoch: $membershipEpoch, ')
          ..write('contentEpoch: $contentEpoch, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('lastSyncStatus: $lastSyncStatus, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalLedgersTable extends LocalLedgers
    with TableInfo<$LocalLedgersTable, LocalLedger> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalLedgersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerTypeMeta = const VerificationMeta(
    'ledgerType',
  );
  @override
  late final GeneratedColumn<String> ledgerType = GeneratedColumn<String>(
    'ledger_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverKeyMeta = const VerificationMeta(
    'coverKey',
  );
  @override
  late final GeneratedColumn<String> coverKey = GeneratedColumn<String>(
    'cover_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isInitialMeta = const VerificationMeta(
    'isInitial',
  );
  @override
  late final GeneratedColumn<bool> isInitial = GeneratedColumn<bool>(
    'is_initial',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_initial" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _ledgerVersionMeta = const VerificationMeta(
    'ledgerVersion',
  );
  @override
  late final GeneratedColumn<String> ledgerVersion = GeneratedColumn<String>(
    'ledger_version',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentEpochMeta = const VerificationMeta(
    'contentEpoch',
  );
  @override
  late final GeneratedColumn<String> contentEpoch = GeneratedColumn<String>(
    'content_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _membershipStatusMeta = const VerificationMeta(
    'membershipStatus',
  );
  @override
  late final GeneratedColumn<String> membershipStatus = GeneratedColumn<String>(
    'membership_status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _membershipEpochMeta = const VerificationMeta(
    'membershipEpoch',
  );
  @override
  late final GeneratedColumn<String> membershipEpoch = GeneratedColumn<String>(
    'membership_epoch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hiddenAtMeta = const VerificationMeta(
    'hiddenAt',
  );
  @override
  late final GeneratedColumn<String> hiddenAt = GeneratedColumn<String>(
    'hidden_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _joinedAtMeta = const VerificationMeta(
    'joinedAt',
  );
  @override
  late final GeneratedColumn<String> joinedAt = GeneratedColumn<String>(
    'joined_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    name,
    ledgerType,
    coverKey,
    isInitial,
    ledgerVersion,
    contentEpoch,
    role,
    membershipStatus,
    membershipEpoch,
    hiddenAt,
    joinedAt,
    createdAt,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_ledgers';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalLedger> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('ledger_type')) {
      context.handle(
        _ledgerTypeMeta,
        ledgerType.isAcceptableOrUnknown(data['ledger_type']!, _ledgerTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_ledgerTypeMeta);
    }
    if (data.containsKey('cover_key')) {
      context.handle(
        _coverKeyMeta,
        coverKey.isAcceptableOrUnknown(data['cover_key']!, _coverKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_coverKeyMeta);
    }
    if (data.containsKey('is_initial')) {
      context.handle(
        _isInitialMeta,
        isInitial.isAcceptableOrUnknown(data['is_initial']!, _isInitialMeta),
      );
    }
    if (data.containsKey('ledger_version')) {
      context.handle(
        _ledgerVersionMeta,
        ledgerVersion.isAcceptableOrUnknown(
          data['ledger_version']!,
          _ledgerVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ledgerVersionMeta);
    }
    if (data.containsKey('content_epoch')) {
      context.handle(
        _contentEpochMeta,
        contentEpoch.isAcceptableOrUnknown(
          data['content_epoch']!,
          _contentEpochMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contentEpochMeta);
    }
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('membership_status')) {
      context.handle(
        _membershipStatusMeta,
        membershipStatus.isAcceptableOrUnknown(
          data['membership_status']!,
          _membershipStatusMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_membershipStatusMeta);
    }
    if (data.containsKey('membership_epoch')) {
      context.handle(
        _membershipEpochMeta,
        membershipEpoch.isAcceptableOrUnknown(
          data['membership_epoch']!,
          _membershipEpochMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_membershipEpochMeta);
    }
    if (data.containsKey('hidden_at')) {
      context.handle(
        _hiddenAtMeta,
        hiddenAt.isAcceptableOrUnknown(data['hidden_at']!, _hiddenAtMeta),
      );
    }
    if (data.containsKey('joined_at')) {
      context.handle(
        _joinedAtMeta,
        joinedAt.isAcceptableOrUnknown(data['joined_at']!, _joinedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_joinedAtMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalLedger map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalLedger(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      ledgerType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_type'],
      )!,
      coverKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_key'],
      )!,
      isInitial: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_initial'],
      )!,
      ledgerVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_version'],
      )!,
      contentEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_epoch'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      membershipStatus: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}membership_status'],
      )!,
      membershipEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}membership_epoch'],
      )!,
      hiddenAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}hidden_at'],
      ),
      joinedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}joined_at'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $LocalLedgersTable createAlias(String alias) {
    return $LocalLedgersTable(attachedDatabase, alias);
  }
}

class LocalLedger extends DataClass implements Insertable<LocalLedger> {
  final String id;
  final String instanceId;
  final String userId;
  final String name;
  final String ledgerType;
  final String coverKey;
  final bool isInitial;
  final String ledgerVersion;
  final String contentEpoch;
  final String role;
  final String membershipStatus;
  final String membershipEpoch;
  final String? hiddenAt;
  final String joinedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  const LocalLedger({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.name,
    required this.ledgerType,
    required this.coverKey,
    required this.isInitial,
    required this.ledgerVersion,
    required this.contentEpoch,
    required this.role,
    required this.membershipStatus,
    required this.membershipEpoch,
    this.hiddenAt,
    required this.joinedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['name'] = Variable<String>(name);
    map['ledger_type'] = Variable<String>(ledgerType);
    map['cover_key'] = Variable<String>(coverKey);
    map['is_initial'] = Variable<bool>(isInitial);
    map['ledger_version'] = Variable<String>(ledgerVersion);
    map['content_epoch'] = Variable<String>(contentEpoch);
    map['role'] = Variable<String>(role);
    map['membership_status'] = Variable<String>(membershipStatus);
    map['membership_epoch'] = Variable<String>(membershipEpoch);
    if (!nullToAbsent || hiddenAt != null) {
      map['hidden_at'] = Variable<String>(hiddenAt);
    }
    map['joined_at'] = Variable<String>(joinedAt);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    return map;
  }

  LocalLedgersCompanion toCompanion(bool nullToAbsent) {
    return LocalLedgersCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      name: Value(name),
      ledgerType: Value(ledgerType),
      coverKey: Value(coverKey),
      isInitial: Value(isInitial),
      ledgerVersion: Value(ledgerVersion),
      contentEpoch: Value(contentEpoch),
      role: Value(role),
      membershipStatus: Value(membershipStatus),
      membershipEpoch: Value(membershipEpoch),
      hiddenAt: hiddenAt == null && nullToAbsent
          ? const Value.absent()
          : Value(hiddenAt),
      joinedAt: Value(joinedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory LocalLedger.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalLedger(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      name: serializer.fromJson<String>(json['name']),
      ledgerType: serializer.fromJson<String>(json['ledgerType']),
      coverKey: serializer.fromJson<String>(json['coverKey']),
      isInitial: serializer.fromJson<bool>(json['isInitial']),
      ledgerVersion: serializer.fromJson<String>(json['ledgerVersion']),
      contentEpoch: serializer.fromJson<String>(json['contentEpoch']),
      role: serializer.fromJson<String>(json['role']),
      membershipStatus: serializer.fromJson<String>(json['membershipStatus']),
      membershipEpoch: serializer.fromJson<String>(json['membershipEpoch']),
      hiddenAt: serializer.fromJson<String?>(json['hiddenAt']),
      joinedAt: serializer.fromJson<String>(json['joinedAt']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'name': serializer.toJson<String>(name),
      'ledgerType': serializer.toJson<String>(ledgerType),
      'coverKey': serializer.toJson<String>(coverKey),
      'isInitial': serializer.toJson<bool>(isInitial),
      'ledgerVersion': serializer.toJson<String>(ledgerVersion),
      'contentEpoch': serializer.toJson<String>(contentEpoch),
      'role': serializer.toJson<String>(role),
      'membershipStatus': serializer.toJson<String>(membershipStatus),
      'membershipEpoch': serializer.toJson<String>(membershipEpoch),
      'hiddenAt': serializer.toJson<String?>(hiddenAt),
      'joinedAt': serializer.toJson<String>(joinedAt),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
    };
  }

  LocalLedger copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? name,
    String? ledgerType,
    String? coverKey,
    bool? isInitial,
    String? ledgerVersion,
    String? contentEpoch,
    String? role,
    String? membershipStatus,
    String? membershipEpoch,
    Value<String?> hiddenAt = const Value.absent(),
    String? joinedAt,
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
  }) => LocalLedger(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    name: name ?? this.name,
    ledgerType: ledgerType ?? this.ledgerType,
    coverKey: coverKey ?? this.coverKey,
    isInitial: isInitial ?? this.isInitial,
    ledgerVersion: ledgerVersion ?? this.ledgerVersion,
    contentEpoch: contentEpoch ?? this.contentEpoch,
    role: role ?? this.role,
    membershipStatus: membershipStatus ?? this.membershipStatus,
    membershipEpoch: membershipEpoch ?? this.membershipEpoch,
    hiddenAt: hiddenAt.present ? hiddenAt.value : this.hiddenAt,
    joinedAt: joinedAt ?? this.joinedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  LocalLedger copyWithCompanion(LocalLedgersCompanion data) {
    return LocalLedger(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      name: data.name.present ? data.name.value : this.name,
      ledgerType: data.ledgerType.present
          ? data.ledgerType.value
          : this.ledgerType,
      coverKey: data.coverKey.present ? data.coverKey.value : this.coverKey,
      isInitial: data.isInitial.present ? data.isInitial.value : this.isInitial,
      ledgerVersion: data.ledgerVersion.present
          ? data.ledgerVersion.value
          : this.ledgerVersion,
      contentEpoch: data.contentEpoch.present
          ? data.contentEpoch.value
          : this.contentEpoch,
      role: data.role.present ? data.role.value : this.role,
      membershipStatus: data.membershipStatus.present
          ? data.membershipStatus.value
          : this.membershipStatus,
      membershipEpoch: data.membershipEpoch.present
          ? data.membershipEpoch.value
          : this.membershipEpoch,
      hiddenAt: data.hiddenAt.present ? data.hiddenAt.value : this.hiddenAt,
      joinedAt: data.joinedAt.present ? data.joinedAt.value : this.joinedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalLedger(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('ledgerType: $ledgerType, ')
          ..write('coverKey: $coverKey, ')
          ..write('isInitial: $isInitial, ')
          ..write('ledgerVersion: $ledgerVersion, ')
          ..write('contentEpoch: $contentEpoch, ')
          ..write('role: $role, ')
          ..write('membershipStatus: $membershipStatus, ')
          ..write('membershipEpoch: $membershipEpoch, ')
          ..write('hiddenAt: $hiddenAt, ')
          ..write('joinedAt: $joinedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    instanceId,
    userId,
    name,
    ledgerType,
    coverKey,
    isInitial,
    ledgerVersion,
    contentEpoch,
    role,
    membershipStatus,
    membershipEpoch,
    hiddenAt,
    joinedAt,
    createdAt,
    updatedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalLedger &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.name == this.name &&
          other.ledgerType == this.ledgerType &&
          other.coverKey == this.coverKey &&
          other.isInitial == this.isInitial &&
          other.ledgerVersion == this.ledgerVersion &&
          other.contentEpoch == this.contentEpoch &&
          other.role == this.role &&
          other.membershipStatus == this.membershipStatus &&
          other.membershipEpoch == this.membershipEpoch &&
          other.hiddenAt == this.hiddenAt &&
          other.joinedAt == this.joinedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class LocalLedgersCompanion extends UpdateCompanion<LocalLedger> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> name;
  final Value<String> ledgerType;
  final Value<String> coverKey;
  final Value<bool> isInitial;
  final Value<String> ledgerVersion;
  final Value<String> contentEpoch;
  final Value<String> role;
  final Value<String> membershipStatus;
  final Value<String> membershipEpoch;
  final Value<String?> hiddenAt;
  final Value<String> joinedAt;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<int> rowid;
  const LocalLedgersCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.name = const Value.absent(),
    this.ledgerType = const Value.absent(),
    this.coverKey = const Value.absent(),
    this.isInitial = const Value.absent(),
    this.ledgerVersion = const Value.absent(),
    this.contentEpoch = const Value.absent(),
    this.role = const Value.absent(),
    this.membershipStatus = const Value.absent(),
    this.membershipEpoch = const Value.absent(),
    this.hiddenAt = const Value.absent(),
    this.joinedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalLedgersCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String name,
    required String ledgerType,
    required String coverKey,
    this.isInitial = const Value.absent(),
    required String ledgerVersion,
    required String contentEpoch,
    required String role,
    required String membershipStatus,
    required String membershipEpoch,
    this.hiddenAt = const Value.absent(),
    required String joinedAt,
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       name = Value(name),
       ledgerType = Value(ledgerType),
       coverKey = Value(coverKey),
       ledgerVersion = Value(ledgerVersion),
       contentEpoch = Value(contentEpoch),
       role = Value(role),
       membershipStatus = Value(membershipStatus),
       membershipEpoch = Value(membershipEpoch),
       joinedAt = Value(joinedAt),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalLedger> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? name,
    Expression<String>? ledgerType,
    Expression<String>? coverKey,
    Expression<bool>? isInitial,
    Expression<String>? ledgerVersion,
    Expression<String>? contentEpoch,
    Expression<String>? role,
    Expression<String>? membershipStatus,
    Expression<String>? membershipEpoch,
    Expression<String>? hiddenAt,
    Expression<String>? joinedAt,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (name != null) 'name': name,
      if (ledgerType != null) 'ledger_type': ledgerType,
      if (coverKey != null) 'cover_key': coverKey,
      if (isInitial != null) 'is_initial': isInitial,
      if (ledgerVersion != null) 'ledger_version': ledgerVersion,
      if (contentEpoch != null) 'content_epoch': contentEpoch,
      if (role != null) 'role': role,
      if (membershipStatus != null) 'membership_status': membershipStatus,
      if (membershipEpoch != null) 'membership_epoch': membershipEpoch,
      if (hiddenAt != null) 'hidden_at': hiddenAt,
      if (joinedAt != null) 'joined_at': joinedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalLedgersCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? name,
    Value<String>? ledgerType,
    Value<String>? coverKey,
    Value<bool>? isInitial,
    Value<String>? ledgerVersion,
    Value<String>? contentEpoch,
    Value<String>? role,
    Value<String>? membershipStatus,
    Value<String>? membershipEpoch,
    Value<String?>? hiddenAt,
    Value<String>? joinedAt,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<int>? rowid,
  }) {
    return LocalLedgersCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      ledgerType: ledgerType ?? this.ledgerType,
      coverKey: coverKey ?? this.coverKey,
      isInitial: isInitial ?? this.isInitial,
      ledgerVersion: ledgerVersion ?? this.ledgerVersion,
      contentEpoch: contentEpoch ?? this.contentEpoch,
      role: role ?? this.role,
      membershipStatus: membershipStatus ?? this.membershipStatus,
      membershipEpoch: membershipEpoch ?? this.membershipEpoch,
      hiddenAt: hiddenAt ?? this.hiddenAt,
      joinedAt: joinedAt ?? this.joinedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (ledgerType.present) {
      map['ledger_type'] = Variable<String>(ledgerType.value);
    }
    if (coverKey.present) {
      map['cover_key'] = Variable<String>(coverKey.value);
    }
    if (isInitial.present) {
      map['is_initial'] = Variable<bool>(isInitial.value);
    }
    if (ledgerVersion.present) {
      map['ledger_version'] = Variable<String>(ledgerVersion.value);
    }
    if (contentEpoch.present) {
      map['content_epoch'] = Variable<String>(contentEpoch.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (membershipStatus.present) {
      map['membership_status'] = Variable<String>(membershipStatus.value);
    }
    if (membershipEpoch.present) {
      map['membership_epoch'] = Variable<String>(membershipEpoch.value);
    }
    if (hiddenAt.present) {
      map['hidden_at'] = Variable<String>(hiddenAt.value);
    }
    if (joinedAt.present) {
      map['joined_at'] = Variable<String>(joinedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalLedgersCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('ledgerType: $ledgerType, ')
          ..write('coverKey: $coverKey, ')
          ..write('isInitial: $isInitial, ')
          ..write('ledgerVersion: $ledgerVersion, ')
          ..write('contentEpoch: $contentEpoch, ')
          ..write('role: $role, ')
          ..write('membershipStatus: $membershipStatus, ')
          ..write('membershipEpoch: $membershipEpoch, ')
          ..write('hiddenAt: $hiddenAt, ')
          ..write('joinedAt: $joinedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalLedgerBoundAccountsTable extends LocalLedgerBoundAccounts
    with TableInfo<$LocalLedgerBoundAccountsTable, LocalLedgerBoundAccount> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalLedgerBoundAccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerUserIdMeta = const VerificationMeta(
    'ownerUserId',
  );
  @override
  late final GeneratedColumn<String> ownerUserId = GeneratedColumn<String>(
    'owner_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerNicknameMeta = const VerificationMeta(
    'ownerNickname',
  );
  @override
  late final GeneratedColumn<String> ownerNickname = GeneratedColumn<String>(
    'owner_nickname',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _boundByUserIdMeta = const VerificationMeta(
    'boundByUserId',
  );
  @override
  late final GeneratedColumn<String> boundByUserId = GeneratedColumn<String>(
    'bound_by_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountGroupMeta = const VerificationMeta(
    'accountGroup',
  );
  @override
  late final GeneratedColumn<String> accountGroup = GeneratedColumn<String>(
    'account_group',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subTypeMeta = const VerificationMeta(
    'subType',
  );
  @override
  late final GeneratedColumn<String> subType = GeneratedColumn<String>(
    'sub_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _currentBalanceCentMeta =
      const VerificationMeta('currentBalanceCent');
  @override
  late final GeneratedColumn<int> currentBalanceCent = GeneratedColumn<int>(
    'current_balance_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _creditLimitCentMeta = const VerificationMeta(
    'creditLimitCent',
  );
  @override
  late final GeneratedColumn<int> creditLimitCent = GeneratedColumn<int>(
    'credit_limit_cent',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<String> archivedAt = GeneratedColumn<String>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    instanceId,
    userId,
    ledgerId,
    accountId,
    ownerUserId,
    ownerNickname,
    boundByUserId,
    accountGroup,
    subType,
    iconKey,
    name,
    note,
    currentBalanceCent,
    creditLimitCent,
    archivedAt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_ledger_bound_accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalLedgerBoundAccount> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_ledgerIdMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('owner_user_id')) {
      context.handle(
        _ownerUserIdMeta,
        ownerUserId.isAcceptableOrUnknown(
          data['owner_user_id']!,
          _ownerUserIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ownerUserIdMeta);
    }
    if (data.containsKey('owner_nickname')) {
      context.handle(
        _ownerNicknameMeta,
        ownerNickname.isAcceptableOrUnknown(
          data['owner_nickname']!,
          _ownerNicknameMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ownerNicknameMeta);
    }
    if (data.containsKey('bound_by_user_id')) {
      context.handle(
        _boundByUserIdMeta,
        boundByUserId.isAcceptableOrUnknown(
          data['bound_by_user_id']!,
          _boundByUserIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_boundByUserIdMeta);
    }
    if (data.containsKey('account_group')) {
      context.handle(
        _accountGroupMeta,
        accountGroup.isAcceptableOrUnknown(
          data['account_group']!,
          _accountGroupMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accountGroupMeta);
    }
    if (data.containsKey('sub_type')) {
      context.handle(
        _subTypeMeta,
        subType.isAcceptableOrUnknown(data['sub_type']!, _subTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_subTypeMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_iconKeyMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('current_balance_cent')) {
      context.handle(
        _currentBalanceCentMeta,
        currentBalanceCent.isAcceptableOrUnknown(
          data['current_balance_cent']!,
          _currentBalanceCentMeta,
        ),
      );
    }
    if (data.containsKey('credit_limit_cent')) {
      context.handle(
        _creditLimitCentMeta,
        creditLimitCent.isAcceptableOrUnknown(
          data['credit_limit_cent']!,
          _creditLimitCentMeta,
        ),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {
    instanceId,
    userId,
    ledgerId,
    accountId,
  };
  @override
  LocalLedgerBoundAccount map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalLedgerBoundAccount(
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      ownerUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_user_id'],
      )!,
      ownerNickname: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_nickname'],
      )!,
      boundByUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}bound_by_user_id'],
      )!,
      accountGroup: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_group'],
      )!,
      subType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sub_type'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      currentBalanceCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}current_balance_cent'],
      )!,
      creditLimitCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}credit_limit_cent'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}archived_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $LocalLedgerBoundAccountsTable createAlias(String alias) {
    return $LocalLedgerBoundAccountsTable(attachedDatabase, alias);
  }
}

class LocalLedgerBoundAccount extends DataClass
    implements Insertable<LocalLedgerBoundAccount> {
  final String instanceId;
  final String userId;
  final String ledgerId;
  final String accountId;
  final String ownerUserId;
  final String ownerNickname;
  final String boundByUserId;
  final String accountGroup;
  final String subType;
  final String iconKey;
  final String name;
  final String? note;
  final int currentBalanceCent;
  final int? creditLimitCent;
  final String? archivedAt;
  final String createdAt;
  const LocalLedgerBoundAccount({
    required this.instanceId,
    required this.userId,
    required this.ledgerId,
    required this.accountId,
    required this.ownerUserId,
    required this.ownerNickname,
    required this.boundByUserId,
    required this.accountGroup,
    required this.subType,
    required this.iconKey,
    required this.name,
    this.note,
    required this.currentBalanceCent,
    this.creditLimitCent,
    this.archivedAt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['ledger_id'] = Variable<String>(ledgerId);
    map['account_id'] = Variable<String>(accountId);
    map['owner_user_id'] = Variable<String>(ownerUserId);
    map['owner_nickname'] = Variable<String>(ownerNickname);
    map['bound_by_user_id'] = Variable<String>(boundByUserId);
    map['account_group'] = Variable<String>(accountGroup);
    map['sub_type'] = Variable<String>(subType);
    map['icon_key'] = Variable<String>(iconKey);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['current_balance_cent'] = Variable<int>(currentBalanceCent);
    if (!nullToAbsent || creditLimitCent != null) {
      map['credit_limit_cent'] = Variable<int>(creditLimitCent);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<String>(archivedAt);
    }
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  LocalLedgerBoundAccountsCompanion toCompanion(bool nullToAbsent) {
    return LocalLedgerBoundAccountsCompanion(
      instanceId: Value(instanceId),
      userId: Value(userId),
      ledgerId: Value(ledgerId),
      accountId: Value(accountId),
      ownerUserId: Value(ownerUserId),
      ownerNickname: Value(ownerNickname),
      boundByUserId: Value(boundByUserId),
      accountGroup: Value(accountGroup),
      subType: Value(subType),
      iconKey: Value(iconKey),
      name: Value(name),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      currentBalanceCent: Value(currentBalanceCent),
      creditLimitCent: creditLimitCent == null && nullToAbsent
          ? const Value.absent()
          : Value(creditLimitCent),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      createdAt: Value(createdAt),
    );
  }

  factory LocalLedgerBoundAccount.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalLedgerBoundAccount(
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      ledgerId: serializer.fromJson<String>(json['ledgerId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      ownerUserId: serializer.fromJson<String>(json['ownerUserId']),
      ownerNickname: serializer.fromJson<String>(json['ownerNickname']),
      boundByUserId: serializer.fromJson<String>(json['boundByUserId']),
      accountGroup: serializer.fromJson<String>(json['accountGroup']),
      subType: serializer.fromJson<String>(json['subType']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      name: serializer.fromJson<String>(json['name']),
      note: serializer.fromJson<String?>(json['note']),
      currentBalanceCent: serializer.fromJson<int>(json['currentBalanceCent']),
      creditLimitCent: serializer.fromJson<int?>(json['creditLimitCent']),
      archivedAt: serializer.fromJson<String?>(json['archivedAt']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'ledgerId': serializer.toJson<String>(ledgerId),
      'accountId': serializer.toJson<String>(accountId),
      'ownerUserId': serializer.toJson<String>(ownerUserId),
      'ownerNickname': serializer.toJson<String>(ownerNickname),
      'boundByUserId': serializer.toJson<String>(boundByUserId),
      'accountGroup': serializer.toJson<String>(accountGroup),
      'subType': serializer.toJson<String>(subType),
      'iconKey': serializer.toJson<String>(iconKey),
      'name': serializer.toJson<String>(name),
      'note': serializer.toJson<String?>(note),
      'currentBalanceCent': serializer.toJson<int>(currentBalanceCent),
      'creditLimitCent': serializer.toJson<int?>(creditLimitCent),
      'archivedAt': serializer.toJson<String?>(archivedAt),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  LocalLedgerBoundAccount copyWith({
    String? instanceId,
    String? userId,
    String? ledgerId,
    String? accountId,
    String? ownerUserId,
    String? ownerNickname,
    String? boundByUserId,
    String? accountGroup,
    String? subType,
    String? iconKey,
    String? name,
    Value<String?> note = const Value.absent(),
    int? currentBalanceCent,
    Value<int?> creditLimitCent = const Value.absent(),
    Value<String?> archivedAt = const Value.absent(),
    String? createdAt,
  }) => LocalLedgerBoundAccount(
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    ledgerId: ledgerId ?? this.ledgerId,
    accountId: accountId ?? this.accountId,
    ownerUserId: ownerUserId ?? this.ownerUserId,
    ownerNickname: ownerNickname ?? this.ownerNickname,
    boundByUserId: boundByUserId ?? this.boundByUserId,
    accountGroup: accountGroup ?? this.accountGroup,
    subType: subType ?? this.subType,
    iconKey: iconKey ?? this.iconKey,
    name: name ?? this.name,
    note: note.present ? note.value : this.note,
    currentBalanceCent: currentBalanceCent ?? this.currentBalanceCent,
    creditLimitCent: creditLimitCent.present
        ? creditLimitCent.value
        : this.creditLimitCent,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    createdAt: createdAt ?? this.createdAt,
  );
  LocalLedgerBoundAccount copyWithCompanion(
    LocalLedgerBoundAccountsCompanion data,
  ) {
    return LocalLedgerBoundAccount(
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      ownerUserId: data.ownerUserId.present
          ? data.ownerUserId.value
          : this.ownerUserId,
      ownerNickname: data.ownerNickname.present
          ? data.ownerNickname.value
          : this.ownerNickname,
      boundByUserId: data.boundByUserId.present
          ? data.boundByUserId.value
          : this.boundByUserId,
      accountGroup: data.accountGroup.present
          ? data.accountGroup.value
          : this.accountGroup,
      subType: data.subType.present ? data.subType.value : this.subType,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      name: data.name.present ? data.name.value : this.name,
      note: data.note.present ? data.note.value : this.note,
      currentBalanceCent: data.currentBalanceCent.present
          ? data.currentBalanceCent.value
          : this.currentBalanceCent,
      creditLimitCent: data.creditLimitCent.present
          ? data.creditLimitCent.value
          : this.creditLimitCent,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalLedgerBoundAccount(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('accountId: $accountId, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('ownerNickname: $ownerNickname, ')
          ..write('boundByUserId: $boundByUserId, ')
          ..write('accountGroup: $accountGroup, ')
          ..write('subType: $subType, ')
          ..write('iconKey: $iconKey, ')
          ..write('name: $name, ')
          ..write('note: $note, ')
          ..write('currentBalanceCent: $currentBalanceCent, ')
          ..write('creditLimitCent: $creditLimitCent, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    instanceId,
    userId,
    ledgerId,
    accountId,
    ownerUserId,
    ownerNickname,
    boundByUserId,
    accountGroup,
    subType,
    iconKey,
    name,
    note,
    currentBalanceCent,
    creditLimitCent,
    archivedAt,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalLedgerBoundAccount &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.ledgerId == this.ledgerId &&
          other.accountId == this.accountId &&
          other.ownerUserId == this.ownerUserId &&
          other.ownerNickname == this.ownerNickname &&
          other.boundByUserId == this.boundByUserId &&
          other.accountGroup == this.accountGroup &&
          other.subType == this.subType &&
          other.iconKey == this.iconKey &&
          other.name == this.name &&
          other.note == this.note &&
          other.currentBalanceCent == this.currentBalanceCent &&
          other.creditLimitCent == this.creditLimitCent &&
          other.archivedAt == this.archivedAt &&
          other.createdAt == this.createdAt);
}

class LocalLedgerBoundAccountsCompanion
    extends UpdateCompanion<LocalLedgerBoundAccount> {
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> ledgerId;
  final Value<String> accountId;
  final Value<String> ownerUserId;
  final Value<String> ownerNickname;
  final Value<String> boundByUserId;
  final Value<String> accountGroup;
  final Value<String> subType;
  final Value<String> iconKey;
  final Value<String> name;
  final Value<String?> note;
  final Value<int> currentBalanceCent;
  final Value<int?> creditLimitCent;
  final Value<String?> archivedAt;
  final Value<String> createdAt;
  final Value<int> rowid;
  const LocalLedgerBoundAccountsCompanion({
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.ownerUserId = const Value.absent(),
    this.ownerNickname = const Value.absent(),
    this.boundByUserId = const Value.absent(),
    this.accountGroup = const Value.absent(),
    this.subType = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.name = const Value.absent(),
    this.note = const Value.absent(),
    this.currentBalanceCent = const Value.absent(),
    this.creditLimitCent = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalLedgerBoundAccountsCompanion.insert({
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String accountId,
    required String ownerUserId,
    required String ownerNickname,
    required String boundByUserId,
    required String accountGroup,
    required String subType,
    required String iconKey,
    required String name,
    this.note = const Value.absent(),
    this.currentBalanceCent = const Value.absent(),
    this.creditLimitCent = const Value.absent(),
    this.archivedAt = const Value.absent(),
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : instanceId = Value(instanceId),
       userId = Value(userId),
       ledgerId = Value(ledgerId),
       accountId = Value(accountId),
       ownerUserId = Value(ownerUserId),
       ownerNickname = Value(ownerNickname),
       boundByUserId = Value(boundByUserId),
       accountGroup = Value(accountGroup),
       subType = Value(subType),
       iconKey = Value(iconKey),
       name = Value(name),
       createdAt = Value(createdAt);
  static Insertable<LocalLedgerBoundAccount> custom({
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? ledgerId,
    Expression<String>? accountId,
    Expression<String>? ownerUserId,
    Expression<String>? ownerNickname,
    Expression<String>? boundByUserId,
    Expression<String>? accountGroup,
    Expression<String>? subType,
    Expression<String>? iconKey,
    Expression<String>? name,
    Expression<String>? note,
    Expression<int>? currentBalanceCent,
    Expression<int>? creditLimitCent,
    Expression<String>? archivedAt,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (accountId != null) 'account_id': accountId,
      if (ownerUserId != null) 'owner_user_id': ownerUserId,
      if (ownerNickname != null) 'owner_nickname': ownerNickname,
      if (boundByUserId != null) 'bound_by_user_id': boundByUserId,
      if (accountGroup != null) 'account_group': accountGroup,
      if (subType != null) 'sub_type': subType,
      if (iconKey != null) 'icon_key': iconKey,
      if (name != null) 'name': name,
      if (note != null) 'note': note,
      if (currentBalanceCent != null)
        'current_balance_cent': currentBalanceCent,
      if (creditLimitCent != null) 'credit_limit_cent': creditLimitCent,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalLedgerBoundAccountsCompanion copyWith({
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? ledgerId,
    Value<String>? accountId,
    Value<String>? ownerUserId,
    Value<String>? ownerNickname,
    Value<String>? boundByUserId,
    Value<String>? accountGroup,
    Value<String>? subType,
    Value<String>? iconKey,
    Value<String>? name,
    Value<String?>? note,
    Value<int>? currentBalanceCent,
    Value<int?>? creditLimitCent,
    Value<String?>? archivedAt,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return LocalLedgerBoundAccountsCompanion(
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      ledgerId: ledgerId ?? this.ledgerId,
      accountId: accountId ?? this.accountId,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      ownerNickname: ownerNickname ?? this.ownerNickname,
      boundByUserId: boundByUserId ?? this.boundByUserId,
      accountGroup: accountGroup ?? this.accountGroup,
      subType: subType ?? this.subType,
      iconKey: iconKey ?? this.iconKey,
      name: name ?? this.name,
      note: note ?? this.note,
      currentBalanceCent: currentBalanceCent ?? this.currentBalanceCent,
      creditLimitCent: creditLimitCent ?? this.creditLimitCent,
      archivedAt: archivedAt ?? this.archivedAt,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (ownerUserId.present) {
      map['owner_user_id'] = Variable<String>(ownerUserId.value);
    }
    if (ownerNickname.present) {
      map['owner_nickname'] = Variable<String>(ownerNickname.value);
    }
    if (boundByUserId.present) {
      map['bound_by_user_id'] = Variable<String>(boundByUserId.value);
    }
    if (accountGroup.present) {
      map['account_group'] = Variable<String>(accountGroup.value);
    }
    if (subType.present) {
      map['sub_type'] = Variable<String>(subType.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (currentBalanceCent.present) {
      map['current_balance_cent'] = Variable<int>(currentBalanceCent.value);
    }
    if (creditLimitCent.present) {
      map['credit_limit_cent'] = Variable<int>(creditLimitCent.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<String>(archivedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalLedgerBoundAccountsCompanion(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('accountId: $accountId, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('ownerNickname: $ownerNickname, ')
          ..write('boundByUserId: $boundByUserId, ')
          ..write('accountGroup: $accountGroup, ')
          ..write('subType: $subType, ')
          ..write('iconKey: $iconKey, ')
          ..write('name: $name, ')
          ..write('note: $note, ')
          ..write('currentBalanceCent: $currentBalanceCent, ')
          ..write('creditLimitCent: $creditLimitCent, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalCategoriesTable extends LocalCategories
    with TableInfo<$LocalCategoriesTable, LocalCategory> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalCategoriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _kindMeta = const VerificationMeta('kind');
  @override
  late final GeneratedColumn<String> kind = GeneratedColumn<String>(
    'kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _parentIdMeta = const VerificationMeta(
    'parentId',
  );
  @override
  late final GeneratedColumn<String> parentId = GeneratedColumn<String>(
    'parent_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortMeta = const VerificationMeta('sort');
  @override
  late final GeneratedColumn<int> sort = GeneratedColumn<int>(
    'sort',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<String> archivedAt = GeneratedColumn<String>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    ledgerId,
    kind,
    parentId,
    name,
    icon,
    sort,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_categories';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalCategory> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    } else if (isInserting) {
      context.missing(_ledgerIdMeta);
    }
    if (data.containsKey('kind')) {
      context.handle(
        _kindMeta,
        kind.isAcceptableOrUnknown(data['kind']!, _kindMeta),
      );
    } else if (isInserting) {
      context.missing(_kindMeta);
    }
    if (data.containsKey('parent_id')) {
      context.handle(
        _parentIdMeta,
        parentId.isAcceptableOrUnknown(data['parent_id']!, _parentIdMeta),
      );
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    } else if (isInserting) {
      context.missing(_iconMeta);
    }
    if (data.containsKey('sort')) {
      context.handle(
        _sortMeta,
        sort.isAcceptableOrUnknown(data['sort']!, _sortMeta),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    } else if (isInserting) {
      context.missing(_lastSeqMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalCategory map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalCategory(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      )!,
      kind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}kind'],
      )!,
      parentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_id'],
      ),
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      )!,
      sort: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort'],
      )!,
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}archived_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
    );
  }

  @override
  $LocalCategoriesTable createAlias(String alias) {
    return $LocalCategoriesTable(attachedDatabase, alias);
  }
}

class LocalCategory extends DataClass implements Insertable<LocalCategory> {
  final String id;
  final String instanceId;
  final String userId;
  final String ledgerId;
  final String kind;
  final String? parentId;
  final String name;
  final String icon;
  final int sort;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;
  const LocalCategory({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.ledgerId,
    required this.kind,
    this.parentId,
    required this.name,
    required this.icon,
    required this.sort,
    this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lastSeq,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['ledger_id'] = Variable<String>(ledgerId);
    map['kind'] = Variable<String>(kind);
    if (!nullToAbsent || parentId != null) {
      map['parent_id'] = Variable<String>(parentId);
    }
    map['name'] = Variable<String>(name);
    map['icon'] = Variable<String>(icon);
    map['sort'] = Variable<int>(sort);
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<String>(archivedAt);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['last_seq'] = Variable<String>(lastSeq);
    return map;
  }

  LocalCategoriesCompanion toCompanion(bool nullToAbsent) {
    return LocalCategoriesCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      ledgerId: Value(ledgerId),
      kind: Value(kind),
      parentId: parentId == null && nullToAbsent
          ? const Value.absent()
          : Value(parentId),
      name: Value(name),
      icon: Value(icon),
      sort: Value(sort),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lastSeq: Value(lastSeq),
    );
  }

  factory LocalCategory.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalCategory(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      ledgerId: serializer.fromJson<String>(json['ledgerId']),
      kind: serializer.fromJson<String>(json['kind']),
      parentId: serializer.fromJson<String?>(json['parentId']),
      name: serializer.fromJson<String>(json['name']),
      icon: serializer.fromJson<String>(json['icon']),
      sort: serializer.fromJson<int>(json['sort']),
      archivedAt: serializer.fromJson<String?>(json['archivedAt']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'ledgerId': serializer.toJson<String>(ledgerId),
      'kind': serializer.toJson<String>(kind),
      'parentId': serializer.toJson<String?>(parentId),
      'name': serializer.toJson<String>(name),
      'icon': serializer.toJson<String>(icon),
      'sort': serializer.toJson<int>(sort),
      'archivedAt': serializer.toJson<String?>(archivedAt),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'lastSeq': serializer.toJson<String>(lastSeq),
    };
  }

  LocalCategory copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? ledgerId,
    String? kind,
    Value<String?> parentId = const Value.absent(),
    String? name,
    String? icon,
    int? sort,
    Value<String?> archivedAt = const Value.absent(),
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? lastSeq,
  }) => LocalCategory(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    ledgerId: ledgerId ?? this.ledgerId,
    kind: kind ?? this.kind,
    parentId: parentId.present ? parentId.value : this.parentId,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    sort: sort ?? this.sort,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lastSeq: lastSeq ?? this.lastSeq,
  );
  LocalCategory copyWithCompanion(LocalCategoriesCompanion data) {
    return LocalCategory(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      kind: data.kind.present ? data.kind.value : this.kind,
      parentId: data.parentId.present ? data.parentId.value : this.parentId,
      name: data.name.present ? data.name.value : this.name,
      icon: data.icon.present ? data.icon.value : this.icon,
      sort: data.sort.present ? data.sort.value : this.sort,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalCategory(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('kind: $kind, ')
          ..write('parentId: $parentId, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('sort: $sort, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    instanceId,
    userId,
    ledgerId,
    kind,
    parentId,
    name,
    icon,
    sort,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalCategory &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.ledgerId == this.ledgerId &&
          other.kind == this.kind &&
          other.parentId == this.parentId &&
          other.name == this.name &&
          other.icon == this.icon &&
          other.sort == this.sort &&
          other.archivedAt == this.archivedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lastSeq == this.lastSeq);
}

class LocalCategoriesCompanion extends UpdateCompanion<LocalCategory> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> ledgerId;
  final Value<String> kind;
  final Value<String?> parentId;
  final Value<String> name;
  final Value<String> icon;
  final Value<int> sort;
  final Value<String?> archivedAt;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> lastSeq;
  final Value<int> rowid;
  const LocalCategoriesCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.kind = const Value.absent(),
    this.parentId = const Value.absent(),
    this.name = const Value.absent(),
    this.icon = const Value.absent(),
    this.sort = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalCategoriesCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String ledgerId,
    required String kind,
    this.parentId = const Value.absent(),
    required String name,
    required String icon,
    this.sort = const Value.absent(),
    this.archivedAt = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    required String lastSeq,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       ledgerId = Value(ledgerId),
       kind = Value(kind),
       name = Value(name),
       icon = Value(icon),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       lastSeq = Value(lastSeq);
  static Insertable<LocalCategory> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? ledgerId,
    Expression<String>? kind,
    Expression<String>? parentId,
    Expression<String>? name,
    Expression<String>? icon,
    Expression<int>? sort,
    Expression<String>? archivedAt,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? lastSeq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (kind != null) 'kind': kind,
      if (parentId != null) 'parent_id': parentId,
      if (name != null) 'name': name,
      if (icon != null) 'icon': icon,
      if (sort != null) 'sort': sort,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalCategoriesCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? ledgerId,
    Value<String>? kind,
    Value<String?>? parentId,
    Value<String>? name,
    Value<String>? icon,
    Value<int>? sort,
    Value<String?>? archivedAt,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? lastSeq,
    Value<int>? rowid,
  }) {
    return LocalCategoriesCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      ledgerId: ledgerId ?? this.ledgerId,
      kind: kind ?? this.kind,
      parentId: parentId ?? this.parentId,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      sort: sort ?? this.sort,
      archivedAt: archivedAt ?? this.archivedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lastSeq: lastSeq ?? this.lastSeq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(kind.value);
    }
    if (parentId.present) {
      map['parent_id'] = Variable<String>(parentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (sort.present) {
      map['sort'] = Variable<int>(sort.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<String>(archivedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalCategoriesCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('kind: $kind, ')
          ..write('parentId: $parentId, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('sort: $sort, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalAccountsTable extends LocalAccounts
    with TableInfo<$LocalAccountsTable, LocalAccount> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalAccountsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountGroupMeta = const VerificationMeta(
    'accountGroup',
  );
  @override
  late final GeneratedColumn<String> accountGroup = GeneratedColumn<String>(
    'account_group',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _subTypeMeta = const VerificationMeta(
    'subType',
  );
  @override
  late final GeneratedColumn<String> subType = GeneratedColumn<String>(
    'sub_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconKeyMeta = const VerificationMeta(
    'iconKey',
  );
  @override
  late final GeneratedColumn<String> iconKey = GeneratedColumn<String>(
    'icon_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _includeInNetWorthMeta = const VerificationMeta(
    'includeInNetWorth',
  );
  @override
  late final GeneratedColumn<bool> includeInNetWorth = GeneratedColumn<bool>(
    'include_in_net_worth',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("include_in_net_worth" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _openingBalanceCentMeta =
      const VerificationMeta('openingBalanceCent');
  @override
  late final GeneratedColumn<int> openingBalanceCent = GeneratedColumn<int>(
    'opening_balance_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _openingEffectiveDateMeta =
      const VerificationMeta('openingEffectiveDate');
  @override
  late final GeneratedColumn<String> openingEffectiveDate =
      GeneratedColumn<String>(
        'opening_effective_date',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _accountBalanceVersionMeta =
      const VerificationMeta('accountBalanceVersion');
  @override
  late final GeneratedColumn<String> accountBalanceVersion =
      GeneratedColumn<String>(
        'account_balance_version',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('1'),
      );
  static const VerificationMeta _sortMeta = const VerificationMeta('sort');
  @override
  late final GeneratedColumn<int> sort = GeneratedColumn<int>(
    'sort',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _creditLimitCentMeta = const VerificationMeta(
    'creditLimitCent',
  );
  @override
  late final GeneratedColumn<int> creditLimitCent = GeneratedColumn<int>(
    'credit_limit_cent',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statementDayMeta = const VerificationMeta(
    'statementDay',
  );
  @override
  late final GeneratedColumn<int> statementDay = GeneratedColumn<int>(
    'statement_day',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDayRuleTypeMeta = const VerificationMeta(
    'dueDayRuleType',
  );
  @override
  late final GeneratedColumn<String> dueDayRuleType = GeneratedColumn<String>(
    'due_day_rule_type',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueDayRuleValueMeta = const VerificationMeta(
    'dueDayRuleValue',
  );
  @override
  late final GeneratedColumn<int> dueDayRuleValue = GeneratedColumn<int>(
    'due_day_rule_value',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statementDayInclusionMeta =
      const VerificationMeta('statementDayInclusion');
  @override
  late final GeneratedColumn<String> statementDayInclusion =
      GeneratedColumn<String>(
        'statement_day_inclusion',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _debtBaselineStateMeta = const VerificationMeta(
    'debtBaselineState',
  );
  @override
  late final GeneratedColumn<String> debtBaselineState =
      GeneratedColumn<String>(
        'debt_baseline_state',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _baselineStatementDateMeta =
      const VerificationMeta('baselineStatementDate');
  @override
  late final GeneratedColumn<String> baselineStatementDate =
      GeneratedColumn<String>(
        'baseline_statement_date',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _openingBilledDebtCentMeta =
      const VerificationMeta('openingBilledDebtCent');
  @override
  late final GeneratedColumn<int> openingBilledDebtCent = GeneratedColumn<int>(
    'opening_billed_debt_cent',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _archivedAtMeta = const VerificationMeta(
    'archivedAt',
  );
  @override
  late final GeneratedColumn<String> archivedAt = GeneratedColumn<String>(
    'archived_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    accountGroup,
    subType,
    iconKey,
    name,
    note,
    includeInNetWorth,
    openingBalanceCent,
    openingEffectiveDate,
    accountBalanceVersion,
    sort,
    creditLimitCent,
    statementDay,
    dueDayRuleType,
    dueDayRuleValue,
    statementDayInclusion,
    debtBaselineState,
    baselineStatementDate,
    openingBilledDebtCent,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_accounts';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalAccount> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('account_group')) {
      context.handle(
        _accountGroupMeta,
        accountGroup.isAcceptableOrUnknown(
          data['account_group']!,
          _accountGroupMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_accountGroupMeta);
    }
    if (data.containsKey('sub_type')) {
      context.handle(
        _subTypeMeta,
        subType.isAcceptableOrUnknown(data['sub_type']!, _subTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_subTypeMeta);
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_iconKeyMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('include_in_net_worth')) {
      context.handle(
        _includeInNetWorthMeta,
        includeInNetWorth.isAcceptableOrUnknown(
          data['include_in_net_worth']!,
          _includeInNetWorthMeta,
        ),
      );
    }
    if (data.containsKey('opening_balance_cent')) {
      context.handle(
        _openingBalanceCentMeta,
        openingBalanceCent.isAcceptableOrUnknown(
          data['opening_balance_cent']!,
          _openingBalanceCentMeta,
        ),
      );
    }
    if (data.containsKey('opening_effective_date')) {
      context.handle(
        _openingEffectiveDateMeta,
        openingEffectiveDate.isAcceptableOrUnknown(
          data['opening_effective_date']!,
          _openingEffectiveDateMeta,
        ),
      );
    }
    if (data.containsKey('account_balance_version')) {
      context.handle(
        _accountBalanceVersionMeta,
        accountBalanceVersion.isAcceptableOrUnknown(
          data['account_balance_version']!,
          _accountBalanceVersionMeta,
        ),
      );
    }
    if (data.containsKey('sort')) {
      context.handle(
        _sortMeta,
        sort.isAcceptableOrUnknown(data['sort']!, _sortMeta),
      );
    }
    if (data.containsKey('credit_limit_cent')) {
      context.handle(
        _creditLimitCentMeta,
        creditLimitCent.isAcceptableOrUnknown(
          data['credit_limit_cent']!,
          _creditLimitCentMeta,
        ),
      );
    }
    if (data.containsKey('statement_day')) {
      context.handle(
        _statementDayMeta,
        statementDay.isAcceptableOrUnknown(
          data['statement_day']!,
          _statementDayMeta,
        ),
      );
    }
    if (data.containsKey('due_day_rule_type')) {
      context.handle(
        _dueDayRuleTypeMeta,
        dueDayRuleType.isAcceptableOrUnknown(
          data['due_day_rule_type']!,
          _dueDayRuleTypeMeta,
        ),
      );
    }
    if (data.containsKey('due_day_rule_value')) {
      context.handle(
        _dueDayRuleValueMeta,
        dueDayRuleValue.isAcceptableOrUnknown(
          data['due_day_rule_value']!,
          _dueDayRuleValueMeta,
        ),
      );
    }
    if (data.containsKey('statement_day_inclusion')) {
      context.handle(
        _statementDayInclusionMeta,
        statementDayInclusion.isAcceptableOrUnknown(
          data['statement_day_inclusion']!,
          _statementDayInclusionMeta,
        ),
      );
    }
    if (data.containsKey('debt_baseline_state')) {
      context.handle(
        _debtBaselineStateMeta,
        debtBaselineState.isAcceptableOrUnknown(
          data['debt_baseline_state']!,
          _debtBaselineStateMeta,
        ),
      );
    }
    if (data.containsKey('baseline_statement_date')) {
      context.handle(
        _baselineStatementDateMeta,
        baselineStatementDate.isAcceptableOrUnknown(
          data['baseline_statement_date']!,
          _baselineStatementDateMeta,
        ),
      );
    }
    if (data.containsKey('opening_billed_debt_cent')) {
      context.handle(
        _openingBilledDebtCentMeta,
        openingBilledDebtCent.isAcceptableOrUnknown(
          data['opening_billed_debt_cent']!,
          _openingBilledDebtCentMeta,
        ),
      );
    }
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalAccount map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalAccount(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      accountGroup: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_group'],
      )!,
      subType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sub_type'],
      )!,
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      includeInNetWorth: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}include_in_net_worth'],
      )!,
      openingBalanceCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}opening_balance_cent'],
      )!,
      openingEffectiveDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}opening_effective_date'],
      ),
      accountBalanceVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_balance_version'],
      )!,
      sort: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort'],
      )!,
      creditLimitCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}credit_limit_cent'],
      ),
      statementDay: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}statement_day'],
      ),
      dueDayRuleType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}due_day_rule_type'],
      ),
      dueDayRuleValue: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_day_rule_value'],
      ),
      statementDayInclusion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}statement_day_inclusion'],
      ),
      debtBaselineState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}debt_baseline_state'],
      ),
      baselineStatementDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}baseline_statement_date'],
      ),
      openingBilledDebtCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}opening_billed_debt_cent'],
      ),
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}archived_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
    );
  }

  @override
  $LocalAccountsTable createAlias(String alias) {
    return $LocalAccountsTable(attachedDatabase, alias);
  }
}

class LocalAccount extends DataClass implements Insertable<LocalAccount> {
  final String id;
  final String instanceId;
  final String userId;
  final String accountGroup;
  final String subType;
  final String iconKey;
  final String name;
  final String? note;
  final bool includeInNetWorth;
  final int openingBalanceCent;
  final String? openingEffectiveDate;
  final String accountBalanceVersion;
  final int sort;
  final int? creditLimitCent;
  final int? statementDay;
  final String? dueDayRuleType;
  final int? dueDayRuleValue;
  final String? statementDayInclusion;
  final String? debtBaselineState;
  final String? baselineStatementDate;
  final int? openingBilledDebtCent;
  final String? archivedAt;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;
  const LocalAccount({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.accountGroup,
    required this.subType,
    required this.iconKey,
    required this.name,
    this.note,
    required this.includeInNetWorth,
    required this.openingBalanceCent,
    this.openingEffectiveDate,
    required this.accountBalanceVersion,
    required this.sort,
    this.creditLimitCent,
    this.statementDay,
    this.dueDayRuleType,
    this.dueDayRuleValue,
    this.statementDayInclusion,
    this.debtBaselineState,
    this.baselineStatementDate,
    this.openingBilledDebtCent,
    this.archivedAt,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lastSeq,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['account_group'] = Variable<String>(accountGroup);
    map['sub_type'] = Variable<String>(subType);
    map['icon_key'] = Variable<String>(iconKey);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['include_in_net_worth'] = Variable<bool>(includeInNetWorth);
    map['opening_balance_cent'] = Variable<int>(openingBalanceCent);
    if (!nullToAbsent || openingEffectiveDate != null) {
      map['opening_effective_date'] = Variable<String>(openingEffectiveDate);
    }
    map['account_balance_version'] = Variable<String>(accountBalanceVersion);
    map['sort'] = Variable<int>(sort);
    if (!nullToAbsent || creditLimitCent != null) {
      map['credit_limit_cent'] = Variable<int>(creditLimitCent);
    }
    if (!nullToAbsent || statementDay != null) {
      map['statement_day'] = Variable<int>(statementDay);
    }
    if (!nullToAbsent || dueDayRuleType != null) {
      map['due_day_rule_type'] = Variable<String>(dueDayRuleType);
    }
    if (!nullToAbsent || dueDayRuleValue != null) {
      map['due_day_rule_value'] = Variable<int>(dueDayRuleValue);
    }
    if (!nullToAbsent || statementDayInclusion != null) {
      map['statement_day_inclusion'] = Variable<String>(statementDayInclusion);
    }
    if (!nullToAbsent || debtBaselineState != null) {
      map['debt_baseline_state'] = Variable<String>(debtBaselineState);
    }
    if (!nullToAbsent || baselineStatementDate != null) {
      map['baseline_statement_date'] = Variable<String>(baselineStatementDate);
    }
    if (!nullToAbsent || openingBilledDebtCent != null) {
      map['opening_billed_debt_cent'] = Variable<int>(openingBilledDebtCent);
    }
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<String>(archivedAt);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['last_seq'] = Variable<String>(lastSeq);
    return map;
  }

  LocalAccountsCompanion toCompanion(bool nullToAbsent) {
    return LocalAccountsCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      accountGroup: Value(accountGroup),
      subType: Value(subType),
      iconKey: Value(iconKey),
      name: Value(name),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      includeInNetWorth: Value(includeInNetWorth),
      openingBalanceCent: Value(openingBalanceCent),
      openingEffectiveDate: openingEffectiveDate == null && nullToAbsent
          ? const Value.absent()
          : Value(openingEffectiveDate),
      accountBalanceVersion: Value(accountBalanceVersion),
      sort: Value(sort),
      creditLimitCent: creditLimitCent == null && nullToAbsent
          ? const Value.absent()
          : Value(creditLimitCent),
      statementDay: statementDay == null && nullToAbsent
          ? const Value.absent()
          : Value(statementDay),
      dueDayRuleType: dueDayRuleType == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDayRuleType),
      dueDayRuleValue: dueDayRuleValue == null && nullToAbsent
          ? const Value.absent()
          : Value(dueDayRuleValue),
      statementDayInclusion: statementDayInclusion == null && nullToAbsent
          ? const Value.absent()
          : Value(statementDayInclusion),
      debtBaselineState: debtBaselineState == null && nullToAbsent
          ? const Value.absent()
          : Value(debtBaselineState),
      baselineStatementDate: baselineStatementDate == null && nullToAbsent
          ? const Value.absent()
          : Value(baselineStatementDate),
      openingBilledDebtCent: openingBilledDebtCent == null && nullToAbsent
          ? const Value.absent()
          : Value(openingBilledDebtCent),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lastSeq: Value(lastSeq),
    );
  }

  factory LocalAccount.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalAccount(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      accountGroup: serializer.fromJson<String>(json['accountGroup']),
      subType: serializer.fromJson<String>(json['subType']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      name: serializer.fromJson<String>(json['name']),
      note: serializer.fromJson<String?>(json['note']),
      includeInNetWorth: serializer.fromJson<bool>(json['includeInNetWorth']),
      openingBalanceCent: serializer.fromJson<int>(json['openingBalanceCent']),
      openingEffectiveDate: serializer.fromJson<String?>(
        json['openingEffectiveDate'],
      ),
      accountBalanceVersion: serializer.fromJson<String>(
        json['accountBalanceVersion'],
      ),
      sort: serializer.fromJson<int>(json['sort']),
      creditLimitCent: serializer.fromJson<int?>(json['creditLimitCent']),
      statementDay: serializer.fromJson<int?>(json['statementDay']),
      dueDayRuleType: serializer.fromJson<String?>(json['dueDayRuleType']),
      dueDayRuleValue: serializer.fromJson<int?>(json['dueDayRuleValue']),
      statementDayInclusion: serializer.fromJson<String?>(
        json['statementDayInclusion'],
      ),
      debtBaselineState: serializer.fromJson<String?>(
        json['debtBaselineState'],
      ),
      baselineStatementDate: serializer.fromJson<String?>(
        json['baselineStatementDate'],
      ),
      openingBilledDebtCent: serializer.fromJson<int?>(
        json['openingBilledDebtCent'],
      ),
      archivedAt: serializer.fromJson<String?>(json['archivedAt']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'accountGroup': serializer.toJson<String>(accountGroup),
      'subType': serializer.toJson<String>(subType),
      'iconKey': serializer.toJson<String>(iconKey),
      'name': serializer.toJson<String>(name),
      'note': serializer.toJson<String?>(note),
      'includeInNetWorth': serializer.toJson<bool>(includeInNetWorth),
      'openingBalanceCent': serializer.toJson<int>(openingBalanceCent),
      'openingEffectiveDate': serializer.toJson<String?>(openingEffectiveDate),
      'accountBalanceVersion': serializer.toJson<String>(accountBalanceVersion),
      'sort': serializer.toJson<int>(sort),
      'creditLimitCent': serializer.toJson<int?>(creditLimitCent),
      'statementDay': serializer.toJson<int?>(statementDay),
      'dueDayRuleType': serializer.toJson<String?>(dueDayRuleType),
      'dueDayRuleValue': serializer.toJson<int?>(dueDayRuleValue),
      'statementDayInclusion': serializer.toJson<String?>(
        statementDayInclusion,
      ),
      'debtBaselineState': serializer.toJson<String?>(debtBaselineState),
      'baselineStatementDate': serializer.toJson<String?>(
        baselineStatementDate,
      ),
      'openingBilledDebtCent': serializer.toJson<int?>(openingBilledDebtCent),
      'archivedAt': serializer.toJson<String?>(archivedAt),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'lastSeq': serializer.toJson<String>(lastSeq),
    };
  }

  LocalAccount copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? accountGroup,
    String? subType,
    String? iconKey,
    String? name,
    Value<String?> note = const Value.absent(),
    bool? includeInNetWorth,
    int? openingBalanceCent,
    Value<String?> openingEffectiveDate = const Value.absent(),
    String? accountBalanceVersion,
    int? sort,
    Value<int?> creditLimitCent = const Value.absent(),
    Value<int?> statementDay = const Value.absent(),
    Value<String?> dueDayRuleType = const Value.absent(),
    Value<int?> dueDayRuleValue = const Value.absent(),
    Value<String?> statementDayInclusion = const Value.absent(),
    Value<String?> debtBaselineState = const Value.absent(),
    Value<String?> baselineStatementDate = const Value.absent(),
    Value<int?> openingBilledDebtCent = const Value.absent(),
    Value<String?> archivedAt = const Value.absent(),
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? lastSeq,
  }) => LocalAccount(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    accountGroup: accountGroup ?? this.accountGroup,
    subType: subType ?? this.subType,
    iconKey: iconKey ?? this.iconKey,
    name: name ?? this.name,
    note: note.present ? note.value : this.note,
    includeInNetWorth: includeInNetWorth ?? this.includeInNetWorth,
    openingBalanceCent: openingBalanceCent ?? this.openingBalanceCent,
    openingEffectiveDate: openingEffectiveDate.present
        ? openingEffectiveDate.value
        : this.openingEffectiveDate,
    accountBalanceVersion: accountBalanceVersion ?? this.accountBalanceVersion,
    sort: sort ?? this.sort,
    creditLimitCent: creditLimitCent.present
        ? creditLimitCent.value
        : this.creditLimitCent,
    statementDay: statementDay.present ? statementDay.value : this.statementDay,
    dueDayRuleType: dueDayRuleType.present
        ? dueDayRuleType.value
        : this.dueDayRuleType,
    dueDayRuleValue: dueDayRuleValue.present
        ? dueDayRuleValue.value
        : this.dueDayRuleValue,
    statementDayInclusion: statementDayInclusion.present
        ? statementDayInclusion.value
        : this.statementDayInclusion,
    debtBaselineState: debtBaselineState.present
        ? debtBaselineState.value
        : this.debtBaselineState,
    baselineStatementDate: baselineStatementDate.present
        ? baselineStatementDate.value
        : this.baselineStatementDate,
    openingBilledDebtCent: openingBilledDebtCent.present
        ? openingBilledDebtCent.value
        : this.openingBilledDebtCent,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lastSeq: lastSeq ?? this.lastSeq,
  );
  LocalAccount copyWithCompanion(LocalAccountsCompanion data) {
    return LocalAccount(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      accountGroup: data.accountGroup.present
          ? data.accountGroup.value
          : this.accountGroup,
      subType: data.subType.present ? data.subType.value : this.subType,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      name: data.name.present ? data.name.value : this.name,
      note: data.note.present ? data.note.value : this.note,
      includeInNetWorth: data.includeInNetWorth.present
          ? data.includeInNetWorth.value
          : this.includeInNetWorth,
      openingBalanceCent: data.openingBalanceCent.present
          ? data.openingBalanceCent.value
          : this.openingBalanceCent,
      openingEffectiveDate: data.openingEffectiveDate.present
          ? data.openingEffectiveDate.value
          : this.openingEffectiveDate,
      accountBalanceVersion: data.accountBalanceVersion.present
          ? data.accountBalanceVersion.value
          : this.accountBalanceVersion,
      sort: data.sort.present ? data.sort.value : this.sort,
      creditLimitCent: data.creditLimitCent.present
          ? data.creditLimitCent.value
          : this.creditLimitCent,
      statementDay: data.statementDay.present
          ? data.statementDay.value
          : this.statementDay,
      dueDayRuleType: data.dueDayRuleType.present
          ? data.dueDayRuleType.value
          : this.dueDayRuleType,
      dueDayRuleValue: data.dueDayRuleValue.present
          ? data.dueDayRuleValue.value
          : this.dueDayRuleValue,
      statementDayInclusion: data.statementDayInclusion.present
          ? data.statementDayInclusion.value
          : this.statementDayInclusion,
      debtBaselineState: data.debtBaselineState.present
          ? data.debtBaselineState.value
          : this.debtBaselineState,
      baselineStatementDate: data.baselineStatementDate.present
          ? data.baselineStatementDate.value
          : this.baselineStatementDate,
      openingBilledDebtCent: data.openingBilledDebtCent.present
          ? data.openingBilledDebtCent.value
          : this.openingBilledDebtCent,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccount(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('accountGroup: $accountGroup, ')
          ..write('subType: $subType, ')
          ..write('iconKey: $iconKey, ')
          ..write('name: $name, ')
          ..write('note: $note, ')
          ..write('includeInNetWorth: $includeInNetWorth, ')
          ..write('openingBalanceCent: $openingBalanceCent, ')
          ..write('openingEffectiveDate: $openingEffectiveDate, ')
          ..write('accountBalanceVersion: $accountBalanceVersion, ')
          ..write('sort: $sort, ')
          ..write('creditLimitCent: $creditLimitCent, ')
          ..write('statementDay: $statementDay, ')
          ..write('dueDayRuleType: $dueDayRuleType, ')
          ..write('dueDayRuleValue: $dueDayRuleValue, ')
          ..write('statementDayInclusion: $statementDayInclusion, ')
          ..write('debtBaselineState: $debtBaselineState, ')
          ..write('baselineStatementDate: $baselineStatementDate, ')
          ..write('openingBilledDebtCent: $openingBilledDebtCent, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    instanceId,
    userId,
    accountGroup,
    subType,
    iconKey,
    name,
    note,
    includeInNetWorth,
    openingBalanceCent,
    openingEffectiveDate,
    accountBalanceVersion,
    sort,
    creditLimitCent,
    statementDay,
    dueDayRuleType,
    dueDayRuleValue,
    statementDayInclusion,
    debtBaselineState,
    baselineStatementDate,
    openingBilledDebtCent,
    archivedAt,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalAccount &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.accountGroup == this.accountGroup &&
          other.subType == this.subType &&
          other.iconKey == this.iconKey &&
          other.name == this.name &&
          other.note == this.note &&
          other.includeInNetWorth == this.includeInNetWorth &&
          other.openingBalanceCent == this.openingBalanceCent &&
          other.openingEffectiveDate == this.openingEffectiveDate &&
          other.accountBalanceVersion == this.accountBalanceVersion &&
          other.sort == this.sort &&
          other.creditLimitCent == this.creditLimitCent &&
          other.statementDay == this.statementDay &&
          other.dueDayRuleType == this.dueDayRuleType &&
          other.dueDayRuleValue == this.dueDayRuleValue &&
          other.statementDayInclusion == this.statementDayInclusion &&
          other.debtBaselineState == this.debtBaselineState &&
          other.baselineStatementDate == this.baselineStatementDate &&
          other.openingBilledDebtCent == this.openingBilledDebtCent &&
          other.archivedAt == this.archivedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lastSeq == this.lastSeq);
}

class LocalAccountsCompanion extends UpdateCompanion<LocalAccount> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> accountGroup;
  final Value<String> subType;
  final Value<String> iconKey;
  final Value<String> name;
  final Value<String?> note;
  final Value<bool> includeInNetWorth;
  final Value<int> openingBalanceCent;
  final Value<String?> openingEffectiveDate;
  final Value<String> accountBalanceVersion;
  final Value<int> sort;
  final Value<int?> creditLimitCent;
  final Value<int?> statementDay;
  final Value<String?> dueDayRuleType;
  final Value<int?> dueDayRuleValue;
  final Value<String?> statementDayInclusion;
  final Value<String?> debtBaselineState;
  final Value<String?> baselineStatementDate;
  final Value<int?> openingBilledDebtCent;
  final Value<String?> archivedAt;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> lastSeq;
  final Value<int> rowid;
  const LocalAccountsCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.accountGroup = const Value.absent(),
    this.subType = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.name = const Value.absent(),
    this.note = const Value.absent(),
    this.includeInNetWorth = const Value.absent(),
    this.openingBalanceCent = const Value.absent(),
    this.openingEffectiveDate = const Value.absent(),
    this.accountBalanceVersion = const Value.absent(),
    this.sort = const Value.absent(),
    this.creditLimitCent = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.dueDayRuleType = const Value.absent(),
    this.dueDayRuleValue = const Value.absent(),
    this.statementDayInclusion = const Value.absent(),
    this.debtBaselineState = const Value.absent(),
    this.baselineStatementDate = const Value.absent(),
    this.openingBilledDebtCent = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalAccountsCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String accountGroup,
    required String subType,
    required String iconKey,
    required String name,
    this.note = const Value.absent(),
    this.includeInNetWorth = const Value.absent(),
    this.openingBalanceCent = const Value.absent(),
    this.openingEffectiveDate = const Value.absent(),
    this.accountBalanceVersion = const Value.absent(),
    this.sort = const Value.absent(),
    this.creditLimitCent = const Value.absent(),
    this.statementDay = const Value.absent(),
    this.dueDayRuleType = const Value.absent(),
    this.dueDayRuleValue = const Value.absent(),
    this.statementDayInclusion = const Value.absent(),
    this.debtBaselineState = const Value.absent(),
    this.baselineStatementDate = const Value.absent(),
    this.openingBilledDebtCent = const Value.absent(),
    this.archivedAt = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       accountGroup = Value(accountGroup),
       subType = Value(subType),
       iconKey = Value(iconKey),
       name = Value(name),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalAccount> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? accountGroup,
    Expression<String>? subType,
    Expression<String>? iconKey,
    Expression<String>? name,
    Expression<String>? note,
    Expression<bool>? includeInNetWorth,
    Expression<int>? openingBalanceCent,
    Expression<String>? openingEffectiveDate,
    Expression<String>? accountBalanceVersion,
    Expression<int>? sort,
    Expression<int>? creditLimitCent,
    Expression<int>? statementDay,
    Expression<String>? dueDayRuleType,
    Expression<int>? dueDayRuleValue,
    Expression<String>? statementDayInclusion,
    Expression<String>? debtBaselineState,
    Expression<String>? baselineStatementDate,
    Expression<int>? openingBilledDebtCent,
    Expression<String>? archivedAt,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? lastSeq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (accountGroup != null) 'account_group': accountGroup,
      if (subType != null) 'sub_type': subType,
      if (iconKey != null) 'icon_key': iconKey,
      if (name != null) 'name': name,
      if (note != null) 'note': note,
      if (includeInNetWorth != null) 'include_in_net_worth': includeInNetWorth,
      if (openingBalanceCent != null)
        'opening_balance_cent': openingBalanceCent,
      if (openingEffectiveDate != null)
        'opening_effective_date': openingEffectiveDate,
      if (accountBalanceVersion != null)
        'account_balance_version': accountBalanceVersion,
      if (sort != null) 'sort': sort,
      if (creditLimitCent != null) 'credit_limit_cent': creditLimitCent,
      if (statementDay != null) 'statement_day': statementDay,
      if (dueDayRuleType != null) 'due_day_rule_type': dueDayRuleType,
      if (dueDayRuleValue != null) 'due_day_rule_value': dueDayRuleValue,
      if (statementDayInclusion != null)
        'statement_day_inclusion': statementDayInclusion,
      if (debtBaselineState != null) 'debt_baseline_state': debtBaselineState,
      if (baselineStatementDate != null)
        'baseline_statement_date': baselineStatementDate,
      if (openingBilledDebtCent != null)
        'opening_billed_debt_cent': openingBilledDebtCent,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalAccountsCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? accountGroup,
    Value<String>? subType,
    Value<String>? iconKey,
    Value<String>? name,
    Value<String?>? note,
    Value<bool>? includeInNetWorth,
    Value<int>? openingBalanceCent,
    Value<String?>? openingEffectiveDate,
    Value<String>? accountBalanceVersion,
    Value<int>? sort,
    Value<int?>? creditLimitCent,
    Value<int?>? statementDay,
    Value<String?>? dueDayRuleType,
    Value<int?>? dueDayRuleValue,
    Value<String?>? statementDayInclusion,
    Value<String?>? debtBaselineState,
    Value<String?>? baselineStatementDate,
    Value<int?>? openingBilledDebtCent,
    Value<String?>? archivedAt,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? lastSeq,
    Value<int>? rowid,
  }) {
    return LocalAccountsCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      accountGroup: accountGroup ?? this.accountGroup,
      subType: subType ?? this.subType,
      iconKey: iconKey ?? this.iconKey,
      name: name ?? this.name,
      note: note ?? this.note,
      includeInNetWorth: includeInNetWorth ?? this.includeInNetWorth,
      openingBalanceCent: openingBalanceCent ?? this.openingBalanceCent,
      openingEffectiveDate: openingEffectiveDate ?? this.openingEffectiveDate,
      accountBalanceVersion:
          accountBalanceVersion ?? this.accountBalanceVersion,
      sort: sort ?? this.sort,
      creditLimitCent: creditLimitCent ?? this.creditLimitCent,
      statementDay: statementDay ?? this.statementDay,
      dueDayRuleType: dueDayRuleType ?? this.dueDayRuleType,
      dueDayRuleValue: dueDayRuleValue ?? this.dueDayRuleValue,
      statementDayInclusion:
          statementDayInclusion ?? this.statementDayInclusion,
      debtBaselineState: debtBaselineState ?? this.debtBaselineState,
      baselineStatementDate:
          baselineStatementDate ?? this.baselineStatementDate,
      openingBilledDebtCent:
          openingBilledDebtCent ?? this.openingBilledDebtCent,
      archivedAt: archivedAt ?? this.archivedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lastSeq: lastSeq ?? this.lastSeq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (accountGroup.present) {
      map['account_group'] = Variable<String>(accountGroup.value);
    }
    if (subType.present) {
      map['sub_type'] = Variable<String>(subType.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (includeInNetWorth.present) {
      map['include_in_net_worth'] = Variable<bool>(includeInNetWorth.value);
    }
    if (openingBalanceCent.present) {
      map['opening_balance_cent'] = Variable<int>(openingBalanceCent.value);
    }
    if (openingEffectiveDate.present) {
      map['opening_effective_date'] = Variable<String>(
        openingEffectiveDate.value,
      );
    }
    if (accountBalanceVersion.present) {
      map['account_balance_version'] = Variable<String>(
        accountBalanceVersion.value,
      );
    }
    if (sort.present) {
      map['sort'] = Variable<int>(sort.value);
    }
    if (creditLimitCent.present) {
      map['credit_limit_cent'] = Variable<int>(creditLimitCent.value);
    }
    if (statementDay.present) {
      map['statement_day'] = Variable<int>(statementDay.value);
    }
    if (dueDayRuleType.present) {
      map['due_day_rule_type'] = Variable<String>(dueDayRuleType.value);
    }
    if (dueDayRuleValue.present) {
      map['due_day_rule_value'] = Variable<int>(dueDayRuleValue.value);
    }
    if (statementDayInclusion.present) {
      map['statement_day_inclusion'] = Variable<String>(
        statementDayInclusion.value,
      );
    }
    if (debtBaselineState.present) {
      map['debt_baseline_state'] = Variable<String>(debtBaselineState.value);
    }
    if (baselineStatementDate.present) {
      map['baseline_statement_date'] = Variable<String>(
        baselineStatementDate.value,
      );
    }
    if (openingBilledDebtCent.present) {
      map['opening_billed_debt_cent'] = Variable<int>(
        openingBilledDebtCent.value,
      );
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<String>(archivedAt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccountsCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('accountGroup: $accountGroup, ')
          ..write('subType: $subType, ')
          ..write('iconKey: $iconKey, ')
          ..write('name: $name, ')
          ..write('note: $note, ')
          ..write('includeInNetWorth: $includeInNetWorth, ')
          ..write('openingBalanceCent: $openingBalanceCent, ')
          ..write('openingEffectiveDate: $openingEffectiveDate, ')
          ..write('accountBalanceVersion: $accountBalanceVersion, ')
          ..write('sort: $sort, ')
          ..write('creditLimitCent: $creditLimitCent, ')
          ..write('statementDay: $statementDay, ')
          ..write('dueDayRuleType: $dueDayRuleType, ')
          ..write('dueDayRuleValue: $dueDayRuleValue, ')
          ..write('statementDayInclusion: $statementDayInclusion, ')
          ..write('debtBaselineState: $debtBaselineState, ')
          ..write('baselineStatementDate: $baselineStatementDate, ')
          ..write('openingBilledDebtCent: $openingBilledDebtCent, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalTransactionsTable extends LocalTransactions
    with TableInfo<$LocalTransactionsTable, LocalTransaction> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalTransactionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ownerUserIdMeta = const VerificationMeta(
    'ownerUserId',
  );
  @override
  late final GeneratedColumn<String> ownerUserId = GeneratedColumn<String>(
    'owner_user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _authorDetachedMeta = const VerificationMeta(
    'authorDetached',
  );
  @override
  late final GeneratedColumn<bool> authorDetached = GeneratedColumn<bool>(
    'author_detached',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("author_detached" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _accountMaskedMeta = const VerificationMeta(
    'accountMasked',
  );
  @override
  late final GeneratedColumn<bool> accountMasked = GeneratedColumn<bool>(
    'account_masked',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("account_masked" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _amountCentMeta = const VerificationMeta(
    'amountCent',
  );
  @override
  late final GeneratedColumn<int> amountCent = GeneratedColumn<int>(
    'amount_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _toAccountIdMeta = const VerificationMeta(
    'toAccountId',
  );
  @override
  late final GeneratedColumn<String> toAccountId = GeneratedColumn<String>(
    'to_account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _originalTransactionIdMeta =
      const VerificationMeta('originalTransactionId');
  @override
  late final GeneratedColumn<String> originalTransactionId =
      GeneratedColumn<String>(
        'original_transaction_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _recurringTaskIdMeta = const VerificationMeta(
    'recurringTaskId',
  );
  @override
  late final GeneratedColumn<String> recurringTaskId = GeneratedColumn<String>(
    'recurring_task_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _plannedOccurrenceMeta = const VerificationMeta(
    'plannedOccurrence',
  );
  @override
  late final GeneratedColumn<String> plannedOccurrence =
      GeneratedColumn<String>(
        'planned_occurrence',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _savingPlanIdMeta = const VerificationMeta(
    'savingPlanId',
  );
  @override
  late final GeneratedColumn<String> savingPlanId = GeneratedColumn<String>(
    'saving_plan_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _originLedgerIdMeta = const VerificationMeta(
    'originLedgerId',
  );
  @override
  late final GeneratedColumn<String> originLedgerId = GeneratedColumn<String>(
    'origin_ledger_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _originTransactionIdMeta =
      const VerificationMeta('originTransactionId');
  @override
  late final GeneratedColumn<String> originTransactionId =
      GeneratedColumn<String>(
        'origin_transaction_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _detachedLedgerNameMeta =
      const VerificationMeta('detachedLedgerName');
  @override
  late final GeneratedColumn<String> detachedLedgerName =
      GeneratedColumn<String>(
        'detached_ledger_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _detachedCategoryNameMeta =
      const VerificationMeta('detachedCategoryName');
  @override
  late final GeneratedColumn<String> detachedCategoryName =
      GeneratedColumn<String>(
        'detached_category_name',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _detachedAtMeta = const VerificationMeta(
    'detachedAt',
  );
  @override
  late final GeneratedColumn<String> detachedAt = GeneratedColumn<String>(
    'detached_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('manual'),
  );
  static const VerificationMeta _importSourceIdMeta = const VerificationMeta(
    'importSourceId',
  );
  @override
  late final GeneratedColumn<String> importSourceId = GeneratedColumn<String>(
    'import_source_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bizDateMeta = const VerificationMeta(
    'bizDate',
  );
  @override
  late final GeneratedColumn<String> bizDate = GeneratedColumn<String>(
    'biz_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bizTimeMeta = const VerificationMeta(
    'bizTime',
  );
  @override
  late final GeneratedColumn<String> bizTime = GeneratedColumn<String>(
    'biz_time',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdByMeta = const VerificationMeta(
    'createdBy',
  );
  @override
  late final GeneratedColumn<String> createdBy = GeneratedColumn<String>(
    'created_by',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    scope,
    ownerUserId,
    ledgerId,
    authorDetached,
    accountMasked,
    type,
    amountCent,
    accountId,
    toAccountId,
    categoryId,
    originalTransactionId,
    recurringTaskId,
    plannedOccurrence,
    savingPlanId,
    originLedgerId,
    originTransactionId,
    detachedLedgerName,
    detachedCategoryName,
    detachedAt,
    note,
    source,
    importSourceId,
    bizDate,
    bizTime,
    createdBy,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_transactions';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalTransaction> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('owner_user_id')) {
      context.handle(
        _ownerUserIdMeta,
        ownerUserId.isAcceptableOrUnknown(
          data['owner_user_id']!,
          _ownerUserIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_ownerUserIdMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    }
    if (data.containsKey('author_detached')) {
      context.handle(
        _authorDetachedMeta,
        authorDetached.isAcceptableOrUnknown(
          data['author_detached']!,
          _authorDetachedMeta,
        ),
      );
    }
    if (data.containsKey('account_masked')) {
      context.handle(
        _accountMaskedMeta,
        accountMasked.isAcceptableOrUnknown(
          data['account_masked']!,
          _accountMaskedMeta,
        ),
      );
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    } else if (isInserting) {
      context.missing(_typeMeta);
    }
    if (data.containsKey('amount_cent')) {
      context.handle(
        _amountCentMeta,
        amountCent.isAcceptableOrUnknown(data['amount_cent']!, _amountCentMeta),
      );
    } else if (isInserting) {
      context.missing(_amountCentMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    }
    if (data.containsKey('to_account_id')) {
      context.handle(
        _toAccountIdMeta,
        toAccountId.isAcceptableOrUnknown(
          data['to_account_id']!,
          _toAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    }
    if (data.containsKey('original_transaction_id')) {
      context.handle(
        _originalTransactionIdMeta,
        originalTransactionId.isAcceptableOrUnknown(
          data['original_transaction_id']!,
          _originalTransactionIdMeta,
        ),
      );
    }
    if (data.containsKey('recurring_task_id')) {
      context.handle(
        _recurringTaskIdMeta,
        recurringTaskId.isAcceptableOrUnknown(
          data['recurring_task_id']!,
          _recurringTaskIdMeta,
        ),
      );
    }
    if (data.containsKey('planned_occurrence')) {
      context.handle(
        _plannedOccurrenceMeta,
        plannedOccurrence.isAcceptableOrUnknown(
          data['planned_occurrence']!,
          _plannedOccurrenceMeta,
        ),
      );
    }
    if (data.containsKey('saving_plan_id')) {
      context.handle(
        _savingPlanIdMeta,
        savingPlanId.isAcceptableOrUnknown(
          data['saving_plan_id']!,
          _savingPlanIdMeta,
        ),
      );
    }
    if (data.containsKey('origin_ledger_id')) {
      context.handle(
        _originLedgerIdMeta,
        originLedgerId.isAcceptableOrUnknown(
          data['origin_ledger_id']!,
          _originLedgerIdMeta,
        ),
      );
    }
    if (data.containsKey('origin_transaction_id')) {
      context.handle(
        _originTransactionIdMeta,
        originTransactionId.isAcceptableOrUnknown(
          data['origin_transaction_id']!,
          _originTransactionIdMeta,
        ),
      );
    }
    if (data.containsKey('detached_ledger_name')) {
      context.handle(
        _detachedLedgerNameMeta,
        detachedLedgerName.isAcceptableOrUnknown(
          data['detached_ledger_name']!,
          _detachedLedgerNameMeta,
        ),
      );
    }
    if (data.containsKey('detached_category_name')) {
      context.handle(
        _detachedCategoryNameMeta,
        detachedCategoryName.isAcceptableOrUnknown(
          data['detached_category_name']!,
          _detachedCategoryNameMeta,
        ),
      );
    }
    if (data.containsKey('detached_at')) {
      context.handle(
        _detachedAtMeta,
        detachedAt.isAcceptableOrUnknown(data['detached_at']!, _detachedAtMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('import_source_id')) {
      context.handle(
        _importSourceIdMeta,
        importSourceId.isAcceptableOrUnknown(
          data['import_source_id']!,
          _importSourceIdMeta,
        ),
      );
    }
    if (data.containsKey('biz_date')) {
      context.handle(
        _bizDateMeta,
        bizDate.isAcceptableOrUnknown(data['biz_date']!, _bizDateMeta),
      );
    } else if (isInserting) {
      context.missing(_bizDateMeta);
    }
    if (data.containsKey('biz_time')) {
      context.handle(
        _bizTimeMeta,
        bizTime.isAcceptableOrUnknown(data['biz_time']!, _bizTimeMeta),
      );
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalTransaction map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalTransaction(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      ownerUserId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}owner_user_id'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      ),
      authorDetached: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}author_detached'],
      )!,
      accountMasked: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}account_masked'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      amountCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}amount_cent'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      ),
      toAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}to_account_id'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      ),
      originalTransactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_transaction_id'],
      ),
      recurringTaskId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recurring_task_id'],
      ),
      plannedOccurrence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}planned_occurrence'],
      ),
      savingPlanId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}saving_plan_id'],
      ),
      originLedgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_ledger_id'],
      ),
      originTransactionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}origin_transaction_id'],
      ),
      detachedLedgerName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detached_ledger_name'],
      ),
      detachedCategoryName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detached_category_name'],
      ),
      detachedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detached_at'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      importSourceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}import_source_id'],
      ),
      bizDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}biz_date'],
      )!,
      bizTime: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}biz_time'],
      ),
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
    );
  }

  @override
  $LocalTransactionsTable createAlias(String alias) {
    return $LocalTransactionsTable(attachedDatabase, alias);
  }
}

class LocalTransaction extends DataClass
    implements Insertable<LocalTransaction> {
  final String id;
  final String instanceId;
  final String userId;
  final String scope;
  final String ownerUserId;
  final String? ledgerId;
  final bool authorDetached;
  final bool accountMasked;
  final String type;
  final int amountCent;
  final String? accountId;
  final String? toAccountId;
  final String? categoryId;
  final String? originalTransactionId;
  final String? recurringTaskId;
  final String? plannedOccurrence;
  final String? savingPlanId;
  final String? originLedgerId;
  final String? originTransactionId;
  final String? detachedLedgerName;
  final String? detachedCategoryName;
  final String? detachedAt;
  final String? note;
  final String source;
  final String? importSourceId;
  final String bizDate;
  final String? bizTime;
  final String createdBy;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;
  const LocalTransaction({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.scope,
    required this.ownerUserId,
    this.ledgerId,
    required this.authorDetached,
    required this.accountMasked,
    required this.type,
    required this.amountCent,
    this.accountId,
    this.toAccountId,
    this.categoryId,
    this.originalTransactionId,
    this.recurringTaskId,
    this.plannedOccurrence,
    this.savingPlanId,
    this.originLedgerId,
    this.originTransactionId,
    this.detachedLedgerName,
    this.detachedCategoryName,
    this.detachedAt,
    this.note,
    required this.source,
    this.importSourceId,
    required this.bizDate,
    this.bizTime,
    required this.createdBy,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lastSeq,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['scope'] = Variable<String>(scope);
    map['owner_user_id'] = Variable<String>(ownerUserId);
    if (!nullToAbsent || ledgerId != null) {
      map['ledger_id'] = Variable<String>(ledgerId);
    }
    map['author_detached'] = Variable<bool>(authorDetached);
    map['account_masked'] = Variable<bool>(accountMasked);
    map['type'] = Variable<String>(type);
    map['amount_cent'] = Variable<int>(amountCent);
    if (!nullToAbsent || accountId != null) {
      map['account_id'] = Variable<String>(accountId);
    }
    if (!nullToAbsent || toAccountId != null) {
      map['to_account_id'] = Variable<String>(toAccountId);
    }
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<String>(categoryId);
    }
    if (!nullToAbsent || originalTransactionId != null) {
      map['original_transaction_id'] = Variable<String>(originalTransactionId);
    }
    if (!nullToAbsent || recurringTaskId != null) {
      map['recurring_task_id'] = Variable<String>(recurringTaskId);
    }
    if (!nullToAbsent || plannedOccurrence != null) {
      map['planned_occurrence'] = Variable<String>(plannedOccurrence);
    }
    if (!nullToAbsent || savingPlanId != null) {
      map['saving_plan_id'] = Variable<String>(savingPlanId);
    }
    if (!nullToAbsent || originLedgerId != null) {
      map['origin_ledger_id'] = Variable<String>(originLedgerId);
    }
    if (!nullToAbsent || originTransactionId != null) {
      map['origin_transaction_id'] = Variable<String>(originTransactionId);
    }
    if (!nullToAbsent || detachedLedgerName != null) {
      map['detached_ledger_name'] = Variable<String>(detachedLedgerName);
    }
    if (!nullToAbsent || detachedCategoryName != null) {
      map['detached_category_name'] = Variable<String>(detachedCategoryName);
    }
    if (!nullToAbsent || detachedAt != null) {
      map['detached_at'] = Variable<String>(detachedAt);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || importSourceId != null) {
      map['import_source_id'] = Variable<String>(importSourceId);
    }
    map['biz_date'] = Variable<String>(bizDate);
    if (!nullToAbsent || bizTime != null) {
      map['biz_time'] = Variable<String>(bizTime);
    }
    map['created_by'] = Variable<String>(createdBy);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['last_seq'] = Variable<String>(lastSeq);
    return map;
  }

  LocalTransactionsCompanion toCompanion(bool nullToAbsent) {
    return LocalTransactionsCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      scope: Value(scope),
      ownerUserId: Value(ownerUserId),
      ledgerId: ledgerId == null && nullToAbsent
          ? const Value.absent()
          : Value(ledgerId),
      authorDetached: Value(authorDetached),
      accountMasked: Value(accountMasked),
      type: Value(type),
      amountCent: Value(amountCent),
      accountId: accountId == null && nullToAbsent
          ? const Value.absent()
          : Value(accountId),
      toAccountId: toAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(toAccountId),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      originalTransactionId: originalTransactionId == null && nullToAbsent
          ? const Value.absent()
          : Value(originalTransactionId),
      recurringTaskId: recurringTaskId == null && nullToAbsent
          ? const Value.absent()
          : Value(recurringTaskId),
      plannedOccurrence: plannedOccurrence == null && nullToAbsent
          ? const Value.absent()
          : Value(plannedOccurrence),
      savingPlanId: savingPlanId == null && nullToAbsent
          ? const Value.absent()
          : Value(savingPlanId),
      originLedgerId: originLedgerId == null && nullToAbsent
          ? const Value.absent()
          : Value(originLedgerId),
      originTransactionId: originTransactionId == null && nullToAbsent
          ? const Value.absent()
          : Value(originTransactionId),
      detachedLedgerName: detachedLedgerName == null && nullToAbsent
          ? const Value.absent()
          : Value(detachedLedgerName),
      detachedCategoryName: detachedCategoryName == null && nullToAbsent
          ? const Value.absent()
          : Value(detachedCategoryName),
      detachedAt: detachedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(detachedAt),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      source: Value(source),
      importSourceId: importSourceId == null && nullToAbsent
          ? const Value.absent()
          : Value(importSourceId),
      bizDate: Value(bizDate),
      bizTime: bizTime == null && nullToAbsent
          ? const Value.absent()
          : Value(bizTime),
      createdBy: Value(createdBy),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lastSeq: Value(lastSeq),
    );
  }

  factory LocalTransaction.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalTransaction(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      scope: serializer.fromJson<String>(json['scope']),
      ownerUserId: serializer.fromJson<String>(json['ownerUserId']),
      ledgerId: serializer.fromJson<String?>(json['ledgerId']),
      authorDetached: serializer.fromJson<bool>(json['authorDetached']),
      accountMasked: serializer.fromJson<bool>(json['accountMasked']),
      type: serializer.fromJson<String>(json['type']),
      amountCent: serializer.fromJson<int>(json['amountCent']),
      accountId: serializer.fromJson<String?>(json['accountId']),
      toAccountId: serializer.fromJson<String?>(json['toAccountId']),
      categoryId: serializer.fromJson<String?>(json['categoryId']),
      originalTransactionId: serializer.fromJson<String?>(
        json['originalTransactionId'],
      ),
      recurringTaskId: serializer.fromJson<String?>(json['recurringTaskId']),
      plannedOccurrence: serializer.fromJson<String?>(
        json['plannedOccurrence'],
      ),
      savingPlanId: serializer.fromJson<String?>(json['savingPlanId']),
      originLedgerId: serializer.fromJson<String?>(json['originLedgerId']),
      originTransactionId: serializer.fromJson<String?>(
        json['originTransactionId'],
      ),
      detachedLedgerName: serializer.fromJson<String?>(
        json['detachedLedgerName'],
      ),
      detachedCategoryName: serializer.fromJson<String?>(
        json['detachedCategoryName'],
      ),
      detachedAt: serializer.fromJson<String?>(json['detachedAt']),
      note: serializer.fromJson<String?>(json['note']),
      source: serializer.fromJson<String>(json['source']),
      importSourceId: serializer.fromJson<String?>(json['importSourceId']),
      bizDate: serializer.fromJson<String>(json['bizDate']),
      bizTime: serializer.fromJson<String?>(json['bizTime']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'scope': serializer.toJson<String>(scope),
      'ownerUserId': serializer.toJson<String>(ownerUserId),
      'ledgerId': serializer.toJson<String?>(ledgerId),
      'authorDetached': serializer.toJson<bool>(authorDetached),
      'accountMasked': serializer.toJson<bool>(accountMasked),
      'type': serializer.toJson<String>(type),
      'amountCent': serializer.toJson<int>(amountCent),
      'accountId': serializer.toJson<String?>(accountId),
      'toAccountId': serializer.toJson<String?>(toAccountId),
      'categoryId': serializer.toJson<String?>(categoryId),
      'originalTransactionId': serializer.toJson<String?>(
        originalTransactionId,
      ),
      'recurringTaskId': serializer.toJson<String?>(recurringTaskId),
      'plannedOccurrence': serializer.toJson<String?>(plannedOccurrence),
      'savingPlanId': serializer.toJson<String?>(savingPlanId),
      'originLedgerId': serializer.toJson<String?>(originLedgerId),
      'originTransactionId': serializer.toJson<String?>(originTransactionId),
      'detachedLedgerName': serializer.toJson<String?>(detachedLedgerName),
      'detachedCategoryName': serializer.toJson<String?>(detachedCategoryName),
      'detachedAt': serializer.toJson<String?>(detachedAt),
      'note': serializer.toJson<String?>(note),
      'source': serializer.toJson<String>(source),
      'importSourceId': serializer.toJson<String?>(importSourceId),
      'bizDate': serializer.toJson<String>(bizDate),
      'bizTime': serializer.toJson<String?>(bizTime),
      'createdBy': serializer.toJson<String>(createdBy),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'lastSeq': serializer.toJson<String>(lastSeq),
    };
  }

  LocalTransaction copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? scope,
    String? ownerUserId,
    Value<String?> ledgerId = const Value.absent(),
    bool? authorDetached,
    bool? accountMasked,
    String? type,
    int? amountCent,
    Value<String?> accountId = const Value.absent(),
    Value<String?> toAccountId = const Value.absent(),
    Value<String?> categoryId = const Value.absent(),
    Value<String?> originalTransactionId = const Value.absent(),
    Value<String?> recurringTaskId = const Value.absent(),
    Value<String?> plannedOccurrence = const Value.absent(),
    Value<String?> savingPlanId = const Value.absent(),
    Value<String?> originLedgerId = const Value.absent(),
    Value<String?> originTransactionId = const Value.absent(),
    Value<String?> detachedLedgerName = const Value.absent(),
    Value<String?> detachedCategoryName = const Value.absent(),
    Value<String?> detachedAt = const Value.absent(),
    Value<String?> note = const Value.absent(),
    String? source,
    Value<String?> importSourceId = const Value.absent(),
    String? bizDate,
    Value<String?> bizTime = const Value.absent(),
    String? createdBy,
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? lastSeq,
  }) => LocalTransaction(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    scope: scope ?? this.scope,
    ownerUserId: ownerUserId ?? this.ownerUserId,
    ledgerId: ledgerId.present ? ledgerId.value : this.ledgerId,
    authorDetached: authorDetached ?? this.authorDetached,
    accountMasked: accountMasked ?? this.accountMasked,
    type: type ?? this.type,
    amountCent: amountCent ?? this.amountCent,
    accountId: accountId.present ? accountId.value : this.accountId,
    toAccountId: toAccountId.present ? toAccountId.value : this.toAccountId,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    originalTransactionId: originalTransactionId.present
        ? originalTransactionId.value
        : this.originalTransactionId,
    recurringTaskId: recurringTaskId.present
        ? recurringTaskId.value
        : this.recurringTaskId,
    plannedOccurrence: plannedOccurrence.present
        ? plannedOccurrence.value
        : this.plannedOccurrence,
    savingPlanId: savingPlanId.present ? savingPlanId.value : this.savingPlanId,
    originLedgerId: originLedgerId.present
        ? originLedgerId.value
        : this.originLedgerId,
    originTransactionId: originTransactionId.present
        ? originTransactionId.value
        : this.originTransactionId,
    detachedLedgerName: detachedLedgerName.present
        ? detachedLedgerName.value
        : this.detachedLedgerName,
    detachedCategoryName: detachedCategoryName.present
        ? detachedCategoryName.value
        : this.detachedCategoryName,
    detachedAt: detachedAt.present ? detachedAt.value : this.detachedAt,
    note: note.present ? note.value : this.note,
    source: source ?? this.source,
    importSourceId: importSourceId.present
        ? importSourceId.value
        : this.importSourceId,
    bizDate: bizDate ?? this.bizDate,
    bizTime: bizTime.present ? bizTime.value : this.bizTime,
    createdBy: createdBy ?? this.createdBy,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lastSeq: lastSeq ?? this.lastSeq,
  );
  LocalTransaction copyWithCompanion(LocalTransactionsCompanion data) {
    return LocalTransaction(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      scope: data.scope.present ? data.scope.value : this.scope,
      ownerUserId: data.ownerUserId.present
          ? data.ownerUserId.value
          : this.ownerUserId,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      authorDetached: data.authorDetached.present
          ? data.authorDetached.value
          : this.authorDetached,
      accountMasked: data.accountMasked.present
          ? data.accountMasked.value
          : this.accountMasked,
      type: data.type.present ? data.type.value : this.type,
      amountCent: data.amountCent.present
          ? data.amountCent.value
          : this.amountCent,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      toAccountId: data.toAccountId.present
          ? data.toAccountId.value
          : this.toAccountId,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      originalTransactionId: data.originalTransactionId.present
          ? data.originalTransactionId.value
          : this.originalTransactionId,
      recurringTaskId: data.recurringTaskId.present
          ? data.recurringTaskId.value
          : this.recurringTaskId,
      plannedOccurrence: data.plannedOccurrence.present
          ? data.plannedOccurrence.value
          : this.plannedOccurrence,
      savingPlanId: data.savingPlanId.present
          ? data.savingPlanId.value
          : this.savingPlanId,
      originLedgerId: data.originLedgerId.present
          ? data.originLedgerId.value
          : this.originLedgerId,
      originTransactionId: data.originTransactionId.present
          ? data.originTransactionId.value
          : this.originTransactionId,
      detachedLedgerName: data.detachedLedgerName.present
          ? data.detachedLedgerName.value
          : this.detachedLedgerName,
      detachedCategoryName: data.detachedCategoryName.present
          ? data.detachedCategoryName.value
          : this.detachedCategoryName,
      detachedAt: data.detachedAt.present
          ? data.detachedAt.value
          : this.detachedAt,
      note: data.note.present ? data.note.value : this.note,
      source: data.source.present ? data.source.value : this.source,
      importSourceId: data.importSourceId.present
          ? data.importSourceId.value
          : this.importSourceId,
      bizDate: data.bizDate.present ? data.bizDate.value : this.bizDate,
      bizTime: data.bizTime.present ? data.bizTime.value : this.bizTime,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalTransaction(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('scope: $scope, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('authorDetached: $authorDetached, ')
          ..write('accountMasked: $accountMasked, ')
          ..write('type: $type, ')
          ..write('amountCent: $amountCent, ')
          ..write('accountId: $accountId, ')
          ..write('toAccountId: $toAccountId, ')
          ..write('categoryId: $categoryId, ')
          ..write('originalTransactionId: $originalTransactionId, ')
          ..write('recurringTaskId: $recurringTaskId, ')
          ..write('plannedOccurrence: $plannedOccurrence, ')
          ..write('savingPlanId: $savingPlanId, ')
          ..write('originLedgerId: $originLedgerId, ')
          ..write('originTransactionId: $originTransactionId, ')
          ..write('detachedLedgerName: $detachedLedgerName, ')
          ..write('detachedCategoryName: $detachedCategoryName, ')
          ..write('detachedAt: $detachedAt, ')
          ..write('note: $note, ')
          ..write('source: $source, ')
          ..write('importSourceId: $importSourceId, ')
          ..write('bizDate: $bizDate, ')
          ..write('bizTime: $bizTime, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hashAll([
    id,
    instanceId,
    userId,
    scope,
    ownerUserId,
    ledgerId,
    authorDetached,
    accountMasked,
    type,
    amountCent,
    accountId,
    toAccountId,
    categoryId,
    originalTransactionId,
    recurringTaskId,
    plannedOccurrence,
    savingPlanId,
    originLedgerId,
    originTransactionId,
    detachedLedgerName,
    detachedCategoryName,
    detachedAt,
    note,
    source,
    importSourceId,
    bizDate,
    bizTime,
    createdBy,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ]);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalTransaction &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.scope == this.scope &&
          other.ownerUserId == this.ownerUserId &&
          other.ledgerId == this.ledgerId &&
          other.authorDetached == this.authorDetached &&
          other.accountMasked == this.accountMasked &&
          other.type == this.type &&
          other.amountCent == this.amountCent &&
          other.accountId == this.accountId &&
          other.toAccountId == this.toAccountId &&
          other.categoryId == this.categoryId &&
          other.originalTransactionId == this.originalTransactionId &&
          other.recurringTaskId == this.recurringTaskId &&
          other.plannedOccurrence == this.plannedOccurrence &&
          other.savingPlanId == this.savingPlanId &&
          other.originLedgerId == this.originLedgerId &&
          other.originTransactionId == this.originTransactionId &&
          other.detachedLedgerName == this.detachedLedgerName &&
          other.detachedCategoryName == this.detachedCategoryName &&
          other.detachedAt == this.detachedAt &&
          other.note == this.note &&
          other.source == this.source &&
          other.importSourceId == this.importSourceId &&
          other.bizDate == this.bizDate &&
          other.bizTime == this.bizTime &&
          other.createdBy == this.createdBy &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lastSeq == this.lastSeq);
}

class LocalTransactionsCompanion extends UpdateCompanion<LocalTransaction> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> scope;
  final Value<String> ownerUserId;
  final Value<String?> ledgerId;
  final Value<bool> authorDetached;
  final Value<bool> accountMasked;
  final Value<String> type;
  final Value<int> amountCent;
  final Value<String?> accountId;
  final Value<String?> toAccountId;
  final Value<String?> categoryId;
  final Value<String?> originalTransactionId;
  final Value<String?> recurringTaskId;
  final Value<String?> plannedOccurrence;
  final Value<String?> savingPlanId;
  final Value<String?> originLedgerId;
  final Value<String?> originTransactionId;
  final Value<String?> detachedLedgerName;
  final Value<String?> detachedCategoryName;
  final Value<String?> detachedAt;
  final Value<String?> note;
  final Value<String> source;
  final Value<String?> importSourceId;
  final Value<String> bizDate;
  final Value<String?> bizTime;
  final Value<String> createdBy;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> lastSeq;
  final Value<int> rowid;
  const LocalTransactionsCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.scope = const Value.absent(),
    this.ownerUserId = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.authorDetached = const Value.absent(),
    this.accountMasked = const Value.absent(),
    this.type = const Value.absent(),
    this.amountCent = const Value.absent(),
    this.accountId = const Value.absent(),
    this.toAccountId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.originalTransactionId = const Value.absent(),
    this.recurringTaskId = const Value.absent(),
    this.plannedOccurrence = const Value.absent(),
    this.savingPlanId = const Value.absent(),
    this.originLedgerId = const Value.absent(),
    this.originTransactionId = const Value.absent(),
    this.detachedLedgerName = const Value.absent(),
    this.detachedCategoryName = const Value.absent(),
    this.detachedAt = const Value.absent(),
    this.note = const Value.absent(),
    this.source = const Value.absent(),
    this.importSourceId = const Value.absent(),
    this.bizDate = const Value.absent(),
    this.bizTime = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalTransactionsCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String scope,
    required String ownerUserId,
    this.ledgerId = const Value.absent(),
    this.authorDetached = const Value.absent(),
    this.accountMasked = const Value.absent(),
    required String type,
    required int amountCent,
    this.accountId = const Value.absent(),
    this.toAccountId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.originalTransactionId = const Value.absent(),
    this.recurringTaskId = const Value.absent(),
    this.plannedOccurrence = const Value.absent(),
    this.savingPlanId = const Value.absent(),
    this.originLedgerId = const Value.absent(),
    this.originTransactionId = const Value.absent(),
    this.detachedLedgerName = const Value.absent(),
    this.detachedCategoryName = const Value.absent(),
    this.detachedAt = const Value.absent(),
    this.note = const Value.absent(),
    this.source = const Value.absent(),
    this.importSourceId = const Value.absent(),
    required String bizDate,
    this.bizTime = const Value.absent(),
    required String createdBy,
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       scope = Value(scope),
       ownerUserId = Value(ownerUserId),
       type = Value(type),
       amountCent = Value(amountCent),
       bizDate = Value(bizDate),
       createdBy = Value(createdBy),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalTransaction> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? scope,
    Expression<String>? ownerUserId,
    Expression<String>? ledgerId,
    Expression<bool>? authorDetached,
    Expression<bool>? accountMasked,
    Expression<String>? type,
    Expression<int>? amountCent,
    Expression<String>? accountId,
    Expression<String>? toAccountId,
    Expression<String>? categoryId,
    Expression<String>? originalTransactionId,
    Expression<String>? recurringTaskId,
    Expression<String>? plannedOccurrence,
    Expression<String>? savingPlanId,
    Expression<String>? originLedgerId,
    Expression<String>? originTransactionId,
    Expression<String>? detachedLedgerName,
    Expression<String>? detachedCategoryName,
    Expression<String>? detachedAt,
    Expression<String>? note,
    Expression<String>? source,
    Expression<String>? importSourceId,
    Expression<String>? bizDate,
    Expression<String>? bizTime,
    Expression<String>? createdBy,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? lastSeq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (scope != null) 'scope': scope,
      if (ownerUserId != null) 'owner_user_id': ownerUserId,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (authorDetached != null) 'author_detached': authorDetached,
      if (accountMasked != null) 'account_masked': accountMasked,
      if (type != null) 'type': type,
      if (amountCent != null) 'amount_cent': amountCent,
      if (accountId != null) 'account_id': accountId,
      if (toAccountId != null) 'to_account_id': toAccountId,
      if (categoryId != null) 'category_id': categoryId,
      if (originalTransactionId != null)
        'original_transaction_id': originalTransactionId,
      if (recurringTaskId != null) 'recurring_task_id': recurringTaskId,
      if (plannedOccurrence != null) 'planned_occurrence': plannedOccurrence,
      if (savingPlanId != null) 'saving_plan_id': savingPlanId,
      if (originLedgerId != null) 'origin_ledger_id': originLedgerId,
      if (originTransactionId != null)
        'origin_transaction_id': originTransactionId,
      if (detachedLedgerName != null)
        'detached_ledger_name': detachedLedgerName,
      if (detachedCategoryName != null)
        'detached_category_name': detachedCategoryName,
      if (detachedAt != null) 'detached_at': detachedAt,
      if (note != null) 'note': note,
      if (source != null) 'source': source,
      if (importSourceId != null) 'import_source_id': importSourceId,
      if (bizDate != null) 'biz_date': bizDate,
      if (bizTime != null) 'biz_time': bizTime,
      if (createdBy != null) 'created_by': createdBy,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalTransactionsCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? scope,
    Value<String>? ownerUserId,
    Value<String?>? ledgerId,
    Value<bool>? authorDetached,
    Value<bool>? accountMasked,
    Value<String>? type,
    Value<int>? amountCent,
    Value<String?>? accountId,
    Value<String?>? toAccountId,
    Value<String?>? categoryId,
    Value<String?>? originalTransactionId,
    Value<String?>? recurringTaskId,
    Value<String?>? plannedOccurrence,
    Value<String?>? savingPlanId,
    Value<String?>? originLedgerId,
    Value<String?>? originTransactionId,
    Value<String?>? detachedLedgerName,
    Value<String?>? detachedCategoryName,
    Value<String?>? detachedAt,
    Value<String?>? note,
    Value<String>? source,
    Value<String?>? importSourceId,
    Value<String>? bizDate,
    Value<String?>? bizTime,
    Value<String>? createdBy,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? lastSeq,
    Value<int>? rowid,
  }) {
    return LocalTransactionsCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      scope: scope ?? this.scope,
      ownerUserId: ownerUserId ?? this.ownerUserId,
      ledgerId: ledgerId ?? this.ledgerId,
      authorDetached: authorDetached ?? this.authorDetached,
      accountMasked: accountMasked ?? this.accountMasked,
      type: type ?? this.type,
      amountCent: amountCent ?? this.amountCent,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      categoryId: categoryId ?? this.categoryId,
      originalTransactionId:
          originalTransactionId ?? this.originalTransactionId,
      recurringTaskId: recurringTaskId ?? this.recurringTaskId,
      plannedOccurrence: plannedOccurrence ?? this.plannedOccurrence,
      savingPlanId: savingPlanId ?? this.savingPlanId,
      originLedgerId: originLedgerId ?? this.originLedgerId,
      originTransactionId: originTransactionId ?? this.originTransactionId,
      detachedLedgerName: detachedLedgerName ?? this.detachedLedgerName,
      detachedCategoryName: detachedCategoryName ?? this.detachedCategoryName,
      detachedAt: detachedAt ?? this.detachedAt,
      note: note ?? this.note,
      source: source ?? this.source,
      importSourceId: importSourceId ?? this.importSourceId,
      bizDate: bizDate ?? this.bizDate,
      bizTime: bizTime ?? this.bizTime,
      createdBy: createdBy ?? this.createdBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lastSeq: lastSeq ?? this.lastSeq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (ownerUserId.present) {
      map['owner_user_id'] = Variable<String>(ownerUserId.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (authorDetached.present) {
      map['author_detached'] = Variable<bool>(authorDetached.value);
    }
    if (accountMasked.present) {
      map['account_masked'] = Variable<bool>(accountMasked.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (amountCent.present) {
      map['amount_cent'] = Variable<int>(amountCent.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (toAccountId.present) {
      map['to_account_id'] = Variable<String>(toAccountId.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (originalTransactionId.present) {
      map['original_transaction_id'] = Variable<String>(
        originalTransactionId.value,
      );
    }
    if (recurringTaskId.present) {
      map['recurring_task_id'] = Variable<String>(recurringTaskId.value);
    }
    if (plannedOccurrence.present) {
      map['planned_occurrence'] = Variable<String>(plannedOccurrence.value);
    }
    if (savingPlanId.present) {
      map['saving_plan_id'] = Variable<String>(savingPlanId.value);
    }
    if (originLedgerId.present) {
      map['origin_ledger_id'] = Variable<String>(originLedgerId.value);
    }
    if (originTransactionId.present) {
      map['origin_transaction_id'] = Variable<String>(
        originTransactionId.value,
      );
    }
    if (detachedLedgerName.present) {
      map['detached_ledger_name'] = Variable<String>(detachedLedgerName.value);
    }
    if (detachedCategoryName.present) {
      map['detached_category_name'] = Variable<String>(
        detachedCategoryName.value,
      );
    }
    if (detachedAt.present) {
      map['detached_at'] = Variable<String>(detachedAt.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (importSourceId.present) {
      map['import_source_id'] = Variable<String>(importSourceId.value);
    }
    if (bizDate.present) {
      map['biz_date'] = Variable<String>(bizDate.value);
    }
    if (bizTime.present) {
      map['biz_time'] = Variable<String>(bizTime.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalTransactionsCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('scope: $scope, ')
          ..write('ownerUserId: $ownerUserId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('authorDetached: $authorDetached, ')
          ..write('accountMasked: $accountMasked, ')
          ..write('type: $type, ')
          ..write('amountCent: $amountCent, ')
          ..write('accountId: $accountId, ')
          ..write('toAccountId: $toAccountId, ')
          ..write('categoryId: $categoryId, ')
          ..write('originalTransactionId: $originalTransactionId, ')
          ..write('recurringTaskId: $recurringTaskId, ')
          ..write('plannedOccurrence: $plannedOccurrence, ')
          ..write('savingPlanId: $savingPlanId, ')
          ..write('originLedgerId: $originLedgerId, ')
          ..write('originTransactionId: $originTransactionId, ')
          ..write('detachedLedgerName: $detachedLedgerName, ')
          ..write('detachedCategoryName: $detachedCategoryName, ')
          ..write('detachedAt: $detachedAt, ')
          ..write('note: $note, ')
          ..write('source: $source, ')
          ..write('importSourceId: $importSourceId, ')
          ..write('bizDate: $bizDate, ')
          ..write('bizTime: $bizTime, ')
          ..write('createdBy: $createdBy, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalRecurringTasksTable extends LocalRecurringTasks
    with TableInfo<$LocalRecurringTasksTable, LocalRecurringTask> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalRecurringTasksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _categoryIdMeta = const VerificationMeta(
    'categoryId',
  );
  @override
  late final GeneratedColumn<String> categoryId = GeneratedColumn<String>(
    'category_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toAccountIdMeta = const VerificationMeta(
    'toAccountId',
  );
  @override
  late final GeneratedColumn<String> toAccountId = GeneratedColumn<String>(
    'to_account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _recordJsonMeta = const VerificationMeta(
    'recordJson',
  );
  @override
  late final GeneratedColumn<String> recordJson = GeneratedColumn<String>(
    'record_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    instanceId,
    userId,
    id,
    ledgerId,
    categoryId,
    accountId,
    toAccountId,
    recordJson,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_recurring_tasks';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalRecurringTask> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    }
    if (data.containsKey('category_id')) {
      context.handle(
        _categoryIdMeta,
        categoryId.isAcceptableOrUnknown(data['category_id']!, _categoryIdMeta),
      );
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('to_account_id')) {
      context.handle(
        _toAccountIdMeta,
        toAccountId.isAcceptableOrUnknown(
          data['to_account_id']!,
          _toAccountIdMeta,
        ),
      );
    }
    if (data.containsKey('record_json')) {
      context.handle(
        _recordJsonMeta,
        recordJson.isAcceptableOrUnknown(data['record_json']!, _recordJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_recordJsonMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalRecurringTask map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalRecurringTask(
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      ),
      categoryId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category_id'],
      ),
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      toAccountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}to_account_id'],
      ),
      recordJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}record_json'],
      )!,
    );
  }

  @override
  $LocalRecurringTasksTable createAlias(String alias) {
    return $LocalRecurringTasksTable(attachedDatabase, alias);
  }
}

class LocalRecurringTask extends DataClass
    implements Insertable<LocalRecurringTask> {
  final String instanceId;
  final String userId;
  final String id;
  final String? ledgerId;
  final String? categoryId;
  final String accountId;
  final String? toAccountId;
  final String recordJson;
  const LocalRecurringTask({
    required this.instanceId,
    required this.userId,
    required this.id,
    this.ledgerId,
    this.categoryId,
    required this.accountId,
    this.toAccountId,
    required this.recordJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || ledgerId != null) {
      map['ledger_id'] = Variable<String>(ledgerId);
    }
    if (!nullToAbsent || categoryId != null) {
      map['category_id'] = Variable<String>(categoryId);
    }
    map['account_id'] = Variable<String>(accountId);
    if (!nullToAbsent || toAccountId != null) {
      map['to_account_id'] = Variable<String>(toAccountId);
    }
    map['record_json'] = Variable<String>(recordJson);
    return map;
  }

  LocalRecurringTasksCompanion toCompanion(bool nullToAbsent) {
    return LocalRecurringTasksCompanion(
      instanceId: Value(instanceId),
      userId: Value(userId),
      id: Value(id),
      ledgerId: ledgerId == null && nullToAbsent
          ? const Value.absent()
          : Value(ledgerId),
      categoryId: categoryId == null && nullToAbsent
          ? const Value.absent()
          : Value(categoryId),
      accountId: Value(accountId),
      toAccountId: toAccountId == null && nullToAbsent
          ? const Value.absent()
          : Value(toAccountId),
      recordJson: Value(recordJson),
    );
  }

  factory LocalRecurringTask.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalRecurringTask(
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      id: serializer.fromJson<String>(json['id']),
      ledgerId: serializer.fromJson<String?>(json['ledgerId']),
      categoryId: serializer.fromJson<String?>(json['categoryId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      toAccountId: serializer.fromJson<String?>(json['toAccountId']),
      recordJson: serializer.fromJson<String>(json['recordJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'id': serializer.toJson<String>(id),
      'ledgerId': serializer.toJson<String?>(ledgerId),
      'categoryId': serializer.toJson<String?>(categoryId),
      'accountId': serializer.toJson<String>(accountId),
      'toAccountId': serializer.toJson<String?>(toAccountId),
      'recordJson': serializer.toJson<String>(recordJson),
    };
  }

  LocalRecurringTask copyWith({
    String? instanceId,
    String? userId,
    String? id,
    Value<String?> ledgerId = const Value.absent(),
    Value<String?> categoryId = const Value.absent(),
    String? accountId,
    Value<String?> toAccountId = const Value.absent(),
    String? recordJson,
  }) => LocalRecurringTask(
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    id: id ?? this.id,
    ledgerId: ledgerId.present ? ledgerId.value : this.ledgerId,
    categoryId: categoryId.present ? categoryId.value : this.categoryId,
    accountId: accountId ?? this.accountId,
    toAccountId: toAccountId.present ? toAccountId.value : this.toAccountId,
    recordJson: recordJson ?? this.recordJson,
  );
  LocalRecurringTask copyWithCompanion(LocalRecurringTasksCompanion data) {
    return LocalRecurringTask(
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      id: data.id.present ? data.id.value : this.id,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      categoryId: data.categoryId.present
          ? data.categoryId.value
          : this.categoryId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      toAccountId: data.toAccountId.present
          ? data.toAccountId.value
          : this.toAccountId,
      recordJson: data.recordJson.present
          ? data.recordJson.value
          : this.recordJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalRecurringTask(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('id: $id, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('categoryId: $categoryId, ')
          ..write('accountId: $accountId, ')
          ..write('toAccountId: $toAccountId, ')
          ..write('recordJson: $recordJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    instanceId,
    userId,
    id,
    ledgerId,
    categoryId,
    accountId,
    toAccountId,
    recordJson,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalRecurringTask &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.id == this.id &&
          other.ledgerId == this.ledgerId &&
          other.categoryId == this.categoryId &&
          other.accountId == this.accountId &&
          other.toAccountId == this.toAccountId &&
          other.recordJson == this.recordJson);
}

class LocalRecurringTasksCompanion extends UpdateCompanion<LocalRecurringTask> {
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> id;
  final Value<String?> ledgerId;
  final Value<String?> categoryId;
  final Value<String> accountId;
  final Value<String?> toAccountId;
  final Value<String> recordJson;
  final Value<int> rowid;
  const LocalRecurringTasksCompanion({
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.id = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.categoryId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.toAccountId = const Value.absent(),
    this.recordJson = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalRecurringTasksCompanion.insert({
    required String instanceId,
    required String userId,
    required String id,
    this.ledgerId = const Value.absent(),
    this.categoryId = const Value.absent(),
    required String accountId,
    this.toAccountId = const Value.absent(),
    required String recordJson,
    this.rowid = const Value.absent(),
  }) : instanceId = Value(instanceId),
       userId = Value(userId),
       id = Value(id),
       accountId = Value(accountId),
       recordJson = Value(recordJson);
  static Insertable<LocalRecurringTask> custom({
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? id,
    Expression<String>? ledgerId,
    Expression<String>? categoryId,
    Expression<String>? accountId,
    Expression<String>? toAccountId,
    Expression<String>? recordJson,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (id != null) 'id': id,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (categoryId != null) 'category_id': categoryId,
      if (accountId != null) 'account_id': accountId,
      if (toAccountId != null) 'to_account_id': toAccountId,
      if (recordJson != null) 'record_json': recordJson,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalRecurringTasksCompanion copyWith({
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? id,
    Value<String?>? ledgerId,
    Value<String?>? categoryId,
    Value<String>? accountId,
    Value<String?>? toAccountId,
    Value<String>? recordJson,
    Value<int>? rowid,
  }) {
    return LocalRecurringTasksCompanion(
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      id: id ?? this.id,
      ledgerId: ledgerId ?? this.ledgerId,
      categoryId: categoryId ?? this.categoryId,
      accountId: accountId ?? this.accountId,
      toAccountId: toAccountId ?? this.toAccountId,
      recordJson: recordJson ?? this.recordJson,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (categoryId.present) {
      map['category_id'] = Variable<String>(categoryId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (toAccountId.present) {
      map['to_account_id'] = Variable<String>(toAccountId.value);
    }
    if (recordJson.present) {
      map['record_json'] = Variable<String>(recordJson.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalRecurringTasksCompanion(')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('id: $id, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('categoryId: $categoryId, ')
          ..write('accountId: $accountId, ')
          ..write('toAccountId: $toAccountId, ')
          ..write('recordJson: $recordJson, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalSavingPlansTable extends LocalSavingPlans
    with TableInfo<$LocalSavingPlansTable, LocalSavingPlan> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalSavingPlansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _iconMeta = const VerificationMeta('icon');
  @override
  late final GeneratedColumn<String> icon = GeneratedColumn<String>(
    'icon',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('compass'),
  );
  static const VerificationMeta _targetAmountCentMeta = const VerificationMeta(
    'targetAmountCent',
  );
  @override
  late final GeneratedColumn<int> targetAmountCent = GeneratedColumn<int>(
    'target_amount_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _startDateMeta = const VerificationMeta(
    'startDate',
  );
  @override
  late final GeneratedColumn<String> startDate = GeneratedColumn<String>(
    'start_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endDateMeta = const VerificationMeta(
    'endDate',
  );
  @override
  late final GeneratedColumn<String> endDate = GeneratedColumn<String>(
    'end_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('active'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    name,
    icon,
    targetAmountCent,
    accountId,
    startDate,
    endDate,
    status,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_saving_plans';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalSavingPlan> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('icon')) {
      context.handle(
        _iconMeta,
        icon.isAcceptableOrUnknown(data['icon']!, _iconMeta),
      );
    }
    if (data.containsKey('target_amount_cent')) {
      context.handle(
        _targetAmountCentMeta,
        targetAmountCent.isAcceptableOrUnknown(
          data['target_amount_cent']!,
          _targetAmountCentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetAmountCentMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    }
    if (data.containsKey('start_date')) {
      context.handle(
        _startDateMeta,
        startDate.isAcceptableOrUnknown(data['start_date']!, _startDateMeta),
      );
    } else if (isInserting) {
      context.missing(_startDateMeta);
    }
    if (data.containsKey('end_date')) {
      context.handle(
        _endDateMeta,
        endDate.isAcceptableOrUnknown(data['end_date']!, _endDateMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalSavingPlan map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalSavingPlan(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      icon: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon'],
      )!,
      targetAmountCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}target_amount_cent'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      ),
      startDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}start_date'],
      )!,
      endDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}end_date'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
    );
  }

  @override
  $LocalSavingPlansTable createAlias(String alias) {
    return $LocalSavingPlansTable(attachedDatabase, alias);
  }
}

class LocalSavingPlan extends DataClass implements Insertable<LocalSavingPlan> {
  final String id;
  final String instanceId;
  final String userId;
  final String name;
  final String icon;
  final int targetAmountCent;
  final String? accountId;
  final String startDate;
  final String? endDate;
  final String status;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;
  const LocalSavingPlan({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.name,
    required this.icon,
    required this.targetAmountCent,
    this.accountId,
    required this.startDate,
    this.endDate,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lastSeq,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['name'] = Variable<String>(name);
    map['icon'] = Variable<String>(icon);
    map['target_amount_cent'] = Variable<int>(targetAmountCent);
    if (!nullToAbsent || accountId != null) {
      map['account_id'] = Variable<String>(accountId);
    }
    map['start_date'] = Variable<String>(startDate);
    if (!nullToAbsent || endDate != null) {
      map['end_date'] = Variable<String>(endDate);
    }
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['last_seq'] = Variable<String>(lastSeq);
    return map;
  }

  LocalSavingPlansCompanion toCompanion(bool nullToAbsent) {
    return LocalSavingPlansCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      name: Value(name),
      icon: Value(icon),
      targetAmountCent: Value(targetAmountCent),
      accountId: accountId == null && nullToAbsent
          ? const Value.absent()
          : Value(accountId),
      startDate: Value(startDate),
      endDate: endDate == null && nullToAbsent
          ? const Value.absent()
          : Value(endDate),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lastSeq: Value(lastSeq),
    );
  }

  factory LocalSavingPlan.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalSavingPlan(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      name: serializer.fromJson<String>(json['name']),
      icon: serializer.fromJson<String>(json['icon']),
      targetAmountCent: serializer.fromJson<int>(json['targetAmountCent']),
      accountId: serializer.fromJson<String?>(json['accountId']),
      startDate: serializer.fromJson<String>(json['startDate']),
      endDate: serializer.fromJson<String?>(json['endDate']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'name': serializer.toJson<String>(name),
      'icon': serializer.toJson<String>(icon),
      'targetAmountCent': serializer.toJson<int>(targetAmountCent),
      'accountId': serializer.toJson<String?>(accountId),
      'startDate': serializer.toJson<String>(startDate),
      'endDate': serializer.toJson<String?>(endDate),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'lastSeq': serializer.toJson<String>(lastSeq),
    };
  }

  LocalSavingPlan copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? name,
    String? icon,
    int? targetAmountCent,
    Value<String?> accountId = const Value.absent(),
    String? startDate,
    Value<String?> endDate = const Value.absent(),
    String? status,
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? lastSeq,
  }) => LocalSavingPlan(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    targetAmountCent: targetAmountCent ?? this.targetAmountCent,
    accountId: accountId.present ? accountId.value : this.accountId,
    startDate: startDate ?? this.startDate,
    endDate: endDate.present ? endDate.value : this.endDate,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lastSeq: lastSeq ?? this.lastSeq,
  );
  LocalSavingPlan copyWithCompanion(LocalSavingPlansCompanion data) {
    return LocalSavingPlan(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      name: data.name.present ? data.name.value : this.name,
      icon: data.icon.present ? data.icon.value : this.icon,
      targetAmountCent: data.targetAmountCent.present
          ? data.targetAmountCent.value
          : this.targetAmountCent,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      startDate: data.startDate.present ? data.startDate.value : this.startDate,
      endDate: data.endDate.present ? data.endDate.value : this.endDate,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingPlan(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('targetAmountCent: $targetAmountCent, ')
          ..write('accountId: $accountId, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    instanceId,
    userId,
    name,
    icon,
    targetAmountCent,
    accountId,
    startDate,
    endDate,
    status,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalSavingPlan &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.name == this.name &&
          other.icon == this.icon &&
          other.targetAmountCent == this.targetAmountCent &&
          other.accountId == this.accountId &&
          other.startDate == this.startDate &&
          other.endDate == this.endDate &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lastSeq == this.lastSeq);
}

class LocalSavingPlansCompanion extends UpdateCompanion<LocalSavingPlan> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> name;
  final Value<String> icon;
  final Value<int> targetAmountCent;
  final Value<String?> accountId;
  final Value<String> startDate;
  final Value<String?> endDate;
  final Value<String> status;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> lastSeq;
  final Value<int> rowid;
  const LocalSavingPlansCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.name = const Value.absent(),
    this.icon = const Value.absent(),
    this.targetAmountCent = const Value.absent(),
    this.accountId = const Value.absent(),
    this.startDate = const Value.absent(),
    this.endDate = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalSavingPlansCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String name,
    this.icon = const Value.absent(),
    required int targetAmountCent,
    this.accountId = const Value.absent(),
    required String startDate,
    this.endDate = const Value.absent(),
    this.status = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       name = Value(name),
       targetAmountCent = Value(targetAmountCent),
       startDate = Value(startDate),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalSavingPlan> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? name,
    Expression<String>? icon,
    Expression<int>? targetAmountCent,
    Expression<String>? accountId,
    Expression<String>? startDate,
    Expression<String>? endDate,
    Expression<String>? status,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? lastSeq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (name != null) 'name': name,
      if (icon != null) 'icon': icon,
      if (targetAmountCent != null) 'target_amount_cent': targetAmountCent,
      if (accountId != null) 'account_id': accountId,
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalSavingPlansCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? name,
    Value<String>? icon,
    Value<int>? targetAmountCent,
    Value<String?>? accountId,
    Value<String>? startDate,
    Value<String?>? endDate,
    Value<String>? status,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? lastSeq,
    Value<int>? rowid,
  }) {
    return LocalSavingPlansCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      targetAmountCent: targetAmountCent ?? this.targetAmountCent,
      accountId: accountId ?? this.accountId,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lastSeq: lastSeq ?? this.lastSeq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (icon.present) {
      map['icon'] = Variable<String>(icon.value);
    }
    if (targetAmountCent.present) {
      map['target_amount_cent'] = Variable<int>(targetAmountCent.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (startDate.present) {
      map['start_date'] = Variable<String>(startDate.value);
    }
    if (endDate.present) {
      map['end_date'] = Variable<String>(endDate.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalSavingPlansCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('name: $name, ')
          ..write('icon: $icon, ')
          ..write('targetAmountCent: $targetAmountCent, ')
          ..write('accountId: $accountId, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalAccountAdjustmentsTable extends LocalAccountAdjustments
    with TableInfo<$LocalAccountAdjustmentsTable, LocalAccountAdjustment> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalAccountAdjustmentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deltaCentMeta = const VerificationMeta(
    'deltaCent',
  );
  @override
  late final GeneratedColumn<int> deltaCent = GeneratedColumn<int>(
    'delta_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetBalanceCentMeta = const VerificationMeta(
    'targetBalanceCent',
  );
  @override
  late final GeneratedColumn<int> targetBalanceCent = GeneratedColumn<int>(
    'target_balance_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _effectiveDateMeta = const VerificationMeta(
    'effectiveDate',
  );
  @override
  late final GeneratedColumn<String> effectiveDate = GeneratedColumn<String>(
    'effective_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _baselineAccountVersionMeta =
      const VerificationMeta('baselineAccountVersion');
  @override
  late final GeneratedColumn<String> baselineAccountVersion =
      GeneratedColumn<String>(
        'baseline_account_version',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('1'),
      );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    accountId,
    deltaCent,
    targetBalanceCent,
    effectiveDate,
    reason,
    baselineAccountVersion,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_account_adjustments';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalAccountAdjustment> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('delta_cent')) {
      context.handle(
        _deltaCentMeta,
        deltaCent.isAcceptableOrUnknown(data['delta_cent']!, _deltaCentMeta),
      );
    } else if (isInserting) {
      context.missing(_deltaCentMeta);
    }
    if (data.containsKey('target_balance_cent')) {
      context.handle(
        _targetBalanceCentMeta,
        targetBalanceCent.isAcceptableOrUnknown(
          data['target_balance_cent']!,
          _targetBalanceCentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetBalanceCentMeta);
    }
    if (data.containsKey('effective_date')) {
      context.handle(
        _effectiveDateMeta,
        effectiveDate.isAcceptableOrUnknown(
          data['effective_date']!,
          _effectiveDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_effectiveDateMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    }
    if (data.containsKey('baseline_account_version')) {
      context.handle(
        _baselineAccountVersionMeta,
        baselineAccountVersion.isAcceptableOrUnknown(
          data['baseline_account_version']!,
          _baselineAccountVersionMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalAccountAdjustment map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalAccountAdjustment(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      deltaCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delta_cent'],
      )!,
      targetBalanceCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}target_balance_cent'],
      )!,
      effectiveDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}effective_date'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      ),
      baselineAccountVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}baseline_account_version'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
    );
  }

  @override
  $LocalAccountAdjustmentsTable createAlias(String alias) {
    return $LocalAccountAdjustmentsTable(attachedDatabase, alias);
  }
}

class LocalAccountAdjustment extends DataClass
    implements Insertable<LocalAccountAdjustment> {
  final String id;
  final String instanceId;
  final String userId;
  final String accountId;
  final int deltaCent;
  final int targetBalanceCent;
  final String effectiveDate;
  final String? reason;
  final String baselineAccountVersion;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;
  const LocalAccountAdjustment({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.accountId,
    required this.deltaCent,
    required this.targetBalanceCent,
    required this.effectiveDate,
    this.reason,
    required this.baselineAccountVersion,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lastSeq,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['account_id'] = Variable<String>(accountId);
    map['delta_cent'] = Variable<int>(deltaCent);
    map['target_balance_cent'] = Variable<int>(targetBalanceCent);
    map['effective_date'] = Variable<String>(effectiveDate);
    if (!nullToAbsent || reason != null) {
      map['reason'] = Variable<String>(reason);
    }
    map['baseline_account_version'] = Variable<String>(baselineAccountVersion);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['last_seq'] = Variable<String>(lastSeq);
    return map;
  }

  LocalAccountAdjustmentsCompanion toCompanion(bool nullToAbsent) {
    return LocalAccountAdjustmentsCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      accountId: Value(accountId),
      deltaCent: Value(deltaCent),
      targetBalanceCent: Value(targetBalanceCent),
      effectiveDate: Value(effectiveDate),
      reason: reason == null && nullToAbsent
          ? const Value.absent()
          : Value(reason),
      baselineAccountVersion: Value(baselineAccountVersion),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lastSeq: Value(lastSeq),
    );
  }

  factory LocalAccountAdjustment.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalAccountAdjustment(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      deltaCent: serializer.fromJson<int>(json['deltaCent']),
      targetBalanceCent: serializer.fromJson<int>(json['targetBalanceCent']),
      effectiveDate: serializer.fromJson<String>(json['effectiveDate']),
      reason: serializer.fromJson<String?>(json['reason']),
      baselineAccountVersion: serializer.fromJson<String>(
        json['baselineAccountVersion'],
      ),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'accountId': serializer.toJson<String>(accountId),
      'deltaCent': serializer.toJson<int>(deltaCent),
      'targetBalanceCent': serializer.toJson<int>(targetBalanceCent),
      'effectiveDate': serializer.toJson<String>(effectiveDate),
      'reason': serializer.toJson<String?>(reason),
      'baselineAccountVersion': serializer.toJson<String>(
        baselineAccountVersion,
      ),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'lastSeq': serializer.toJson<String>(lastSeq),
    };
  }

  LocalAccountAdjustment copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? accountId,
    int? deltaCent,
    int? targetBalanceCent,
    String? effectiveDate,
    Value<String?> reason = const Value.absent(),
    String? baselineAccountVersion,
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? lastSeq,
  }) => LocalAccountAdjustment(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    accountId: accountId ?? this.accountId,
    deltaCent: deltaCent ?? this.deltaCent,
    targetBalanceCent: targetBalanceCent ?? this.targetBalanceCent,
    effectiveDate: effectiveDate ?? this.effectiveDate,
    reason: reason.present ? reason.value : this.reason,
    baselineAccountVersion:
        baselineAccountVersion ?? this.baselineAccountVersion,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lastSeq: lastSeq ?? this.lastSeq,
  );
  LocalAccountAdjustment copyWithCompanion(
    LocalAccountAdjustmentsCompanion data,
  ) {
    return LocalAccountAdjustment(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      deltaCent: data.deltaCent.present ? data.deltaCent.value : this.deltaCent,
      targetBalanceCent: data.targetBalanceCent.present
          ? data.targetBalanceCent.value
          : this.targetBalanceCent,
      effectiveDate: data.effectiveDate.present
          ? data.effectiveDate.value
          : this.effectiveDate,
      reason: data.reason.present ? data.reason.value : this.reason,
      baselineAccountVersion: data.baselineAccountVersion.present
          ? data.baselineAccountVersion.value
          : this.baselineAccountVersion,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccountAdjustment(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('accountId: $accountId, ')
          ..write('deltaCent: $deltaCent, ')
          ..write('targetBalanceCent: $targetBalanceCent, ')
          ..write('effectiveDate: $effectiveDate, ')
          ..write('reason: $reason, ')
          ..write('baselineAccountVersion: $baselineAccountVersion, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    instanceId,
    userId,
    accountId,
    deltaCent,
    targetBalanceCent,
    effectiveDate,
    reason,
    baselineAccountVersion,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalAccountAdjustment &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.accountId == this.accountId &&
          other.deltaCent == this.deltaCent &&
          other.targetBalanceCent == this.targetBalanceCent &&
          other.effectiveDate == this.effectiveDate &&
          other.reason == this.reason &&
          other.baselineAccountVersion == this.baselineAccountVersion &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lastSeq == this.lastSeq);
}

class LocalAccountAdjustmentsCompanion
    extends UpdateCompanion<LocalAccountAdjustment> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> accountId;
  final Value<int> deltaCent;
  final Value<int> targetBalanceCent;
  final Value<String> effectiveDate;
  final Value<String?> reason;
  final Value<String> baselineAccountVersion;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> lastSeq;
  final Value<int> rowid;
  const LocalAccountAdjustmentsCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.deltaCent = const Value.absent(),
    this.targetBalanceCent = const Value.absent(),
    this.effectiveDate = const Value.absent(),
    this.reason = const Value.absent(),
    this.baselineAccountVersion = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalAccountAdjustmentsCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String accountId,
    required int deltaCent,
    required int targetBalanceCent,
    required String effectiveDate,
    this.reason = const Value.absent(),
    this.baselineAccountVersion = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       accountId = Value(accountId),
       deltaCent = Value(deltaCent),
       targetBalanceCent = Value(targetBalanceCent),
       effectiveDate = Value(effectiveDate),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalAccountAdjustment> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? accountId,
    Expression<int>? deltaCent,
    Expression<int>? targetBalanceCent,
    Expression<String>? effectiveDate,
    Expression<String>? reason,
    Expression<String>? baselineAccountVersion,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? lastSeq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (accountId != null) 'account_id': accountId,
      if (deltaCent != null) 'delta_cent': deltaCent,
      if (targetBalanceCent != null) 'target_balance_cent': targetBalanceCent,
      if (effectiveDate != null) 'effective_date': effectiveDate,
      if (reason != null) 'reason': reason,
      if (baselineAccountVersion != null)
        'baseline_account_version': baselineAccountVersion,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalAccountAdjustmentsCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? accountId,
    Value<int>? deltaCent,
    Value<int>? targetBalanceCent,
    Value<String>? effectiveDate,
    Value<String?>? reason,
    Value<String>? baselineAccountVersion,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? lastSeq,
    Value<int>? rowid,
  }) {
    return LocalAccountAdjustmentsCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      accountId: accountId ?? this.accountId,
      deltaCent: deltaCent ?? this.deltaCent,
      targetBalanceCent: targetBalanceCent ?? this.targetBalanceCent,
      effectiveDate: effectiveDate ?? this.effectiveDate,
      reason: reason ?? this.reason,
      baselineAccountVersion:
          baselineAccountVersion ?? this.baselineAccountVersion,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lastSeq: lastSeq ?? this.lastSeq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (deltaCent.present) {
      map['delta_cent'] = Variable<int>(deltaCent.value);
    }
    if (targetBalanceCent.present) {
      map['target_balance_cent'] = Variable<int>(targetBalanceCent.value);
    }
    if (effectiveDate.present) {
      map['effective_date'] = Variable<String>(effectiveDate.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (baselineAccountVersion.present) {
      map['baseline_account_version'] = Variable<String>(
        baselineAccountVersion.value,
      );
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccountAdjustmentsCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('accountId: $accountId, ')
          ..write('deltaCent: $deltaCent, ')
          ..write('targetBalanceCent: $targetBalanceCent, ')
          ..write('effectiveDate: $effectiveDate, ')
          ..write('reason: $reason, ')
          ..write('baselineAccountVersion: $baselineAccountVersion, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LocalAccountValuationsTable extends LocalAccountValuations
    with TableInfo<$LocalAccountValuationsTable, LocalAccountValuation> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LocalAccountValuationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accountIdMeta = const VerificationMeta(
    'accountId',
  );
  @override
  late final GeneratedColumn<String> accountId = GeneratedColumn<String>(
    'account_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deltaCentMeta = const VerificationMeta(
    'deltaCent',
  );
  @override
  late final GeneratedColumn<int> deltaCent = GeneratedColumn<int>(
    'delta_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetBalanceCentMeta = const VerificationMeta(
    'targetBalanceCent',
  );
  @override
  late final GeneratedColumn<int> targetBalanceCent = GeneratedColumn<int>(
    'target_balance_cent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _effectiveDateMeta = const VerificationMeta(
    'effectiveDate',
  );
  @override
  late final GeneratedColumn<String> effectiveDate = GeneratedColumn<String>(
    'effective_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _reasonMeta = const VerificationMeta('reason');
  @override
  late final GeneratedColumn<String> reason = GeneratedColumn<String>(
    'reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<String> deletedAt = GeneratedColumn<String>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastSeqMeta = const VerificationMeta(
    'lastSeq',
  );
  @override
  late final GeneratedColumn<String> lastSeq = GeneratedColumn<String>(
    'last_seq',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('0'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    instanceId,
    userId,
    accountId,
    deltaCent,
    targetBalanceCent,
    effectiveDate,
    reason,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'local_account_valuations';
  @override
  VerificationContext validateIntegrity(
    Insertable<LocalAccountValuation> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('account_id')) {
      context.handle(
        _accountIdMeta,
        accountId.isAcceptableOrUnknown(data['account_id']!, _accountIdMeta),
      );
    } else if (isInserting) {
      context.missing(_accountIdMeta);
    }
    if (data.containsKey('delta_cent')) {
      context.handle(
        _deltaCentMeta,
        deltaCent.isAcceptableOrUnknown(data['delta_cent']!, _deltaCentMeta),
      );
    } else if (isInserting) {
      context.missing(_deltaCentMeta);
    }
    if (data.containsKey('target_balance_cent')) {
      context.handle(
        _targetBalanceCentMeta,
        targetBalanceCent.isAcceptableOrUnknown(
          data['target_balance_cent']!,
          _targetBalanceCentMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetBalanceCentMeta);
    }
    if (data.containsKey('effective_date')) {
      context.handle(
        _effectiveDateMeta,
        effectiveDate.isAcceptableOrUnknown(
          data['effective_date']!,
          _effectiveDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_effectiveDateMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('last_seq')) {
      context.handle(
        _lastSeqMeta,
        lastSeq.isAcceptableOrUnknown(data['last_seq']!, _lastSeqMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {instanceId, userId, id};
  @override
  LocalAccountValuation map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LocalAccountValuation(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      accountId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_id'],
      )!,
      deltaCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}delta_cent'],
      )!,
      targetBalanceCent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}target_balance_cent'],
      )!,
      effectiveDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}effective_date'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
      lastSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_seq'],
      )!,
    );
  }

  @override
  $LocalAccountValuationsTable createAlias(String alias) {
    return $LocalAccountValuationsTable(attachedDatabase, alias);
  }
}

class LocalAccountValuation extends DataClass
    implements Insertable<LocalAccountValuation> {
  final String id;
  final String instanceId;
  final String userId;
  final String accountId;
  final int deltaCent;
  final int targetBalanceCent;
  final String effectiveDate;
  final String? reason;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String lastSeq;
  const LocalAccountValuation({
    required this.id,
    required this.instanceId,
    required this.userId,
    required this.accountId,
    required this.deltaCent,
    required this.targetBalanceCent,
    required this.effectiveDate,
    this.reason,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lastSeq,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['account_id'] = Variable<String>(accountId);
    map['delta_cent'] = Variable<int>(deltaCent);
    map['target_balance_cent'] = Variable<int>(targetBalanceCent);
    map['effective_date'] = Variable<String>(effectiveDate);
    if (!nullToAbsent || reason != null) {
      map['reason'] = Variable<String>(reason);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['last_seq'] = Variable<String>(lastSeq);
    return map;
  }

  LocalAccountValuationsCompanion toCompanion(bool nullToAbsent) {
    return LocalAccountValuationsCompanion(
      id: Value(id),
      instanceId: Value(instanceId),
      userId: Value(userId),
      accountId: Value(accountId),
      deltaCent: Value(deltaCent),
      targetBalanceCent: Value(targetBalanceCent),
      effectiveDate: Value(effectiveDate),
      reason: reason == null && nullToAbsent
          ? const Value.absent()
          : Value(reason),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lastSeq: Value(lastSeq),
    );
  }

  factory LocalAccountValuation.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LocalAccountValuation(
      id: serializer.fromJson<String>(json['id']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      accountId: serializer.fromJson<String>(json['accountId']),
      deltaCent: serializer.fromJson<int>(json['deltaCent']),
      targetBalanceCent: serializer.fromJson<int>(json['targetBalanceCent']),
      effectiveDate: serializer.fromJson<String>(json['effectiveDate']),
      reason: serializer.fromJson<String?>(json['reason']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      lastSeq: serializer.fromJson<String>(json['lastSeq']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'accountId': serializer.toJson<String>(accountId),
      'deltaCent': serializer.toJson<int>(deltaCent),
      'targetBalanceCent': serializer.toJson<int>(targetBalanceCent),
      'effectiveDate': serializer.toJson<String>(effectiveDate),
      'reason': serializer.toJson<String?>(reason),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'lastSeq': serializer.toJson<String>(lastSeq),
    };
  }

  LocalAccountValuation copyWith({
    String? id,
    String? instanceId,
    String? userId,
    String? accountId,
    int? deltaCent,
    int? targetBalanceCent,
    String? effectiveDate,
    Value<String?> reason = const Value.absent(),
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? lastSeq,
  }) => LocalAccountValuation(
    id: id ?? this.id,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    accountId: accountId ?? this.accountId,
    deltaCent: deltaCent ?? this.deltaCent,
    targetBalanceCent: targetBalanceCent ?? this.targetBalanceCent,
    effectiveDate: effectiveDate ?? this.effectiveDate,
    reason: reason.present ? reason.value : this.reason,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lastSeq: lastSeq ?? this.lastSeq,
  );
  LocalAccountValuation copyWithCompanion(
    LocalAccountValuationsCompanion data,
  ) {
    return LocalAccountValuation(
      id: data.id.present ? data.id.value : this.id,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      accountId: data.accountId.present ? data.accountId.value : this.accountId,
      deltaCent: data.deltaCent.present ? data.deltaCent.value : this.deltaCent,
      targetBalanceCent: data.targetBalanceCent.present
          ? data.targetBalanceCent.value
          : this.targetBalanceCent,
      effectiveDate: data.effectiveDate.present
          ? data.effectiveDate.value
          : this.effectiveDate,
      reason: data.reason.present ? data.reason.value : this.reason,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lastSeq: data.lastSeq.present ? data.lastSeq.value : this.lastSeq,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccountValuation(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('accountId: $accountId, ')
          ..write('deltaCent: $deltaCent, ')
          ..write('targetBalanceCent: $targetBalanceCent, ')
          ..write('effectiveDate: $effectiveDate, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    instanceId,
    userId,
    accountId,
    deltaCent,
    targetBalanceCent,
    effectiveDate,
    reason,
    createdAt,
    updatedAt,
    deletedAt,
    lastSeq,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LocalAccountValuation &&
          other.id == this.id &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.accountId == this.accountId &&
          other.deltaCent == this.deltaCent &&
          other.targetBalanceCent == this.targetBalanceCent &&
          other.effectiveDate == this.effectiveDate &&
          other.reason == this.reason &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lastSeq == this.lastSeq);
}

class LocalAccountValuationsCompanion
    extends UpdateCompanion<LocalAccountValuation> {
  final Value<String> id;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> accountId;
  final Value<int> deltaCent;
  final Value<int> targetBalanceCent;
  final Value<String> effectiveDate;
  final Value<String?> reason;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> lastSeq;
  final Value<int> rowid;
  const LocalAccountValuationsCompanion({
    this.id = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.accountId = const Value.absent(),
    this.deltaCent = const Value.absent(),
    this.targetBalanceCent = const Value.absent(),
    this.effectiveDate = const Value.absent(),
    this.reason = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LocalAccountValuationsCompanion.insert({
    required String id,
    required String instanceId,
    required String userId,
    required String accountId,
    required int deltaCent,
    required int targetBalanceCent,
    required String effectiveDate,
    this.reason = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.lastSeq = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       instanceId = Value(instanceId),
       userId = Value(userId),
       accountId = Value(accountId),
       deltaCent = Value(deltaCent),
       targetBalanceCent = Value(targetBalanceCent),
       effectiveDate = Value(effectiveDate),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<LocalAccountValuation> custom({
    Expression<String>? id,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? accountId,
    Expression<int>? deltaCent,
    Expression<int>? targetBalanceCent,
    Expression<String>? effectiveDate,
    Expression<String>? reason,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? lastSeq,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (accountId != null) 'account_id': accountId,
      if (deltaCent != null) 'delta_cent': deltaCent,
      if (targetBalanceCent != null) 'target_balance_cent': targetBalanceCent,
      if (effectiveDate != null) 'effective_date': effectiveDate,
      if (reason != null) 'reason': reason,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lastSeq != null) 'last_seq': lastSeq,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LocalAccountValuationsCompanion copyWith({
    Value<String>? id,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? accountId,
    Value<int>? deltaCent,
    Value<int>? targetBalanceCent,
    Value<String>? effectiveDate,
    Value<String?>? reason,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? lastSeq,
    Value<int>? rowid,
  }) {
    return LocalAccountValuationsCompanion(
      id: id ?? this.id,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      accountId: accountId ?? this.accountId,
      deltaCent: deltaCent ?? this.deltaCent,
      targetBalanceCent: targetBalanceCent ?? this.targetBalanceCent,
      effectiveDate: effectiveDate ?? this.effectiveDate,
      reason: reason ?? this.reason,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lastSeq: lastSeq ?? this.lastSeq,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (accountId.present) {
      map['account_id'] = Variable<String>(accountId.value);
    }
    if (deltaCent.present) {
      map['delta_cent'] = Variable<int>(deltaCent.value);
    }
    if (targetBalanceCent.present) {
      map['target_balance_cent'] = Variable<int>(targetBalanceCent.value);
    }
    if (effectiveDate.present) {
      map['effective_date'] = Variable<String>(effectiveDate.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<String>(deletedAt.value);
    }
    if (lastSeq.present) {
      map['last_seq'] = Variable<String>(lastSeq.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LocalAccountValuationsCompanion(')
          ..write('id: $id, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('accountId: $accountId, ')
          ..write('deltaCent: $deltaCent, ')
          ..write('targetBalanceCent: $targetBalanceCent, ')
          ..write('effectiveDate: $effectiveDate, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lastSeq: $lastSeq, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $OutboxMutationsTable extends OutboxMutations
    with TableInfo<$OutboxMutationsTable, OutboxMutation> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $OutboxMutationsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _mutationIdMeta = const VerificationMeta(
    'mutationId',
  );
  @override
  late final GeneratedColumn<String> mutationId = GeneratedColumn<String>(
    'mutation_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operationMeta = const VerificationMeta(
    'operation',
  );
  @override
  late final GeneratedColumn<String> operation = GeneratedColumn<String>(
    'operation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dependsOnJsonMeta = const VerificationMeta(
    'dependsOnJson',
  );
  @override
  late final GeneratedColumn<String> dependsOnJson = GeneratedColumn<String>(
    'depends_on_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('[]'),
  );
  static const VerificationMeta _payloadJsonMeta = const VerificationMeta(
    'payloadJson',
  );
  @override
  late final GeneratedColumn<String> payloadJson = GeneratedColumn<String>(
    'payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _payloadHashMeta = const VerificationMeta(
    'payloadHash',
  );
  @override
  late final GeneratedColumn<String> payloadHash = GeneratedColumn<String>(
    'payload_hash',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _membershipEpochMeta = const VerificationMeta(
    'membershipEpoch',
  );
  @override
  late final GeneratedColumn<String> membershipEpoch = GeneratedColumn<String>(
    'membership_epoch',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _contentEpochMeta = const VerificationMeta(
    'contentEpoch',
  );
  @override
  late final GeneratedColumn<String> contentEpoch = GeneratedColumn<String>(
    'content_epoch',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _baseSeqMeta = const VerificationMeta(
    'baseSeq',
  );
  @override
  late final GeneratedColumn<String> baseSeq = GeneratedColumn<String>(
    'base_seq',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _retryCountMeta = const VerificationMeta(
    'retryCount',
  );
  @override
  late final GeneratedColumn<int> retryCount = GeneratedColumn<int>(
    'retry_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorCodeMeta = const VerificationMeta(
    'lastErrorCode',
  );
  @override
  late final GeneratedColumn<String> lastErrorCode = GeneratedColumn<String>(
    'last_error_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    mutationId,
    instanceId,
    userId,
    scope,
    entityType,
    operation,
    entityId,
    ledgerId,
    dependsOnJson,
    payloadJson,
    payloadHash,
    membershipEpoch,
    contentEpoch,
    baseSeq,
    retryCount,
    lastErrorCode,
    status,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'outbox_mutations';
  @override
  VerificationContext validateIntegrity(
    Insertable<OutboxMutation> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('mutation_id')) {
      context.handle(
        _mutationIdMeta,
        mutationId.isAcceptableOrUnknown(data['mutation_id']!, _mutationIdMeta),
      );
    } else if (isInserting) {
      context.missing(_mutationIdMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('operation')) {
      context.handle(
        _operationMeta,
        operation.isAcceptableOrUnknown(data['operation']!, _operationMeta),
      );
    } else if (isInserting) {
      context.missing(_operationMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    }
    if (data.containsKey('depends_on_json')) {
      context.handle(
        _dependsOnJsonMeta,
        dependsOnJson.isAcceptableOrUnknown(
          data['depends_on_json']!,
          _dependsOnJsonMeta,
        ),
      );
    }
    if (data.containsKey('payload_json')) {
      context.handle(
        _payloadJsonMeta,
        payloadJson.isAcceptableOrUnknown(
          data['payload_json']!,
          _payloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_payloadJsonMeta);
    }
    if (data.containsKey('payload_hash')) {
      context.handle(
        _payloadHashMeta,
        payloadHash.isAcceptableOrUnknown(
          data['payload_hash']!,
          _payloadHashMeta,
        ),
      );
    }
    if (data.containsKey('membership_epoch')) {
      context.handle(
        _membershipEpochMeta,
        membershipEpoch.isAcceptableOrUnknown(
          data['membership_epoch']!,
          _membershipEpochMeta,
        ),
      );
    }
    if (data.containsKey('content_epoch')) {
      context.handle(
        _contentEpochMeta,
        contentEpoch.isAcceptableOrUnknown(
          data['content_epoch']!,
          _contentEpochMeta,
        ),
      );
    }
    if (data.containsKey('base_seq')) {
      context.handle(
        _baseSeqMeta,
        baseSeq.isAcceptableOrUnknown(data['base_seq']!, _baseSeqMeta),
      );
    }
    if (data.containsKey('retry_count')) {
      context.handle(
        _retryCountMeta,
        retryCount.isAcceptableOrUnknown(data['retry_count']!, _retryCountMeta),
      );
    }
    if (data.containsKey('last_error_code')) {
      context.handle(
        _lastErrorCodeMeta,
        lastErrorCode.isAcceptableOrUnknown(
          data['last_error_code']!,
          _lastErrorCodeMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {mutationId};
  @override
  OutboxMutation map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return OutboxMutation(
      mutationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mutation_id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      operation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      ),
      dependsOnJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}depends_on_json'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      payloadHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_hash'],
      )!,
      membershipEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}membership_epoch'],
      ),
      contentEpoch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_epoch'],
      ),
      baseSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}base_seq'],
      ),
      retryCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retry_count'],
      )!,
      lastErrorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error_code'],
      ),
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $OutboxMutationsTable createAlias(String alias) {
    return $OutboxMutationsTable(attachedDatabase, alias);
  }
}

class OutboxMutation extends DataClass implements Insertable<OutboxMutation> {
  final String mutationId;
  final String instanceId;
  final String userId;
  final String scope;
  final String entityType;
  final String operation;
  final String entityId;
  final String? ledgerId;
  final String dependsOnJson;
  final String payloadJson;
  final String payloadHash;
  final String? membershipEpoch;
  final String? contentEpoch;
  final String? baseSeq;
  final int retryCount;
  final String? lastErrorCode;
  final String status;
  final String createdAt;
  final String updatedAt;
  const OutboxMutation({
    required this.mutationId,
    required this.instanceId,
    required this.userId,
    required this.scope,
    required this.entityType,
    required this.operation,
    required this.entityId,
    this.ledgerId,
    required this.dependsOnJson,
    required this.payloadJson,
    required this.payloadHash,
    this.membershipEpoch,
    this.contentEpoch,
    this.baseSeq,
    required this.retryCount,
    this.lastErrorCode,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['mutation_id'] = Variable<String>(mutationId);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    map['scope'] = Variable<String>(scope);
    map['entity_type'] = Variable<String>(entityType);
    map['operation'] = Variable<String>(operation);
    map['entity_id'] = Variable<String>(entityId);
    if (!nullToAbsent || ledgerId != null) {
      map['ledger_id'] = Variable<String>(ledgerId);
    }
    map['depends_on_json'] = Variable<String>(dependsOnJson);
    map['payload_json'] = Variable<String>(payloadJson);
    map['payload_hash'] = Variable<String>(payloadHash);
    if (!nullToAbsent || membershipEpoch != null) {
      map['membership_epoch'] = Variable<String>(membershipEpoch);
    }
    if (!nullToAbsent || contentEpoch != null) {
      map['content_epoch'] = Variable<String>(contentEpoch);
    }
    if (!nullToAbsent || baseSeq != null) {
      map['base_seq'] = Variable<String>(baseSeq);
    }
    map['retry_count'] = Variable<int>(retryCount);
    if (!nullToAbsent || lastErrorCode != null) {
      map['last_error_code'] = Variable<String>(lastErrorCode);
    }
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  OutboxMutationsCompanion toCompanion(bool nullToAbsent) {
    return OutboxMutationsCompanion(
      mutationId: Value(mutationId),
      instanceId: Value(instanceId),
      userId: Value(userId),
      scope: Value(scope),
      entityType: Value(entityType),
      operation: Value(operation),
      entityId: Value(entityId),
      ledgerId: ledgerId == null && nullToAbsent
          ? const Value.absent()
          : Value(ledgerId),
      dependsOnJson: Value(dependsOnJson),
      payloadJson: Value(payloadJson),
      payloadHash: Value(payloadHash),
      membershipEpoch: membershipEpoch == null && nullToAbsent
          ? const Value.absent()
          : Value(membershipEpoch),
      contentEpoch: contentEpoch == null && nullToAbsent
          ? const Value.absent()
          : Value(contentEpoch),
      baseSeq: baseSeq == null && nullToAbsent
          ? const Value.absent()
          : Value(baseSeq),
      retryCount: Value(retryCount),
      lastErrorCode: lastErrorCode == null && nullToAbsent
          ? const Value.absent()
          : Value(lastErrorCode),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory OutboxMutation.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return OutboxMutation(
      mutationId: serializer.fromJson<String>(json['mutationId']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      scope: serializer.fromJson<String>(json['scope']),
      entityType: serializer.fromJson<String>(json['entityType']),
      operation: serializer.fromJson<String>(json['operation']),
      entityId: serializer.fromJson<String>(json['entityId']),
      ledgerId: serializer.fromJson<String?>(json['ledgerId']),
      dependsOnJson: serializer.fromJson<String>(json['dependsOnJson']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      payloadHash: serializer.fromJson<String>(json['payloadHash']),
      membershipEpoch: serializer.fromJson<String?>(json['membershipEpoch']),
      contentEpoch: serializer.fromJson<String?>(json['contentEpoch']),
      baseSeq: serializer.fromJson<String?>(json['baseSeq']),
      retryCount: serializer.fromJson<int>(json['retryCount']),
      lastErrorCode: serializer.fromJson<String?>(json['lastErrorCode']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'mutationId': serializer.toJson<String>(mutationId),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'scope': serializer.toJson<String>(scope),
      'entityType': serializer.toJson<String>(entityType),
      'operation': serializer.toJson<String>(operation),
      'entityId': serializer.toJson<String>(entityId),
      'ledgerId': serializer.toJson<String?>(ledgerId),
      'dependsOnJson': serializer.toJson<String>(dependsOnJson),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'payloadHash': serializer.toJson<String>(payloadHash),
      'membershipEpoch': serializer.toJson<String?>(membershipEpoch),
      'contentEpoch': serializer.toJson<String?>(contentEpoch),
      'baseSeq': serializer.toJson<String?>(baseSeq),
      'retryCount': serializer.toJson<int>(retryCount),
      'lastErrorCode': serializer.toJson<String?>(lastErrorCode),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  OutboxMutation copyWith({
    String? mutationId,
    String? instanceId,
    String? userId,
    String? scope,
    String? entityType,
    String? operation,
    String? entityId,
    Value<String?> ledgerId = const Value.absent(),
    String? dependsOnJson,
    String? payloadJson,
    String? payloadHash,
    Value<String?> membershipEpoch = const Value.absent(),
    Value<String?> contentEpoch = const Value.absent(),
    Value<String?> baseSeq = const Value.absent(),
    int? retryCount,
    Value<String?> lastErrorCode = const Value.absent(),
    String? status,
    String? createdAt,
    String? updatedAt,
  }) => OutboxMutation(
    mutationId: mutationId ?? this.mutationId,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    scope: scope ?? this.scope,
    entityType: entityType ?? this.entityType,
    operation: operation ?? this.operation,
    entityId: entityId ?? this.entityId,
    ledgerId: ledgerId.present ? ledgerId.value : this.ledgerId,
    dependsOnJson: dependsOnJson ?? this.dependsOnJson,
    payloadJson: payloadJson ?? this.payloadJson,
    payloadHash: payloadHash ?? this.payloadHash,
    membershipEpoch: membershipEpoch.present
        ? membershipEpoch.value
        : this.membershipEpoch,
    contentEpoch: contentEpoch.present ? contentEpoch.value : this.contentEpoch,
    baseSeq: baseSeq.present ? baseSeq.value : this.baseSeq,
    retryCount: retryCount ?? this.retryCount,
    lastErrorCode: lastErrorCode.present
        ? lastErrorCode.value
        : this.lastErrorCode,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  OutboxMutation copyWithCompanion(OutboxMutationsCompanion data) {
    return OutboxMutation(
      mutationId: data.mutationId.present
          ? data.mutationId.value
          : this.mutationId,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      scope: data.scope.present ? data.scope.value : this.scope,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      operation: data.operation.present ? data.operation.value : this.operation,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      dependsOnJson: data.dependsOnJson.present
          ? data.dependsOnJson.value
          : this.dependsOnJson,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      payloadHash: data.payloadHash.present
          ? data.payloadHash.value
          : this.payloadHash,
      membershipEpoch: data.membershipEpoch.present
          ? data.membershipEpoch.value
          : this.membershipEpoch,
      contentEpoch: data.contentEpoch.present
          ? data.contentEpoch.value
          : this.contentEpoch,
      baseSeq: data.baseSeq.present ? data.baseSeq.value : this.baseSeq,
      retryCount: data.retryCount.present
          ? data.retryCount.value
          : this.retryCount,
      lastErrorCode: data.lastErrorCode.present
          ? data.lastErrorCode.value
          : this.lastErrorCode,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('OutboxMutation(')
          ..write('mutationId: $mutationId, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('scope: $scope, ')
          ..write('entityType: $entityType, ')
          ..write('operation: $operation, ')
          ..write('entityId: $entityId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('dependsOnJson: $dependsOnJson, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('membershipEpoch: $membershipEpoch, ')
          ..write('contentEpoch: $contentEpoch, ')
          ..write('baseSeq: $baseSeq, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    mutationId,
    instanceId,
    userId,
    scope,
    entityType,
    operation,
    entityId,
    ledgerId,
    dependsOnJson,
    payloadJson,
    payloadHash,
    membershipEpoch,
    contentEpoch,
    baseSeq,
    retryCount,
    lastErrorCode,
    status,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxMutation &&
          other.mutationId == this.mutationId &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.scope == this.scope &&
          other.entityType == this.entityType &&
          other.operation == this.operation &&
          other.entityId == this.entityId &&
          other.ledgerId == this.ledgerId &&
          other.dependsOnJson == this.dependsOnJson &&
          other.payloadJson == this.payloadJson &&
          other.payloadHash == this.payloadHash &&
          other.membershipEpoch == this.membershipEpoch &&
          other.contentEpoch == this.contentEpoch &&
          other.baseSeq == this.baseSeq &&
          other.retryCount == this.retryCount &&
          other.lastErrorCode == this.lastErrorCode &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class OutboxMutationsCompanion extends UpdateCompanion<OutboxMutation> {
  final Value<String> mutationId;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String> scope;
  final Value<String> entityType;
  final Value<String> operation;
  final Value<String> entityId;
  final Value<String?> ledgerId;
  final Value<String> dependsOnJson;
  final Value<String> payloadJson;
  final Value<String> payloadHash;
  final Value<String?> membershipEpoch;
  final Value<String?> contentEpoch;
  final Value<String?> baseSeq;
  final Value<int> retryCount;
  final Value<String?> lastErrorCode;
  final Value<String> status;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const OutboxMutationsCompanion({
    this.mutationId = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.scope = const Value.absent(),
    this.entityType = const Value.absent(),
    this.operation = const Value.absent(),
    this.entityId = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.dependsOnJson = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.payloadHash = const Value.absent(),
    this.membershipEpoch = const Value.absent(),
    this.contentEpoch = const Value.absent(),
    this.baseSeq = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  OutboxMutationsCompanion.insert({
    required String mutationId,
    required String instanceId,
    required String userId,
    required String scope,
    required String entityType,
    required String operation,
    required String entityId,
    this.ledgerId = const Value.absent(),
    this.dependsOnJson = const Value.absent(),
    required String payloadJson,
    this.payloadHash = const Value.absent(),
    this.membershipEpoch = const Value.absent(),
    this.contentEpoch = const Value.absent(),
    this.baseSeq = const Value.absent(),
    this.retryCount = const Value.absent(),
    this.lastErrorCode = const Value.absent(),
    this.status = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : mutationId = Value(mutationId),
       instanceId = Value(instanceId),
       userId = Value(userId),
       scope = Value(scope),
       entityType = Value(entityType),
       operation = Value(operation),
       entityId = Value(entityId),
       payloadJson = Value(payloadJson),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<OutboxMutation> custom({
    Expression<String>? mutationId,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? scope,
    Expression<String>? entityType,
    Expression<String>? operation,
    Expression<String>? entityId,
    Expression<String>? ledgerId,
    Expression<String>? dependsOnJson,
    Expression<String>? payloadJson,
    Expression<String>? payloadHash,
    Expression<String>? membershipEpoch,
    Expression<String>? contentEpoch,
    Expression<String>? baseSeq,
    Expression<int>? retryCount,
    Expression<String>? lastErrorCode,
    Expression<String>? status,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (mutationId != null) 'mutation_id': mutationId,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (scope != null) 'scope': scope,
      if (entityType != null) 'entity_type': entityType,
      if (operation != null) 'operation': operation,
      if (entityId != null) 'entity_id': entityId,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (dependsOnJson != null) 'depends_on_json': dependsOnJson,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (payloadHash != null) 'payload_hash': payloadHash,
      if (membershipEpoch != null) 'membership_epoch': membershipEpoch,
      if (contentEpoch != null) 'content_epoch': contentEpoch,
      if (baseSeq != null) 'base_seq': baseSeq,
      if (retryCount != null) 'retry_count': retryCount,
      if (lastErrorCode != null) 'last_error_code': lastErrorCode,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  OutboxMutationsCompanion copyWith({
    Value<String>? mutationId,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String>? scope,
    Value<String>? entityType,
    Value<String>? operation,
    Value<String>? entityId,
    Value<String?>? ledgerId,
    Value<String>? dependsOnJson,
    Value<String>? payloadJson,
    Value<String>? payloadHash,
    Value<String?>? membershipEpoch,
    Value<String?>? contentEpoch,
    Value<String?>? baseSeq,
    Value<int>? retryCount,
    Value<String?>? lastErrorCode,
    Value<String>? status,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return OutboxMutationsCompanion(
      mutationId: mutationId ?? this.mutationId,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      scope: scope ?? this.scope,
      entityType: entityType ?? this.entityType,
      operation: operation ?? this.operation,
      entityId: entityId ?? this.entityId,
      ledgerId: ledgerId ?? this.ledgerId,
      dependsOnJson: dependsOnJson ?? this.dependsOnJson,
      payloadJson: payloadJson ?? this.payloadJson,
      payloadHash: payloadHash ?? this.payloadHash,
      membershipEpoch: membershipEpoch ?? this.membershipEpoch,
      contentEpoch: contentEpoch ?? this.contentEpoch,
      baseSeq: baseSeq ?? this.baseSeq,
      retryCount: retryCount ?? this.retryCount,
      lastErrorCode: lastErrorCode ?? this.lastErrorCode,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (mutationId.present) {
      map['mutation_id'] = Variable<String>(mutationId.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (operation.present) {
      map['operation'] = Variable<String>(operation.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (dependsOnJson.present) {
      map['depends_on_json'] = Variable<String>(dependsOnJson.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (payloadHash.present) {
      map['payload_hash'] = Variable<String>(payloadHash.value);
    }
    if (membershipEpoch.present) {
      map['membership_epoch'] = Variable<String>(membershipEpoch.value);
    }
    if (contentEpoch.present) {
      map['content_epoch'] = Variable<String>(contentEpoch.value);
    }
    if (baseSeq.present) {
      map['base_seq'] = Variable<String>(baseSeq.value);
    }
    if (retryCount.present) {
      map['retry_count'] = Variable<int>(retryCount.value);
    }
    if (lastErrorCode.present) {
      map['last_error_code'] = Variable<String>(lastErrorCode.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('OutboxMutationsCompanion(')
          ..write('mutationId: $mutationId, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('scope: $scope, ')
          ..write('entityType: $entityType, ')
          ..write('operation: $operation, ')
          ..write('entityId: $entityId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('dependsOnJson: $dependsOnJson, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('payloadHash: $payloadHash, ')
          ..write('membershipEpoch: $membershipEpoch, ')
          ..write('contentEpoch: $contentEpoch, ')
          ..write('baseSeq: $baseSeq, ')
          ..write('retryCount: $retryCount, ')
          ..write('lastErrorCode: $lastErrorCode, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncConflictDraftsTable extends SyncConflictDrafts
    with TableInfo<$SyncConflictDraftsTable, SyncConflictDraft> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncConflictDraftsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _draftIdMeta = const VerificationMeta(
    'draftId',
  );
  @override
  late final GeneratedColumn<String> draftId = GeneratedColumn<String>(
    'draft_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _instanceIdMeta = const VerificationMeta(
    'instanceId',
  );
  @override
  late final GeneratedColumn<String> instanceId = GeneratedColumn<String>(
    'instance_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalMutationIdMeta =
      const VerificationMeta('originalMutationId');
  @override
  late final GeneratedColumn<String> originalMutationId =
      GeneratedColumn<String>(
        'original_mutation_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _categoryMeta = const VerificationMeta(
    'category',
  );
  @override
  late final GeneratedColumn<String> category = GeneratedColumn<String>(
    'category',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumn<String> scope = GeneratedColumn<String>(
    'scope',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityTypeMeta = const VerificationMeta(
    'entityType',
  );
  @override
  late final GeneratedColumn<String> entityType = GeneratedColumn<String>(
    'entity_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _operationMeta = const VerificationMeta(
    'operation',
  );
  @override
  late final GeneratedColumn<String> operation = GeneratedColumn<String>(
    'operation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _entityIdMeta = const VerificationMeta(
    'entityId',
  );
  @override
  late final GeneratedColumn<String> entityId = GeneratedColumn<String>(
    'entity_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _ledgerIdMeta = const VerificationMeta(
    'ledgerId',
  );
  @override
  late final GeneratedColumn<String> ledgerId = GeneratedColumn<String>(
    'ledger_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localPayloadJsonMeta = const VerificationMeta(
    'localPayloadJson',
  );
  @override
  late final GeneratedColumn<String> localPayloadJson = GeneratedColumn<String>(
    'local_payload_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _serverRecordJsonMeta = const VerificationMeta(
    'serverRecordJson',
  );
  @override
  late final GeneratedColumn<String> serverRecordJson = GeneratedColumn<String>(
    'server_record_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _serverDeletedMeta = const VerificationMeta(
    'serverDeleted',
  );
  @override
  late final GeneratedColumn<bool> serverDeleted = GeneratedColumn<bool>(
    'server_deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("server_deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _serverLatestSeqMeta = const VerificationMeta(
    'serverLatestSeq',
  );
  @override
  late final GeneratedColumn<String> serverLatestSeq = GeneratedColumn<String>(
    'server_latest_seq',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _errorCodeMeta = const VerificationMeta(
    'errorCode',
  );
  @override
  late final GeneratedColumn<String> errorCode = GeneratedColumn<String>(
    'error_code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _errorMessageMeta = const VerificationMeta(
    'errorMessage',
  );
  @override
  late final GeneratedColumn<String> errorMessage = GeneratedColumn<String>(
    'error_message',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _retryableMeta = const VerificationMeta(
    'retryable',
  );
  @override
  late final GeneratedColumn<bool> retryable = GeneratedColumn<bool>(
    'retryable',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("retryable" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('open'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<String> createdAt = GeneratedColumn<String>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<String> updatedAt = GeneratedColumn<String>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    draftId,
    instanceId,
    userId,
    originalMutationId,
    category,
    scope,
    entityType,
    operation,
    entityId,
    ledgerId,
    localPayloadJson,
    serverRecordJson,
    serverDeleted,
    serverLatestSeq,
    errorCode,
    errorMessage,
    retryable,
    status,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_conflict_drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncConflictDraft> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('draft_id')) {
      context.handle(
        _draftIdMeta,
        draftId.isAcceptableOrUnknown(data['draft_id']!, _draftIdMeta),
      );
    } else if (isInserting) {
      context.missing(_draftIdMeta);
    }
    if (data.containsKey('instance_id')) {
      context.handle(
        _instanceIdMeta,
        instanceId.isAcceptableOrUnknown(data['instance_id']!, _instanceIdMeta),
      );
    } else if (isInserting) {
      context.missing(_instanceIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('original_mutation_id')) {
      context.handle(
        _originalMutationIdMeta,
        originalMutationId.isAcceptableOrUnknown(
          data['original_mutation_id']!,
          _originalMutationIdMeta,
        ),
      );
    }
    if (data.containsKey('category')) {
      context.handle(
        _categoryMeta,
        category.isAcceptableOrUnknown(data['category']!, _categoryMeta),
      );
    } else if (isInserting) {
      context.missing(_categoryMeta);
    }
    if (data.containsKey('scope')) {
      context.handle(
        _scopeMeta,
        scope.isAcceptableOrUnknown(data['scope']!, _scopeMeta),
      );
    } else if (isInserting) {
      context.missing(_scopeMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('operation')) {
      context.handle(
        _operationMeta,
        operation.isAcceptableOrUnknown(data['operation']!, _operationMeta),
      );
    } else if (isInserting) {
      context.missing(_operationMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('ledger_id')) {
      context.handle(
        _ledgerIdMeta,
        ledgerId.isAcceptableOrUnknown(data['ledger_id']!, _ledgerIdMeta),
      );
    }
    if (data.containsKey('local_payload_json')) {
      context.handle(
        _localPayloadJsonMeta,
        localPayloadJson.isAcceptableOrUnknown(
          data['local_payload_json']!,
          _localPayloadJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_localPayloadJsonMeta);
    }
    if (data.containsKey('server_record_json')) {
      context.handle(
        _serverRecordJsonMeta,
        serverRecordJson.isAcceptableOrUnknown(
          data['server_record_json']!,
          _serverRecordJsonMeta,
        ),
      );
    }
    if (data.containsKey('server_deleted')) {
      context.handle(
        _serverDeletedMeta,
        serverDeleted.isAcceptableOrUnknown(
          data['server_deleted']!,
          _serverDeletedMeta,
        ),
      );
    }
    if (data.containsKey('server_latest_seq')) {
      context.handle(
        _serverLatestSeqMeta,
        serverLatestSeq.isAcceptableOrUnknown(
          data['server_latest_seq']!,
          _serverLatestSeqMeta,
        ),
      );
    }
    if (data.containsKey('error_code')) {
      context.handle(
        _errorCodeMeta,
        errorCode.isAcceptableOrUnknown(data['error_code']!, _errorCodeMeta),
      );
    } else if (isInserting) {
      context.missing(_errorCodeMeta);
    }
    if (data.containsKey('error_message')) {
      context.handle(
        _errorMessageMeta,
        errorMessage.isAcceptableOrUnknown(
          data['error_message']!,
          _errorMessageMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_errorMessageMeta);
    }
    if (data.containsKey('retryable')) {
      context.handle(
        _retryableMeta,
        retryable.isAcceptableOrUnknown(data['retryable']!, _retryableMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {draftId};
  @override
  SyncConflictDraft map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncConflictDraft(
      draftId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}draft_id'],
      )!,
      instanceId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}instance_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      originalMutationId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_mutation_id'],
      ),
      category: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}category'],
      )!,
      scope: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}scope'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      operation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      ledgerId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ledger_id'],
      ),
      localPayloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_payload_json'],
      )!,
      serverRecordJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_record_json'],
      ),
      serverDeleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}server_deleted'],
      )!,
      serverLatestSeq: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}server_latest_seq'],
      ),
      errorCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_code'],
      )!,
      errorMessage: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error_message'],
      )!,
      retryable: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}retryable'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $SyncConflictDraftsTable createAlias(String alias) {
    return $SyncConflictDraftsTable(attachedDatabase, alias);
  }
}

class SyncConflictDraft extends DataClass
    implements Insertable<SyncConflictDraft> {
  final String draftId;
  final String instanceId;
  final String userId;
  final String? originalMutationId;
  final String category;
  final String scope;
  final String entityType;
  final String operation;
  final String entityId;
  final String? ledgerId;
  final String localPayloadJson;
  final String? serverRecordJson;
  final bool serverDeleted;
  final String? serverLatestSeq;
  final String errorCode;
  final String errorMessage;
  final bool retryable;
  final String status;
  final String createdAt;
  final String updatedAt;
  const SyncConflictDraft({
    required this.draftId,
    required this.instanceId,
    required this.userId,
    this.originalMutationId,
    required this.category,
    required this.scope,
    required this.entityType,
    required this.operation,
    required this.entityId,
    this.ledgerId,
    required this.localPayloadJson,
    this.serverRecordJson,
    required this.serverDeleted,
    this.serverLatestSeq,
    required this.errorCode,
    required this.errorMessage,
    required this.retryable,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['draft_id'] = Variable<String>(draftId);
    map['instance_id'] = Variable<String>(instanceId);
    map['user_id'] = Variable<String>(userId);
    if (!nullToAbsent || originalMutationId != null) {
      map['original_mutation_id'] = Variable<String>(originalMutationId);
    }
    map['category'] = Variable<String>(category);
    map['scope'] = Variable<String>(scope);
    map['entity_type'] = Variable<String>(entityType);
    map['operation'] = Variable<String>(operation);
    map['entity_id'] = Variable<String>(entityId);
    if (!nullToAbsent || ledgerId != null) {
      map['ledger_id'] = Variable<String>(ledgerId);
    }
    map['local_payload_json'] = Variable<String>(localPayloadJson);
    if (!nullToAbsent || serverRecordJson != null) {
      map['server_record_json'] = Variable<String>(serverRecordJson);
    }
    map['server_deleted'] = Variable<bool>(serverDeleted);
    if (!nullToAbsent || serverLatestSeq != null) {
      map['server_latest_seq'] = Variable<String>(serverLatestSeq);
    }
    map['error_code'] = Variable<String>(errorCode);
    map['error_message'] = Variable<String>(errorMessage);
    map['retryable'] = Variable<bool>(retryable);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  SyncConflictDraftsCompanion toCompanion(bool nullToAbsent) {
    return SyncConflictDraftsCompanion(
      draftId: Value(draftId),
      instanceId: Value(instanceId),
      userId: Value(userId),
      originalMutationId: originalMutationId == null && nullToAbsent
          ? const Value.absent()
          : Value(originalMutationId),
      category: Value(category),
      scope: Value(scope),
      entityType: Value(entityType),
      operation: Value(operation),
      entityId: Value(entityId),
      ledgerId: ledgerId == null && nullToAbsent
          ? const Value.absent()
          : Value(ledgerId),
      localPayloadJson: Value(localPayloadJson),
      serverRecordJson: serverRecordJson == null && nullToAbsent
          ? const Value.absent()
          : Value(serverRecordJson),
      serverDeleted: Value(serverDeleted),
      serverLatestSeq: serverLatestSeq == null && nullToAbsent
          ? const Value.absent()
          : Value(serverLatestSeq),
      errorCode: Value(errorCode),
      errorMessage: Value(errorMessage),
      retryable: Value(retryable),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory SyncConflictDraft.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncConflictDraft(
      draftId: serializer.fromJson<String>(json['draftId']),
      instanceId: serializer.fromJson<String>(json['instanceId']),
      userId: serializer.fromJson<String>(json['userId']),
      originalMutationId: serializer.fromJson<String?>(
        json['originalMutationId'],
      ),
      category: serializer.fromJson<String>(json['category']),
      scope: serializer.fromJson<String>(json['scope']),
      entityType: serializer.fromJson<String>(json['entityType']),
      operation: serializer.fromJson<String>(json['operation']),
      entityId: serializer.fromJson<String>(json['entityId']),
      ledgerId: serializer.fromJson<String?>(json['ledgerId']),
      localPayloadJson: serializer.fromJson<String>(json['localPayloadJson']),
      serverRecordJson: serializer.fromJson<String?>(json['serverRecordJson']),
      serverDeleted: serializer.fromJson<bool>(json['serverDeleted']),
      serverLatestSeq: serializer.fromJson<String?>(json['serverLatestSeq']),
      errorCode: serializer.fromJson<String>(json['errorCode']),
      errorMessage: serializer.fromJson<String>(json['errorMessage']),
      retryable: serializer.fromJson<bool>(json['retryable']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'draftId': serializer.toJson<String>(draftId),
      'instanceId': serializer.toJson<String>(instanceId),
      'userId': serializer.toJson<String>(userId),
      'originalMutationId': serializer.toJson<String?>(originalMutationId),
      'category': serializer.toJson<String>(category),
      'scope': serializer.toJson<String>(scope),
      'entityType': serializer.toJson<String>(entityType),
      'operation': serializer.toJson<String>(operation),
      'entityId': serializer.toJson<String>(entityId),
      'ledgerId': serializer.toJson<String?>(ledgerId),
      'localPayloadJson': serializer.toJson<String>(localPayloadJson),
      'serverRecordJson': serializer.toJson<String?>(serverRecordJson),
      'serverDeleted': serializer.toJson<bool>(serverDeleted),
      'serverLatestSeq': serializer.toJson<String?>(serverLatestSeq),
      'errorCode': serializer.toJson<String>(errorCode),
      'errorMessage': serializer.toJson<String>(errorMessage),
      'retryable': serializer.toJson<bool>(retryable),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  SyncConflictDraft copyWith({
    String? draftId,
    String? instanceId,
    String? userId,
    Value<String?> originalMutationId = const Value.absent(),
    String? category,
    String? scope,
    String? entityType,
    String? operation,
    String? entityId,
    Value<String?> ledgerId = const Value.absent(),
    String? localPayloadJson,
    Value<String?> serverRecordJson = const Value.absent(),
    bool? serverDeleted,
    Value<String?> serverLatestSeq = const Value.absent(),
    String? errorCode,
    String? errorMessage,
    bool? retryable,
    String? status,
    String? createdAt,
    String? updatedAt,
  }) => SyncConflictDraft(
    draftId: draftId ?? this.draftId,
    instanceId: instanceId ?? this.instanceId,
    userId: userId ?? this.userId,
    originalMutationId: originalMutationId.present
        ? originalMutationId.value
        : this.originalMutationId,
    category: category ?? this.category,
    scope: scope ?? this.scope,
    entityType: entityType ?? this.entityType,
    operation: operation ?? this.operation,
    entityId: entityId ?? this.entityId,
    ledgerId: ledgerId.present ? ledgerId.value : this.ledgerId,
    localPayloadJson: localPayloadJson ?? this.localPayloadJson,
    serverRecordJson: serverRecordJson.present
        ? serverRecordJson.value
        : this.serverRecordJson,
    serverDeleted: serverDeleted ?? this.serverDeleted,
    serverLatestSeq: serverLatestSeq.present
        ? serverLatestSeq.value
        : this.serverLatestSeq,
    errorCode: errorCode ?? this.errorCode,
    errorMessage: errorMessage ?? this.errorMessage,
    retryable: retryable ?? this.retryable,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  SyncConflictDraft copyWithCompanion(SyncConflictDraftsCompanion data) {
    return SyncConflictDraft(
      draftId: data.draftId.present ? data.draftId.value : this.draftId,
      instanceId: data.instanceId.present
          ? data.instanceId.value
          : this.instanceId,
      userId: data.userId.present ? data.userId.value : this.userId,
      originalMutationId: data.originalMutationId.present
          ? data.originalMutationId.value
          : this.originalMutationId,
      category: data.category.present ? data.category.value : this.category,
      scope: data.scope.present ? data.scope.value : this.scope,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      operation: data.operation.present ? data.operation.value : this.operation,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      ledgerId: data.ledgerId.present ? data.ledgerId.value : this.ledgerId,
      localPayloadJson: data.localPayloadJson.present
          ? data.localPayloadJson.value
          : this.localPayloadJson,
      serverRecordJson: data.serverRecordJson.present
          ? data.serverRecordJson.value
          : this.serverRecordJson,
      serverDeleted: data.serverDeleted.present
          ? data.serverDeleted.value
          : this.serverDeleted,
      serverLatestSeq: data.serverLatestSeq.present
          ? data.serverLatestSeq.value
          : this.serverLatestSeq,
      errorCode: data.errorCode.present ? data.errorCode.value : this.errorCode,
      errorMessage: data.errorMessage.present
          ? data.errorMessage.value
          : this.errorMessage,
      retryable: data.retryable.present ? data.retryable.value : this.retryable,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncConflictDraft(')
          ..write('draftId: $draftId, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('originalMutationId: $originalMutationId, ')
          ..write('category: $category, ')
          ..write('scope: $scope, ')
          ..write('entityType: $entityType, ')
          ..write('operation: $operation, ')
          ..write('entityId: $entityId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('localPayloadJson: $localPayloadJson, ')
          ..write('serverRecordJson: $serverRecordJson, ')
          ..write('serverDeleted: $serverDeleted, ')
          ..write('serverLatestSeq: $serverLatestSeq, ')
          ..write('errorCode: $errorCode, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('retryable: $retryable, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    draftId,
    instanceId,
    userId,
    originalMutationId,
    category,
    scope,
    entityType,
    operation,
    entityId,
    ledgerId,
    localPayloadJson,
    serverRecordJson,
    serverDeleted,
    serverLatestSeq,
    errorCode,
    errorMessage,
    retryable,
    status,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncConflictDraft &&
          other.draftId == this.draftId &&
          other.instanceId == this.instanceId &&
          other.userId == this.userId &&
          other.originalMutationId == this.originalMutationId &&
          other.category == this.category &&
          other.scope == this.scope &&
          other.entityType == this.entityType &&
          other.operation == this.operation &&
          other.entityId == this.entityId &&
          other.ledgerId == this.ledgerId &&
          other.localPayloadJson == this.localPayloadJson &&
          other.serverRecordJson == this.serverRecordJson &&
          other.serverDeleted == this.serverDeleted &&
          other.serverLatestSeq == this.serverLatestSeq &&
          other.errorCode == this.errorCode &&
          other.errorMessage == this.errorMessage &&
          other.retryable == this.retryable &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class SyncConflictDraftsCompanion extends UpdateCompanion<SyncConflictDraft> {
  final Value<String> draftId;
  final Value<String> instanceId;
  final Value<String> userId;
  final Value<String?> originalMutationId;
  final Value<String> category;
  final Value<String> scope;
  final Value<String> entityType;
  final Value<String> operation;
  final Value<String> entityId;
  final Value<String?> ledgerId;
  final Value<String> localPayloadJson;
  final Value<String?> serverRecordJson;
  final Value<bool> serverDeleted;
  final Value<String?> serverLatestSeq;
  final Value<String> errorCode;
  final Value<String> errorMessage;
  final Value<bool> retryable;
  final Value<String> status;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const SyncConflictDraftsCompanion({
    this.draftId = const Value.absent(),
    this.instanceId = const Value.absent(),
    this.userId = const Value.absent(),
    this.originalMutationId = const Value.absent(),
    this.category = const Value.absent(),
    this.scope = const Value.absent(),
    this.entityType = const Value.absent(),
    this.operation = const Value.absent(),
    this.entityId = const Value.absent(),
    this.ledgerId = const Value.absent(),
    this.localPayloadJson = const Value.absent(),
    this.serverRecordJson = const Value.absent(),
    this.serverDeleted = const Value.absent(),
    this.serverLatestSeq = const Value.absent(),
    this.errorCode = const Value.absent(),
    this.errorMessage = const Value.absent(),
    this.retryable = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncConflictDraftsCompanion.insert({
    required String draftId,
    required String instanceId,
    required String userId,
    this.originalMutationId = const Value.absent(),
    required String category,
    required String scope,
    required String entityType,
    required String operation,
    required String entityId,
    this.ledgerId = const Value.absent(),
    required String localPayloadJson,
    this.serverRecordJson = const Value.absent(),
    this.serverDeleted = const Value.absent(),
    this.serverLatestSeq = const Value.absent(),
    required String errorCode,
    required String errorMessage,
    this.retryable = const Value.absent(),
    this.status = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : draftId = Value(draftId),
       instanceId = Value(instanceId),
       userId = Value(userId),
       category = Value(category),
       scope = Value(scope),
       entityType = Value(entityType),
       operation = Value(operation),
       entityId = Value(entityId),
       localPayloadJson = Value(localPayloadJson),
       errorCode = Value(errorCode),
       errorMessage = Value(errorMessage),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<SyncConflictDraft> custom({
    Expression<String>? draftId,
    Expression<String>? instanceId,
    Expression<String>? userId,
    Expression<String>? originalMutationId,
    Expression<String>? category,
    Expression<String>? scope,
    Expression<String>? entityType,
    Expression<String>? operation,
    Expression<String>? entityId,
    Expression<String>? ledgerId,
    Expression<String>? localPayloadJson,
    Expression<String>? serverRecordJson,
    Expression<bool>? serverDeleted,
    Expression<String>? serverLatestSeq,
    Expression<String>? errorCode,
    Expression<String>? errorMessage,
    Expression<bool>? retryable,
    Expression<String>? status,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (draftId != null) 'draft_id': draftId,
      if (instanceId != null) 'instance_id': instanceId,
      if (userId != null) 'user_id': userId,
      if (originalMutationId != null)
        'original_mutation_id': originalMutationId,
      if (category != null) 'category': category,
      if (scope != null) 'scope': scope,
      if (entityType != null) 'entity_type': entityType,
      if (operation != null) 'operation': operation,
      if (entityId != null) 'entity_id': entityId,
      if (ledgerId != null) 'ledger_id': ledgerId,
      if (localPayloadJson != null) 'local_payload_json': localPayloadJson,
      if (serverRecordJson != null) 'server_record_json': serverRecordJson,
      if (serverDeleted != null) 'server_deleted': serverDeleted,
      if (serverLatestSeq != null) 'server_latest_seq': serverLatestSeq,
      if (errorCode != null) 'error_code': errorCode,
      if (errorMessage != null) 'error_message': errorMessage,
      if (retryable != null) 'retryable': retryable,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncConflictDraftsCompanion copyWith({
    Value<String>? draftId,
    Value<String>? instanceId,
    Value<String>? userId,
    Value<String?>? originalMutationId,
    Value<String>? category,
    Value<String>? scope,
    Value<String>? entityType,
    Value<String>? operation,
    Value<String>? entityId,
    Value<String?>? ledgerId,
    Value<String>? localPayloadJson,
    Value<String?>? serverRecordJson,
    Value<bool>? serverDeleted,
    Value<String?>? serverLatestSeq,
    Value<String>? errorCode,
    Value<String>? errorMessage,
    Value<bool>? retryable,
    Value<String>? status,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return SyncConflictDraftsCompanion(
      draftId: draftId ?? this.draftId,
      instanceId: instanceId ?? this.instanceId,
      userId: userId ?? this.userId,
      originalMutationId: originalMutationId ?? this.originalMutationId,
      category: category ?? this.category,
      scope: scope ?? this.scope,
      entityType: entityType ?? this.entityType,
      operation: operation ?? this.operation,
      entityId: entityId ?? this.entityId,
      ledgerId: ledgerId ?? this.ledgerId,
      localPayloadJson: localPayloadJson ?? this.localPayloadJson,
      serverRecordJson: serverRecordJson ?? this.serverRecordJson,
      serverDeleted: serverDeleted ?? this.serverDeleted,
      serverLatestSeq: serverLatestSeq ?? this.serverLatestSeq,
      errorCode: errorCode ?? this.errorCode,
      errorMessage: errorMessage ?? this.errorMessage,
      retryable: retryable ?? this.retryable,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (draftId.present) {
      map['draft_id'] = Variable<String>(draftId.value);
    }
    if (instanceId.present) {
      map['instance_id'] = Variable<String>(instanceId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (originalMutationId.present) {
      map['original_mutation_id'] = Variable<String>(originalMutationId.value);
    }
    if (category.present) {
      map['category'] = Variable<String>(category.value);
    }
    if (scope.present) {
      map['scope'] = Variable<String>(scope.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (operation.present) {
      map['operation'] = Variable<String>(operation.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (ledgerId.present) {
      map['ledger_id'] = Variable<String>(ledgerId.value);
    }
    if (localPayloadJson.present) {
      map['local_payload_json'] = Variable<String>(localPayloadJson.value);
    }
    if (serverRecordJson.present) {
      map['server_record_json'] = Variable<String>(serverRecordJson.value);
    }
    if (serverDeleted.present) {
      map['server_deleted'] = Variable<bool>(serverDeleted.value);
    }
    if (serverLatestSeq.present) {
      map['server_latest_seq'] = Variable<String>(serverLatestSeq.value);
    }
    if (errorCode.present) {
      map['error_code'] = Variable<String>(errorCode.value);
    }
    if (errorMessage.present) {
      map['error_message'] = Variable<String>(errorMessage.value);
    }
    if (retryable.present) {
      map['retryable'] = Variable<bool>(retryable.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncConflictDraftsCompanion(')
          ..write('draftId: $draftId, ')
          ..write('instanceId: $instanceId, ')
          ..write('userId: $userId, ')
          ..write('originalMutationId: $originalMutationId, ')
          ..write('category: $category, ')
          ..write('scope: $scope, ')
          ..write('entityType: $entityType, ')
          ..write('operation: $operation, ')
          ..write('entityId: $entityId, ')
          ..write('ledgerId: $ledgerId, ')
          ..write('localPayloadJson: $localPayloadJson, ')
          ..write('serverRecordJson: $serverRecordJson, ')
          ..write('serverDeleted: $serverDeleted, ')
          ..write('serverLatestSeq: $serverLatestSeq, ')
          ..write('errorCode: $errorCode, ')
          ..write('errorMessage: $errorMessage, ')
          ..write('retryable: $retryable, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$CashewDatabase extends GeneratedDatabase {
  _$CashewDatabase(QueryExecutor e) : super(e);
  $CashewDatabaseManager get managers => $CashewDatabaseManager(this);
  late final $LocalPreferencesTable localPreferences = $LocalPreferencesTable(
    this,
  );
  late final $ServerSessionsTable serverSessions = $ServerSessionsTable(this);
  late final $SyncCursorsTable syncCursors = $SyncCursorsTable(this);
  late final $LocalLedgersTable localLedgers = $LocalLedgersTable(this);
  late final $LocalLedgerBoundAccountsTable localLedgerBoundAccounts =
      $LocalLedgerBoundAccountsTable(this);
  late final $LocalCategoriesTable localCategories = $LocalCategoriesTable(
    this,
  );
  late final $LocalAccountsTable localAccounts = $LocalAccountsTable(this);
  late final $LocalTransactionsTable localTransactions =
      $LocalTransactionsTable(this);
  late final $LocalRecurringTasksTable localRecurringTasks =
      $LocalRecurringTasksTable(this);
  late final $LocalSavingPlansTable localSavingPlans = $LocalSavingPlansTable(
    this,
  );
  late final $LocalAccountAdjustmentsTable localAccountAdjustments =
      $LocalAccountAdjustmentsTable(this);
  late final $LocalAccountValuationsTable localAccountValuations =
      $LocalAccountValuationsTable(this);
  late final $OutboxMutationsTable outboxMutations = $OutboxMutationsTable(
    this,
  );
  late final $SyncConflictDraftsTable syncConflictDrafts =
      $SyncConflictDraftsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    localPreferences,
    serverSessions,
    syncCursors,
    localLedgers,
    localLedgerBoundAccounts,
    localCategories,
    localAccounts,
    localTransactions,
    localRecurringTasks,
    localSavingPlans,
    localAccountAdjustments,
    localAccountValuations,
    outboxMutations,
    syncConflictDrafts,
  ];
}

typedef $$LocalPreferencesTableCreateCompanionBuilder =
    LocalPreferencesCompanion Function({
      required String prefKey,
      required String prefValue,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$LocalPreferencesTableUpdateCompanionBuilder =
    LocalPreferencesCompanion Function({
      Value<String> prefKey,
      Value<String> prefValue,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$LocalPreferencesTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalPreferencesTable> {
  $$LocalPreferencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get prefKey => $composableBuilder(
    column: $table.prefKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get prefValue => $composableBuilder(
    column: $table.prefValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalPreferencesTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalPreferencesTable> {
  $$LocalPreferencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get prefKey => $composableBuilder(
    column: $table.prefKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get prefValue => $composableBuilder(
    column: $table.prefValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalPreferencesTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalPreferencesTable> {
  $$LocalPreferencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get prefKey =>
      $composableBuilder(column: $table.prefKey, builder: (column) => column);

  GeneratedColumn<String> get prefValue =>
      $composableBuilder(column: $table.prefValue, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$LocalPreferencesTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalPreferencesTable,
          LocalPreference,
          $$LocalPreferencesTableFilterComposer,
          $$LocalPreferencesTableOrderingComposer,
          $$LocalPreferencesTableAnnotationComposer,
          $$LocalPreferencesTableCreateCompanionBuilder,
          $$LocalPreferencesTableUpdateCompanionBuilder,
          (
            LocalPreference,
            BaseReferences<
              _$CashewDatabase,
              $LocalPreferencesTable,
              LocalPreference
            >,
          ),
          LocalPreference,
          PrefetchHooks Function()
        > {
  $$LocalPreferencesTableTableManager(
    _$CashewDatabase db,
    $LocalPreferencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalPreferencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalPreferencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalPreferencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> prefKey = const Value.absent(),
                Value<String> prefValue = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalPreferencesCompanion(
                prefKey: prefKey,
                prefValue: prefValue,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String prefKey,
                required String prefValue,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalPreferencesCompanion.insert(
                prefKey: prefKey,
                prefValue: prefValue,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalPreferencesTable, LocalPreference>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalPreferencesTable,
                    LocalPreference
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalPreferencesTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalPreferencesTable,
      LocalPreference,
      $$LocalPreferencesTableFilterComposer,
      $$LocalPreferencesTableOrderingComposer,
      $$LocalPreferencesTableAnnotationComposer,
      $$LocalPreferencesTableCreateCompanionBuilder,
      $$LocalPreferencesTableUpdateCompanionBuilder,
      (
        LocalPreference,
        BaseReferences<
          _$CashewDatabase,
          $LocalPreferencesTable,
          LocalPreference
        >,
      ),
      LocalPreference,
      PrefetchHooks Function()
    >;
typedef $$ServerSessionsTableCreateCompanionBuilder =
    ServerSessionsCompanion Function({
      required String instanceId,
      required String userId,
      required String serverUrl,
      required String email,
      required String nickname,
      Value<bool> isAdmin,
      required String userCreatedAt,
      required String syncEpoch,
      required String authEpoch,
      required int protocolVersion,
      required String minimumClientVersion,
      required String accessToken,
      required String refreshToken,
      Value<bool> isActive,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$ServerSessionsTableUpdateCompanionBuilder =
    ServerSessionsCompanion Function({
      Value<String> instanceId,
      Value<String> userId,
      Value<String> serverUrl,
      Value<String> email,
      Value<String> nickname,
      Value<bool> isAdmin,
      Value<String> userCreatedAt,
      Value<String> syncEpoch,
      Value<String> authEpoch,
      Value<int> protocolVersion,
      Value<String> minimumClientVersion,
      Value<String> accessToken,
      Value<String> refreshToken,
      Value<bool> isActive,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$ServerSessionsTableFilterComposer
    extends Composer<_$CashewDatabase, $ServerSessionsTable> {
  $$ServerSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serverUrl => $composableBuilder(
    column: $table.serverUrl,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isAdmin => $composableBuilder(
    column: $table.isAdmin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userCreatedAt => $composableBuilder(
    column: $table.userCreatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncEpoch => $composableBuilder(
    column: $table.syncEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get authEpoch => $composableBuilder(
    column: $table.authEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get protocolVersion => $composableBuilder(
    column: $table.protocolVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get minimumClientVersion => $composableBuilder(
    column: $table.minimumClientVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accessToken => $composableBuilder(
    column: $table.accessToken,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get refreshToken => $composableBuilder(
    column: $table.refreshToken,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ServerSessionsTableOrderingComposer
    extends Composer<_$CashewDatabase, $ServerSessionsTable> {
  $$ServerSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serverUrl => $composableBuilder(
    column: $table.serverUrl,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get email => $composableBuilder(
    column: $table.email,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nickname => $composableBuilder(
    column: $table.nickname,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isAdmin => $composableBuilder(
    column: $table.isAdmin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userCreatedAt => $composableBuilder(
    column: $table.userCreatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncEpoch => $composableBuilder(
    column: $table.syncEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get authEpoch => $composableBuilder(
    column: $table.authEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get protocolVersion => $composableBuilder(
    column: $table.protocolVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get minimumClientVersion => $composableBuilder(
    column: $table.minimumClientVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accessToken => $composableBuilder(
    column: $table.accessToken,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get refreshToken => $composableBuilder(
    column: $table.refreshToken,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isActive => $composableBuilder(
    column: $table.isActive,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ServerSessionsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $ServerSessionsTable> {
  $$ServerSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get serverUrl =>
      $composableBuilder(column: $table.serverUrl, builder: (column) => column);

  GeneratedColumn<String> get email =>
      $composableBuilder(column: $table.email, builder: (column) => column);

  GeneratedColumn<String> get nickname =>
      $composableBuilder(column: $table.nickname, builder: (column) => column);

  GeneratedColumn<bool> get isAdmin =>
      $composableBuilder(column: $table.isAdmin, builder: (column) => column);

  GeneratedColumn<String> get userCreatedAt => $composableBuilder(
    column: $table.userCreatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncEpoch =>
      $composableBuilder(column: $table.syncEpoch, builder: (column) => column);

  GeneratedColumn<String> get authEpoch =>
      $composableBuilder(column: $table.authEpoch, builder: (column) => column);

  GeneratedColumn<int> get protocolVersion => $composableBuilder(
    column: $table.protocolVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get minimumClientVersion => $composableBuilder(
    column: $table.minimumClientVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accessToken => $composableBuilder(
    column: $table.accessToken,
    builder: (column) => column,
  );

  GeneratedColumn<String> get refreshToken => $composableBuilder(
    column: $table.refreshToken,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isActive =>
      $composableBuilder(column: $table.isActive, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$ServerSessionsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $ServerSessionsTable,
          ServerSession,
          $$ServerSessionsTableFilterComposer,
          $$ServerSessionsTableOrderingComposer,
          $$ServerSessionsTableAnnotationComposer,
          $$ServerSessionsTableCreateCompanionBuilder,
          $$ServerSessionsTableUpdateCompanionBuilder,
          (
            ServerSession,
            BaseReferences<
              _$CashewDatabase,
              $ServerSessionsTable,
              ServerSession
            >,
          ),
          ServerSession,
          PrefetchHooks Function()
        > {
  $$ServerSessionsTableTableManager(
    _$CashewDatabase db,
    $ServerSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ServerSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ServerSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ServerSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> serverUrl = const Value.absent(),
                Value<String> email = const Value.absent(),
                Value<String> nickname = const Value.absent(),
                Value<bool> isAdmin = const Value.absent(),
                Value<String> userCreatedAt = const Value.absent(),
                Value<String> syncEpoch = const Value.absent(),
                Value<String> authEpoch = const Value.absent(),
                Value<int> protocolVersion = const Value.absent(),
                Value<String> minimumClientVersion = const Value.absent(),
                Value<String> accessToken = const Value.absent(),
                Value<String> refreshToken = const Value.absent(),
                Value<bool> isActive = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ServerSessionsCompanion(
                instanceId: instanceId,
                userId: userId,
                serverUrl: serverUrl,
                email: email,
                nickname: nickname,
                isAdmin: isAdmin,
                userCreatedAt: userCreatedAt,
                syncEpoch: syncEpoch,
                authEpoch: authEpoch,
                protocolVersion: protocolVersion,
                minimumClientVersion: minimumClientVersion,
                accessToken: accessToken,
                refreshToken: refreshToken,
                isActive: isActive,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String instanceId,
                required String userId,
                required String serverUrl,
                required String email,
                required String nickname,
                Value<bool> isAdmin = const Value.absent(),
                required String userCreatedAt,
                required String syncEpoch,
                required String authEpoch,
                required int protocolVersion,
                required String minimumClientVersion,
                required String accessToken,
                required String refreshToken,
                Value<bool> isActive = const Value.absent(),
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ServerSessionsCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                serverUrl: serverUrl,
                email: email,
                nickname: nickname,
                isAdmin: isAdmin,
                userCreatedAt: userCreatedAt,
                syncEpoch: syncEpoch,
                authEpoch: authEpoch,
                protocolVersion: protocolVersion,
                minimumClientVersion: minimumClientVersion,
                accessToken: accessToken,
                refreshToken: refreshToken,
                isActive: isActive,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ServerSessionsTable, ServerSession>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $ServerSessionsTable,
                    ServerSession
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ServerSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $ServerSessionsTable,
      ServerSession,
      $$ServerSessionsTableFilterComposer,
      $$ServerSessionsTableOrderingComposer,
      $$ServerSessionsTableAnnotationComposer,
      $$ServerSessionsTableCreateCompanionBuilder,
      $$ServerSessionsTableUpdateCompanionBuilder,
      (
        ServerSession,
        BaseReferences<_$CashewDatabase, $ServerSessionsTable, ServerSession>,
      ),
      ServerSession,
      PrefetchHooks Function()
    >;
typedef $$SyncCursorsTableCreateCompanionBuilder =
    SyncCursorsCompanion Function({
      required String instanceId,
      required String userId,
      required String scopeKey,
      required String scope,
      Value<String?> ledgerId,
      required String syncEpoch,
      Value<String> membershipEpoch,
      Value<String> contentEpoch,
      Value<String> lastSeq,
      Value<String?> lastSyncedAt,
      Value<String> lastSyncStatus,
      Value<int> rowid,
    });
typedef $$SyncCursorsTableUpdateCompanionBuilder =
    SyncCursorsCompanion Function({
      Value<String> instanceId,
      Value<String> userId,
      Value<String> scopeKey,
      Value<String> scope,
      Value<String?> ledgerId,
      Value<String> syncEpoch,
      Value<String> membershipEpoch,
      Value<String> contentEpoch,
      Value<String> lastSeq,
      Value<String?> lastSyncedAt,
      Value<String> lastSyncStatus,
      Value<int> rowid,
    });

class $$SyncCursorsTableFilterComposer
    extends Composer<_$CashewDatabase, $SyncCursorsTable> {
  $$SyncCursorsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scopeKey => $composableBuilder(
    column: $table.scopeKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncEpoch => $composableBuilder(
    column: $table.syncEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSyncStatus => $composableBuilder(
    column: $table.lastSyncStatus,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncCursorsTableOrderingComposer
    extends Composer<_$CashewDatabase, $SyncCursorsTable> {
  $$SyncCursorsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scopeKey => $composableBuilder(
    column: $table.scopeKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncEpoch => $composableBuilder(
    column: $table.syncEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSyncStatus => $composableBuilder(
    column: $table.lastSyncStatus,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncCursorsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $SyncCursorsTable> {
  $$SyncCursorsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get scopeKey =>
      $composableBuilder(column: $table.scopeKey, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<String> get syncEpoch =>
      $composableBuilder(column: $table.syncEpoch, builder: (column) => column);

  GeneratedColumn<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);

  GeneratedColumn<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSyncStatus => $composableBuilder(
    column: $table.lastSyncStatus,
    builder: (column) => column,
  );
}

class $$SyncCursorsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $SyncCursorsTable,
          SyncCursor,
          $$SyncCursorsTableFilterComposer,
          $$SyncCursorsTableOrderingComposer,
          $$SyncCursorsTableAnnotationComposer,
          $$SyncCursorsTableCreateCompanionBuilder,
          $$SyncCursorsTableUpdateCompanionBuilder,
          (
            SyncCursor,
            BaseReferences<_$CashewDatabase, $SyncCursorsTable, SyncCursor>,
          ),
          SyncCursor,
          PrefetchHooks Function()
        > {
  $$SyncCursorsTableTableManager(_$CashewDatabase db, $SyncCursorsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncCursorsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncCursorsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncCursorsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> scopeKey = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String?> ledgerId = const Value.absent(),
                Value<String> syncEpoch = const Value.absent(),
                Value<String> membershipEpoch = const Value.absent(),
                Value<String> contentEpoch = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<String?> lastSyncedAt = const Value.absent(),
                Value<String> lastSyncStatus = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncCursorsCompanion(
                instanceId: instanceId,
                userId: userId,
                scopeKey: scopeKey,
                scope: scope,
                ledgerId: ledgerId,
                syncEpoch: syncEpoch,
                membershipEpoch: membershipEpoch,
                contentEpoch: contentEpoch,
                lastSeq: lastSeq,
                lastSyncedAt: lastSyncedAt,
                lastSyncStatus: lastSyncStatus,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String instanceId,
                required String userId,
                required String scopeKey,
                required String scope,
                Value<String?> ledgerId = const Value.absent(),
                required String syncEpoch,
                Value<String> membershipEpoch = const Value.absent(),
                Value<String> contentEpoch = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<String?> lastSyncedAt = const Value.absent(),
                Value<String> lastSyncStatus = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncCursorsCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                scopeKey: scopeKey,
                scope: scope,
                ledgerId: ledgerId,
                syncEpoch: syncEpoch,
                membershipEpoch: membershipEpoch,
                contentEpoch: contentEpoch,
                lastSeq: lastSeq,
                lastSyncedAt: lastSyncedAt,
                lastSyncStatus: lastSyncStatus,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncCursorsTable, SyncCursor>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $SyncCursorsTable,
                    SyncCursor
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncCursorsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $SyncCursorsTable,
      SyncCursor,
      $$SyncCursorsTableFilterComposer,
      $$SyncCursorsTableOrderingComposer,
      $$SyncCursorsTableAnnotationComposer,
      $$SyncCursorsTableCreateCompanionBuilder,
      $$SyncCursorsTableUpdateCompanionBuilder,
      (
        SyncCursor,
        BaseReferences<_$CashewDatabase, $SyncCursorsTable, SyncCursor>,
      ),
      SyncCursor,
      PrefetchHooks Function()
    >;
typedef $$LocalLedgersTableCreateCompanionBuilder =
    LocalLedgersCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String name,
      required String ledgerType,
      required String coverKey,
      Value<bool> isInitial,
      required String ledgerVersion,
      required String contentEpoch,
      required String role,
      required String membershipStatus,
      required String membershipEpoch,
      Value<String?> hiddenAt,
      required String joinedAt,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });
typedef $$LocalLedgersTableUpdateCompanionBuilder =
    LocalLedgersCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> name,
      Value<String> ledgerType,
      Value<String> coverKey,
      Value<bool> isInitial,
      Value<String> ledgerVersion,
      Value<String> contentEpoch,
      Value<String> role,
      Value<String> membershipStatus,
      Value<String> membershipEpoch,
      Value<String?> hiddenAt,
      Value<String> joinedAt,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });

class $$LocalLedgersTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalLedgersTable> {
  $$LocalLedgersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerType => $composableBuilder(
    column: $table.ledgerType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverKey => $composableBuilder(
    column: $table.coverKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isInitial => $composableBuilder(
    column: $table.isInitial,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerVersion => $composableBuilder(
    column: $table.ledgerVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get membershipStatus => $composableBuilder(
    column: $table.membershipStatus,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get hiddenAt => $composableBuilder(
    column: $table.hiddenAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get joinedAt => $composableBuilder(
    column: $table.joinedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalLedgersTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalLedgersTable> {
  $$LocalLedgersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerType => $composableBuilder(
    column: $table.ledgerType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverKey => $composableBuilder(
    column: $table.coverKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isInitial => $composableBuilder(
    column: $table.isInitial,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerVersion => $composableBuilder(
    column: $table.ledgerVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get membershipStatus => $composableBuilder(
    column: $table.membershipStatus,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get hiddenAt => $composableBuilder(
    column: $table.hiddenAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get joinedAt => $composableBuilder(
    column: $table.joinedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalLedgersTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalLedgersTable> {
  $$LocalLedgersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get ledgerType => $composableBuilder(
    column: $table.ledgerType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get coverKey =>
      $composableBuilder(column: $table.coverKey, builder: (column) => column);

  GeneratedColumn<bool> get isInitial =>
      $composableBuilder(column: $table.isInitial, builder: (column) => column);

  GeneratedColumn<String> get ledgerVersion => $composableBuilder(
    column: $table.ledgerVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get membershipStatus => $composableBuilder(
    column: $table.membershipStatus,
    builder: (column) => column,
  );

  GeneratedColumn<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get hiddenAt =>
      $composableBuilder(column: $table.hiddenAt, builder: (column) => column);

  GeneratedColumn<String> get joinedAt =>
      $composableBuilder(column: $table.joinedAt, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);
}

class $$LocalLedgersTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalLedgersTable,
          LocalLedger,
          $$LocalLedgersTableFilterComposer,
          $$LocalLedgersTableOrderingComposer,
          $$LocalLedgersTableAnnotationComposer,
          $$LocalLedgersTableCreateCompanionBuilder,
          $$LocalLedgersTableUpdateCompanionBuilder,
          (
            LocalLedger,
            BaseReferences<_$CashewDatabase, $LocalLedgersTable, LocalLedger>,
          ),
          LocalLedger,
          PrefetchHooks Function()
        > {
  $$LocalLedgersTableTableManager(_$CashewDatabase db, $LocalLedgersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalLedgersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalLedgersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalLedgersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> ledgerType = const Value.absent(),
                Value<String> coverKey = const Value.absent(),
                Value<bool> isInitial = const Value.absent(),
                Value<String> ledgerVersion = const Value.absent(),
                Value<String> contentEpoch = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> membershipStatus = const Value.absent(),
                Value<String> membershipEpoch = const Value.absent(),
                Value<String?> hiddenAt = const Value.absent(),
                Value<String> joinedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalLedgersCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                name: name,
                ledgerType: ledgerType,
                coverKey: coverKey,
                isInitial: isInitial,
                ledgerVersion: ledgerVersion,
                contentEpoch: contentEpoch,
                role: role,
                membershipStatus: membershipStatus,
                membershipEpoch: membershipEpoch,
                hiddenAt: hiddenAt,
                joinedAt: joinedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String name,
                required String ledgerType,
                required String coverKey,
                Value<bool> isInitial = const Value.absent(),
                required String ledgerVersion,
                required String contentEpoch,
                required String role,
                required String membershipStatus,
                required String membershipEpoch,
                Value<String?> hiddenAt = const Value.absent(),
                required String joinedAt,
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalLedgersCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                name: name,
                ledgerType: ledgerType,
                coverKey: coverKey,
                isInitial: isInitial,
                ledgerVersion: ledgerVersion,
                contentEpoch: contentEpoch,
                role: role,
                membershipStatus: membershipStatus,
                membershipEpoch: membershipEpoch,
                hiddenAt: hiddenAt,
                joinedAt: joinedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalLedgersTable, LocalLedger>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalLedgersTable,
                    LocalLedger
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalLedgersTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalLedgersTable,
      LocalLedger,
      $$LocalLedgersTableFilterComposer,
      $$LocalLedgersTableOrderingComposer,
      $$LocalLedgersTableAnnotationComposer,
      $$LocalLedgersTableCreateCompanionBuilder,
      $$LocalLedgersTableUpdateCompanionBuilder,
      (
        LocalLedger,
        BaseReferences<_$CashewDatabase, $LocalLedgersTable, LocalLedger>,
      ),
      LocalLedger,
      PrefetchHooks Function()
    >;
typedef $$LocalLedgerBoundAccountsTableCreateCompanionBuilder =
    LocalLedgerBoundAccountsCompanion Function({
      required String instanceId,
      required String userId,
      required String ledgerId,
      required String accountId,
      required String ownerUserId,
      required String ownerNickname,
      required String boundByUserId,
      required String accountGroup,
      required String subType,
      required String iconKey,
      required String name,
      Value<String?> note,
      Value<int> currentBalanceCent,
      Value<int?> creditLimitCent,
      Value<String?> archivedAt,
      required String createdAt,
      Value<int> rowid,
    });
typedef $$LocalLedgerBoundAccountsTableUpdateCompanionBuilder =
    LocalLedgerBoundAccountsCompanion Function({
      Value<String> instanceId,
      Value<String> userId,
      Value<String> ledgerId,
      Value<String> accountId,
      Value<String> ownerUserId,
      Value<String> ownerNickname,
      Value<String> boundByUserId,
      Value<String> accountGroup,
      Value<String> subType,
      Value<String> iconKey,
      Value<String> name,
      Value<String?> note,
      Value<int> currentBalanceCent,
      Value<int?> creditLimitCent,
      Value<String?> archivedAt,
      Value<String> createdAt,
      Value<int> rowid,
    });

class $$LocalLedgerBoundAccountsTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalLedgerBoundAccountsTable> {
  $$LocalLedgerBoundAccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerNickname => $composableBuilder(
    column: $table.ownerNickname,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get boundByUserId => $composableBuilder(
    column: $table.boundByUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountGroup => $composableBuilder(
    column: $table.accountGroup,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subType => $composableBuilder(
    column: $table.subType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get currentBalanceCent => $composableBuilder(
    column: $table.currentBalanceCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get creditLimitCent => $composableBuilder(
    column: $table.creditLimitCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalLedgerBoundAccountsTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalLedgerBoundAccountsTable> {
  $$LocalLedgerBoundAccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerNickname => $composableBuilder(
    column: $table.ownerNickname,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get boundByUserId => $composableBuilder(
    column: $table.boundByUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountGroup => $composableBuilder(
    column: $table.accountGroup,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subType => $composableBuilder(
    column: $table.subType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get currentBalanceCent => $composableBuilder(
    column: $table.currentBalanceCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get creditLimitCent => $composableBuilder(
    column: $table.creditLimitCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalLedgerBoundAccountsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalLedgerBoundAccountsTable> {
  $$LocalLedgerBoundAccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ownerNickname => $composableBuilder(
    column: $table.ownerNickname,
    builder: (column) => column,
  );

  GeneratedColumn<String> get boundByUserId => $composableBuilder(
    column: $table.boundByUserId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountGroup => $composableBuilder(
    column: $table.accountGroup,
    builder: (column) => column,
  );

  GeneratedColumn<String> get subType =>
      $composableBuilder(column: $table.subType, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<int> get currentBalanceCent => $composableBuilder(
    column: $table.currentBalanceCent,
    builder: (column) => column,
  );

  GeneratedColumn<int> get creditLimitCent => $composableBuilder(
    column: $table.creditLimitCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$LocalLedgerBoundAccountsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalLedgerBoundAccountsTable,
          LocalLedgerBoundAccount,
          $$LocalLedgerBoundAccountsTableFilterComposer,
          $$LocalLedgerBoundAccountsTableOrderingComposer,
          $$LocalLedgerBoundAccountsTableAnnotationComposer,
          $$LocalLedgerBoundAccountsTableCreateCompanionBuilder,
          $$LocalLedgerBoundAccountsTableUpdateCompanionBuilder,
          (
            LocalLedgerBoundAccount,
            BaseReferences<
              _$CashewDatabase,
              $LocalLedgerBoundAccountsTable,
              LocalLedgerBoundAccount
            >,
          ),
          LocalLedgerBoundAccount,
          PrefetchHooks Function()
        > {
  $$LocalLedgerBoundAccountsTableTableManager(
    _$CashewDatabase db,
    $LocalLedgerBoundAccountsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalLedgerBoundAccountsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalLedgerBoundAccountsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalLedgerBoundAccountsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> ledgerId = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String> ownerUserId = const Value.absent(),
                Value<String> ownerNickname = const Value.absent(),
                Value<String> boundByUserId = const Value.absent(),
                Value<String> accountGroup = const Value.absent(),
                Value<String> subType = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<int> currentBalanceCent = const Value.absent(),
                Value<int?> creditLimitCent = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalLedgerBoundAccountsCompanion(
                instanceId: instanceId,
                userId: userId,
                ledgerId: ledgerId,
                accountId: accountId,
                ownerUserId: ownerUserId,
                ownerNickname: ownerNickname,
                boundByUserId: boundByUserId,
                accountGroup: accountGroup,
                subType: subType,
                iconKey: iconKey,
                name: name,
                note: note,
                currentBalanceCent: currentBalanceCent,
                creditLimitCent: creditLimitCent,
                archivedAt: archivedAt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String instanceId,
                required String userId,
                required String ledgerId,
                required String accountId,
                required String ownerUserId,
                required String ownerNickname,
                required String boundByUserId,
                required String accountGroup,
                required String subType,
                required String iconKey,
                required String name,
                Value<String?> note = const Value.absent(),
                Value<int> currentBalanceCent = const Value.absent(),
                Value<int?> creditLimitCent = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => LocalLedgerBoundAccountsCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                ledgerId: ledgerId,
                accountId: accountId,
                ownerUserId: ownerUserId,
                ownerNickname: ownerNickname,
                boundByUserId: boundByUserId,
                accountGroup: accountGroup,
                subType: subType,
                iconKey: iconKey,
                name: name,
                note: note,
                currentBalanceCent: currentBalanceCent,
                creditLimitCent: creditLimitCent,
                archivedAt: archivedAt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalLedgerBoundAccountsTable,
                    LocalLedgerBoundAccount
                  >(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalLedgerBoundAccountsTable,
                    LocalLedgerBoundAccount
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalLedgerBoundAccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalLedgerBoundAccountsTable,
      LocalLedgerBoundAccount,
      $$LocalLedgerBoundAccountsTableFilterComposer,
      $$LocalLedgerBoundAccountsTableOrderingComposer,
      $$LocalLedgerBoundAccountsTableAnnotationComposer,
      $$LocalLedgerBoundAccountsTableCreateCompanionBuilder,
      $$LocalLedgerBoundAccountsTableUpdateCompanionBuilder,
      (
        LocalLedgerBoundAccount,
        BaseReferences<
          _$CashewDatabase,
          $LocalLedgerBoundAccountsTable,
          LocalLedgerBoundAccount
        >,
      ),
      LocalLedgerBoundAccount,
      PrefetchHooks Function()
    >;
typedef $$LocalCategoriesTableCreateCompanionBuilder =
    LocalCategoriesCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String ledgerId,
      required String kind,
      Value<String?> parentId,
      required String name,
      required String icon,
      Value<int> sort,
      Value<String?> archivedAt,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      required String lastSeq,
      Value<int> rowid,
    });
typedef $$LocalCategoriesTableUpdateCompanionBuilder =
    LocalCategoriesCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> ledgerId,
      Value<String> kind,
      Value<String?> parentId,
      Value<String> name,
      Value<String> icon,
      Value<int> sort,
      Value<String?> archivedAt,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });

class $$LocalCategoriesTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalCategoriesTable> {
  $$LocalCategoriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sort => $composableBuilder(
    column: $table.sort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalCategoriesTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalCategoriesTable> {
  $$LocalCategoriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentId => $composableBuilder(
    column: $table.parentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sort => $composableBuilder(
    column: $table.sort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalCategoriesTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalCategoriesTable> {
  $$LocalCategoriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<String> get parentId =>
      $composableBuilder(column: $table.parentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<int> get sort =>
      $composableBuilder(column: $table.sort, builder: (column) => column);

  GeneratedColumn<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);
}

class $$LocalCategoriesTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalCategoriesTable,
          LocalCategory,
          $$LocalCategoriesTableFilterComposer,
          $$LocalCategoriesTableOrderingComposer,
          $$LocalCategoriesTableAnnotationComposer,
          $$LocalCategoriesTableCreateCompanionBuilder,
          $$LocalCategoriesTableUpdateCompanionBuilder,
          (
            LocalCategory,
            BaseReferences<
              _$CashewDatabase,
              $LocalCategoriesTable,
              LocalCategory
            >,
          ),
          LocalCategory,
          PrefetchHooks Function()
        > {
  $$LocalCategoriesTableTableManager(
    _$CashewDatabase db,
    $LocalCategoriesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalCategoriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalCategoriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalCategoriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> ledgerId = const Value.absent(),
                Value<String> kind = const Value.absent(),
                Value<String?> parentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> icon = const Value.absent(),
                Value<int> sort = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalCategoriesCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                ledgerId: ledgerId,
                kind: kind,
                parentId: parentId,
                name: name,
                icon: icon,
                sort: sort,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String ledgerId,
                required String kind,
                Value<String?> parentId = const Value.absent(),
                required String name,
                required String icon,
                Value<int> sort = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                required String lastSeq,
                Value<int> rowid = const Value.absent(),
              }) => LocalCategoriesCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                ledgerId: ledgerId,
                kind: kind,
                parentId: parentId,
                name: name,
                icon: icon,
                sort: sort,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalCategoriesTable, LocalCategory>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalCategoriesTable,
                    LocalCategory
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalCategoriesTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalCategoriesTable,
      LocalCategory,
      $$LocalCategoriesTableFilterComposer,
      $$LocalCategoriesTableOrderingComposer,
      $$LocalCategoriesTableAnnotationComposer,
      $$LocalCategoriesTableCreateCompanionBuilder,
      $$LocalCategoriesTableUpdateCompanionBuilder,
      (
        LocalCategory,
        BaseReferences<_$CashewDatabase, $LocalCategoriesTable, LocalCategory>,
      ),
      LocalCategory,
      PrefetchHooks Function()
    >;
typedef $$LocalAccountsTableCreateCompanionBuilder =
    LocalAccountsCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String accountGroup,
      required String subType,
      required String iconKey,
      required String name,
      Value<String?> note,
      Value<bool> includeInNetWorth,
      Value<int> openingBalanceCent,
      Value<String?> openingEffectiveDate,
      Value<String> accountBalanceVersion,
      Value<int> sort,
      Value<int?> creditLimitCent,
      Value<int?> statementDay,
      Value<String?> dueDayRuleType,
      Value<int?> dueDayRuleValue,
      Value<String?> statementDayInclusion,
      Value<String?> debtBaselineState,
      Value<String?> baselineStatementDate,
      Value<int?> openingBilledDebtCent,
      Value<String?> archivedAt,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });
typedef $$LocalAccountsTableUpdateCompanionBuilder =
    LocalAccountsCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> accountGroup,
      Value<String> subType,
      Value<String> iconKey,
      Value<String> name,
      Value<String?> note,
      Value<bool> includeInNetWorth,
      Value<int> openingBalanceCent,
      Value<String?> openingEffectiveDate,
      Value<String> accountBalanceVersion,
      Value<int> sort,
      Value<int?> creditLimitCent,
      Value<int?> statementDay,
      Value<String?> dueDayRuleType,
      Value<int?> dueDayRuleValue,
      Value<String?> statementDayInclusion,
      Value<String?> debtBaselineState,
      Value<String?> baselineStatementDate,
      Value<int?> openingBilledDebtCent,
      Value<String?> archivedAt,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });

class $$LocalAccountsTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalAccountsTable> {
  $$LocalAccountsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountGroup => $composableBuilder(
    column: $table.accountGroup,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subType => $composableBuilder(
    column: $table.subType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get includeInNetWorth => $composableBuilder(
    column: $table.includeInNetWorth,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get openingBalanceCent => $composableBuilder(
    column: $table.openingBalanceCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get openingEffectiveDate => $composableBuilder(
    column: $table.openingEffectiveDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountBalanceVersion => $composableBuilder(
    column: $table.accountBalanceVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sort => $composableBuilder(
    column: $table.sort,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get creditLimitCent => $composableBuilder(
    column: $table.creditLimitCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dueDayRuleType => $composableBuilder(
    column: $table.dueDayRuleType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueDayRuleValue => $composableBuilder(
    column: $table.dueDayRuleValue,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get statementDayInclusion => $composableBuilder(
    column: $table.statementDayInclusion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get debtBaselineState => $composableBuilder(
    column: $table.debtBaselineState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baselineStatementDate => $composableBuilder(
    column: $table.baselineStatementDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get openingBilledDebtCent => $composableBuilder(
    column: $table.openingBilledDebtCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalAccountsTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalAccountsTable> {
  $$LocalAccountsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountGroup => $composableBuilder(
    column: $table.accountGroup,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subType => $composableBuilder(
    column: $table.subType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get includeInNetWorth => $composableBuilder(
    column: $table.includeInNetWorth,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get openingBalanceCent => $composableBuilder(
    column: $table.openingBalanceCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get openingEffectiveDate => $composableBuilder(
    column: $table.openingEffectiveDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountBalanceVersion => $composableBuilder(
    column: $table.accountBalanceVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sort => $composableBuilder(
    column: $table.sort,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get creditLimitCent => $composableBuilder(
    column: $table.creditLimitCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dueDayRuleType => $composableBuilder(
    column: $table.dueDayRuleType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueDayRuleValue => $composableBuilder(
    column: $table.dueDayRuleValue,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get statementDayInclusion => $composableBuilder(
    column: $table.statementDayInclusion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get debtBaselineState => $composableBuilder(
    column: $table.debtBaselineState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baselineStatementDate => $composableBuilder(
    column: $table.baselineStatementDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get openingBilledDebtCent => $composableBuilder(
    column: $table.openingBilledDebtCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalAccountsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalAccountsTable> {
  $$LocalAccountsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get accountGroup => $composableBuilder(
    column: $table.accountGroup,
    builder: (column) => column,
  );

  GeneratedColumn<String> get subType =>
      $composableBuilder(column: $table.subType, builder: (column) => column);

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<bool> get includeInNetWorth => $composableBuilder(
    column: $table.includeInNetWorth,
    builder: (column) => column,
  );

  GeneratedColumn<int> get openingBalanceCent => $composableBuilder(
    column: $table.openingBalanceCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get openingEffectiveDate => $composableBuilder(
    column: $table.openingEffectiveDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountBalanceVersion => $composableBuilder(
    column: $table.accountBalanceVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get sort =>
      $composableBuilder(column: $table.sort, builder: (column) => column);

  GeneratedColumn<int> get creditLimitCent => $composableBuilder(
    column: $table.creditLimitCent,
    builder: (column) => column,
  );

  GeneratedColumn<int> get statementDay => $composableBuilder(
    column: $table.statementDay,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dueDayRuleType => $composableBuilder(
    column: $table.dueDayRuleType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dueDayRuleValue => $composableBuilder(
    column: $table.dueDayRuleValue,
    builder: (column) => column,
  );

  GeneratedColumn<String> get statementDayInclusion => $composableBuilder(
    column: $table.statementDayInclusion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get debtBaselineState => $composableBuilder(
    column: $table.debtBaselineState,
    builder: (column) => column,
  );

  GeneratedColumn<String> get baselineStatementDate => $composableBuilder(
    column: $table.baselineStatementDate,
    builder: (column) => column,
  );

  GeneratedColumn<int> get openingBilledDebtCent => $composableBuilder(
    column: $table.openingBilledDebtCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);
}

class $$LocalAccountsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalAccountsTable,
          LocalAccount,
          $$LocalAccountsTableFilterComposer,
          $$LocalAccountsTableOrderingComposer,
          $$LocalAccountsTableAnnotationComposer,
          $$LocalAccountsTableCreateCompanionBuilder,
          $$LocalAccountsTableUpdateCompanionBuilder,
          (
            LocalAccount,
            BaseReferences<_$CashewDatabase, $LocalAccountsTable, LocalAccount>,
          ),
          LocalAccount,
          PrefetchHooks Function()
        > {
  $$LocalAccountsTableTableManager(
    _$CashewDatabase db,
    $LocalAccountsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalAccountsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalAccountsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalAccountsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> accountGroup = const Value.absent(),
                Value<String> subType = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<bool> includeInNetWorth = const Value.absent(),
                Value<int> openingBalanceCent = const Value.absent(),
                Value<String?> openingEffectiveDate = const Value.absent(),
                Value<String> accountBalanceVersion = const Value.absent(),
                Value<int> sort = const Value.absent(),
                Value<int?> creditLimitCent = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<String?> dueDayRuleType = const Value.absent(),
                Value<int?> dueDayRuleValue = const Value.absent(),
                Value<String?> statementDayInclusion = const Value.absent(),
                Value<String?> debtBaselineState = const Value.absent(),
                Value<String?> baselineStatementDate = const Value.absent(),
                Value<int?> openingBilledDebtCent = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountsCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                accountGroup: accountGroup,
                subType: subType,
                iconKey: iconKey,
                name: name,
                note: note,
                includeInNetWorth: includeInNetWorth,
                openingBalanceCent: openingBalanceCent,
                openingEffectiveDate: openingEffectiveDate,
                accountBalanceVersion: accountBalanceVersion,
                sort: sort,
                creditLimitCent: creditLimitCent,
                statementDay: statementDay,
                dueDayRuleType: dueDayRuleType,
                dueDayRuleValue: dueDayRuleValue,
                statementDayInclusion: statementDayInclusion,
                debtBaselineState: debtBaselineState,
                baselineStatementDate: baselineStatementDate,
                openingBilledDebtCent: openingBilledDebtCent,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String accountGroup,
                required String subType,
                required String iconKey,
                required String name,
                Value<String?> note = const Value.absent(),
                Value<bool> includeInNetWorth = const Value.absent(),
                Value<int> openingBalanceCent = const Value.absent(),
                Value<String?> openingEffectiveDate = const Value.absent(),
                Value<String> accountBalanceVersion = const Value.absent(),
                Value<int> sort = const Value.absent(),
                Value<int?> creditLimitCent = const Value.absent(),
                Value<int?> statementDay = const Value.absent(),
                Value<String?> dueDayRuleType = const Value.absent(),
                Value<int?> dueDayRuleValue = const Value.absent(),
                Value<String?> statementDayInclusion = const Value.absent(),
                Value<String?> debtBaselineState = const Value.absent(),
                Value<String?> baselineStatementDate = const Value.absent(),
                Value<int?> openingBilledDebtCent = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountsCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                accountGroup: accountGroup,
                subType: subType,
                iconKey: iconKey,
                name: name,
                note: note,
                includeInNetWorth: includeInNetWorth,
                openingBalanceCent: openingBalanceCent,
                openingEffectiveDate: openingEffectiveDate,
                accountBalanceVersion: accountBalanceVersion,
                sort: sort,
                creditLimitCent: creditLimitCent,
                statementDay: statementDay,
                dueDayRuleType: dueDayRuleType,
                dueDayRuleValue: dueDayRuleValue,
                statementDayInclusion: statementDayInclusion,
                debtBaselineState: debtBaselineState,
                baselineStatementDate: baselineStatementDate,
                openingBilledDebtCent: openingBilledDebtCent,
                archivedAt: archivedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalAccountsTable, LocalAccount>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalAccountsTable,
                    LocalAccount
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalAccountsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalAccountsTable,
      LocalAccount,
      $$LocalAccountsTableFilterComposer,
      $$LocalAccountsTableOrderingComposer,
      $$LocalAccountsTableAnnotationComposer,
      $$LocalAccountsTableCreateCompanionBuilder,
      $$LocalAccountsTableUpdateCompanionBuilder,
      (
        LocalAccount,
        BaseReferences<_$CashewDatabase, $LocalAccountsTable, LocalAccount>,
      ),
      LocalAccount,
      PrefetchHooks Function()
    >;
typedef $$LocalTransactionsTableCreateCompanionBuilder =
    LocalTransactionsCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String scope,
      required String ownerUserId,
      Value<String?> ledgerId,
      Value<bool> authorDetached,
      Value<bool> accountMasked,
      required String type,
      required int amountCent,
      Value<String?> accountId,
      Value<String?> toAccountId,
      Value<String?> categoryId,
      Value<String?> originalTransactionId,
      Value<String?> recurringTaskId,
      Value<String?> plannedOccurrence,
      Value<String?> savingPlanId,
      Value<String?> originLedgerId,
      Value<String?> originTransactionId,
      Value<String?> detachedLedgerName,
      Value<String?> detachedCategoryName,
      Value<String?> detachedAt,
      Value<String?> note,
      Value<String> source,
      Value<String?> importSourceId,
      required String bizDate,
      Value<String?> bizTime,
      required String createdBy,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });
typedef $$LocalTransactionsTableUpdateCompanionBuilder =
    LocalTransactionsCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> scope,
      Value<String> ownerUserId,
      Value<String?> ledgerId,
      Value<bool> authorDetached,
      Value<bool> accountMasked,
      Value<String> type,
      Value<int> amountCent,
      Value<String?> accountId,
      Value<String?> toAccountId,
      Value<String?> categoryId,
      Value<String?> originalTransactionId,
      Value<String?> recurringTaskId,
      Value<String?> plannedOccurrence,
      Value<String?> savingPlanId,
      Value<String?> originLedgerId,
      Value<String?> originTransactionId,
      Value<String?> detachedLedgerName,
      Value<String?> detachedCategoryName,
      Value<String?> detachedAt,
      Value<String?> note,
      Value<String> source,
      Value<String?> importSourceId,
      Value<String> bizDate,
      Value<String?> bizTime,
      Value<String> createdBy,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });

class $$LocalTransactionsTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalTransactionsTable> {
  $$LocalTransactionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get authorDetached => $composableBuilder(
    column: $table.authorDetached,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get accountMasked => $composableBuilder(
    column: $table.accountMasked,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get amountCent => $composableBuilder(
    column: $table.amountCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toAccountId => $composableBuilder(
    column: $table.toAccountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalTransactionId => $composableBuilder(
    column: $table.originalTransactionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recurringTaskId => $composableBuilder(
    column: $table.recurringTaskId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get plannedOccurrence => $composableBuilder(
    column: $table.plannedOccurrence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get savingPlanId => $composableBuilder(
    column: $table.savingPlanId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originLedgerId => $composableBuilder(
    column: $table.originLedgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originTransactionId => $composableBuilder(
    column: $table.originTransactionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detachedLedgerName => $composableBuilder(
    column: $table.detachedLedgerName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detachedCategoryName => $composableBuilder(
    column: $table.detachedCategoryName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detachedAt => $composableBuilder(
    column: $table.detachedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get importSourceId => $composableBuilder(
    column: $table.importSourceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bizDate => $composableBuilder(
    column: $table.bizDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bizTime => $composableBuilder(
    column: $table.bizTime,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalTransactionsTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalTransactionsTable> {
  $$LocalTransactionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get authorDetached => $composableBuilder(
    column: $table.authorDetached,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get accountMasked => $composableBuilder(
    column: $table.accountMasked,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get amountCent => $composableBuilder(
    column: $table.amountCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toAccountId => $composableBuilder(
    column: $table.toAccountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalTransactionId => $composableBuilder(
    column: $table.originalTransactionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recurringTaskId => $composableBuilder(
    column: $table.recurringTaskId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get plannedOccurrence => $composableBuilder(
    column: $table.plannedOccurrence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get savingPlanId => $composableBuilder(
    column: $table.savingPlanId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originLedgerId => $composableBuilder(
    column: $table.originLedgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originTransactionId => $composableBuilder(
    column: $table.originTransactionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detachedLedgerName => $composableBuilder(
    column: $table.detachedLedgerName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detachedCategoryName => $composableBuilder(
    column: $table.detachedCategoryName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detachedAt => $composableBuilder(
    column: $table.detachedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get importSourceId => $composableBuilder(
    column: $table.importSourceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bizDate => $composableBuilder(
    column: $table.bizDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bizTime => $composableBuilder(
    column: $table.bizTime,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalTransactionsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalTransactionsTable> {
  $$LocalTransactionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get ownerUserId => $composableBuilder(
    column: $table.ownerUserId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<bool> get authorDetached => $composableBuilder(
    column: $table.authorDetached,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get accountMasked => $composableBuilder(
    column: $table.accountMasked,
    builder: (column) => column,
  );

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<int> get amountCent => $composableBuilder(
    column: $table.amountCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get toAccountId => $composableBuilder(
    column: $table.toAccountId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get originalTransactionId => $composableBuilder(
    column: $table.originalTransactionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recurringTaskId => $composableBuilder(
    column: $table.recurringTaskId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get plannedOccurrence => $composableBuilder(
    column: $table.plannedOccurrence,
    builder: (column) => column,
  );

  GeneratedColumn<String> get savingPlanId => $composableBuilder(
    column: $table.savingPlanId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get originLedgerId => $composableBuilder(
    column: $table.originLedgerId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get originTransactionId => $composableBuilder(
    column: $table.originTransactionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get detachedLedgerName => $composableBuilder(
    column: $table.detachedLedgerName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get detachedCategoryName => $composableBuilder(
    column: $table.detachedCategoryName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get detachedAt => $composableBuilder(
    column: $table.detachedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get importSourceId => $composableBuilder(
    column: $table.importSourceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bizDate =>
      $composableBuilder(column: $table.bizDate, builder: (column) => column);

  GeneratedColumn<String> get bizTime =>
      $composableBuilder(column: $table.bizTime, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);
}

class $$LocalTransactionsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalTransactionsTable,
          LocalTransaction,
          $$LocalTransactionsTableFilterComposer,
          $$LocalTransactionsTableOrderingComposer,
          $$LocalTransactionsTableAnnotationComposer,
          $$LocalTransactionsTableCreateCompanionBuilder,
          $$LocalTransactionsTableUpdateCompanionBuilder,
          (
            LocalTransaction,
            BaseReferences<
              _$CashewDatabase,
              $LocalTransactionsTable,
              LocalTransaction
            >,
          ),
          LocalTransaction,
          PrefetchHooks Function()
        > {
  $$LocalTransactionsTableTableManager(
    _$CashewDatabase db,
    $LocalTransactionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalTransactionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalTransactionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalTransactionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String> ownerUserId = const Value.absent(),
                Value<String?> ledgerId = const Value.absent(),
                Value<bool> authorDetached = const Value.absent(),
                Value<bool> accountMasked = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<int> amountCent = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String?> toAccountId = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                Value<String?> originalTransactionId = const Value.absent(),
                Value<String?> recurringTaskId = const Value.absent(),
                Value<String?> plannedOccurrence = const Value.absent(),
                Value<String?> savingPlanId = const Value.absent(),
                Value<String?> originLedgerId = const Value.absent(),
                Value<String?> originTransactionId = const Value.absent(),
                Value<String?> detachedLedgerName = const Value.absent(),
                Value<String?> detachedCategoryName = const Value.absent(),
                Value<String?> detachedAt = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> importSourceId = const Value.absent(),
                Value<String> bizDate = const Value.absent(),
                Value<String?> bizTime = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalTransactionsCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                scope: scope,
                ownerUserId: ownerUserId,
                ledgerId: ledgerId,
                authorDetached: authorDetached,
                accountMasked: accountMasked,
                type: type,
                amountCent: amountCent,
                accountId: accountId,
                toAccountId: toAccountId,
                categoryId: categoryId,
                originalTransactionId: originalTransactionId,
                recurringTaskId: recurringTaskId,
                plannedOccurrence: plannedOccurrence,
                savingPlanId: savingPlanId,
                originLedgerId: originLedgerId,
                originTransactionId: originTransactionId,
                detachedLedgerName: detachedLedgerName,
                detachedCategoryName: detachedCategoryName,
                detachedAt: detachedAt,
                note: note,
                source: source,
                importSourceId: importSourceId,
                bizDate: bizDate,
                bizTime: bizTime,
                createdBy: createdBy,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String scope,
                required String ownerUserId,
                Value<String?> ledgerId = const Value.absent(),
                Value<bool> authorDetached = const Value.absent(),
                Value<bool> accountMasked = const Value.absent(),
                required String type,
                required int amountCent,
                Value<String?> accountId = const Value.absent(),
                Value<String?> toAccountId = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                Value<String?> originalTransactionId = const Value.absent(),
                Value<String?> recurringTaskId = const Value.absent(),
                Value<String?> plannedOccurrence = const Value.absent(),
                Value<String?> savingPlanId = const Value.absent(),
                Value<String?> originLedgerId = const Value.absent(),
                Value<String?> originTransactionId = const Value.absent(),
                Value<String?> detachedLedgerName = const Value.absent(),
                Value<String?> detachedCategoryName = const Value.absent(),
                Value<String?> detachedAt = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> importSourceId = const Value.absent(),
                required String bizDate,
                Value<String?> bizTime = const Value.absent(),
                required String createdBy,
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalTransactionsCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                scope: scope,
                ownerUserId: ownerUserId,
                ledgerId: ledgerId,
                authorDetached: authorDetached,
                accountMasked: accountMasked,
                type: type,
                amountCent: amountCent,
                accountId: accountId,
                toAccountId: toAccountId,
                categoryId: categoryId,
                originalTransactionId: originalTransactionId,
                recurringTaskId: recurringTaskId,
                plannedOccurrence: plannedOccurrence,
                savingPlanId: savingPlanId,
                originLedgerId: originLedgerId,
                originTransactionId: originTransactionId,
                detachedLedgerName: detachedLedgerName,
                detachedCategoryName: detachedCategoryName,
                detachedAt: detachedAt,
                note: note,
                source: source,
                importSourceId: importSourceId,
                bizDate: bizDate,
                bizTime: bizTime,
                createdBy: createdBy,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalTransactionsTable, LocalTransaction>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalTransactionsTable,
                    LocalTransaction
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalTransactionsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalTransactionsTable,
      LocalTransaction,
      $$LocalTransactionsTableFilterComposer,
      $$LocalTransactionsTableOrderingComposer,
      $$LocalTransactionsTableAnnotationComposer,
      $$LocalTransactionsTableCreateCompanionBuilder,
      $$LocalTransactionsTableUpdateCompanionBuilder,
      (
        LocalTransaction,
        BaseReferences<
          _$CashewDatabase,
          $LocalTransactionsTable,
          LocalTransaction
        >,
      ),
      LocalTransaction,
      PrefetchHooks Function()
    >;
typedef $$LocalRecurringTasksTableCreateCompanionBuilder =
    LocalRecurringTasksCompanion Function({
      required String instanceId,
      required String userId,
      required String id,
      Value<String?> ledgerId,
      Value<String?> categoryId,
      required String accountId,
      Value<String?> toAccountId,
      required String recordJson,
      Value<int> rowid,
    });
typedef $$LocalRecurringTasksTableUpdateCompanionBuilder =
    LocalRecurringTasksCompanion Function({
      Value<String> instanceId,
      Value<String> userId,
      Value<String> id,
      Value<String?> ledgerId,
      Value<String?> categoryId,
      Value<String> accountId,
      Value<String?> toAccountId,
      Value<String> recordJson,
      Value<int> rowid,
    });

class $$LocalRecurringTasksTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalRecurringTasksTable> {
  $$LocalRecurringTasksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get toAccountId => $composableBuilder(
    column: $table.toAccountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recordJson => $composableBuilder(
    column: $table.recordJson,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalRecurringTasksTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalRecurringTasksTable> {
  $$LocalRecurringTasksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get toAccountId => $composableBuilder(
    column: $table.toAccountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recordJson => $composableBuilder(
    column: $table.recordJson,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalRecurringTasksTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalRecurringTasksTable> {
  $$LocalRecurringTasksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<String> get categoryId => $composableBuilder(
    column: $table.categoryId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get toAccountId => $composableBuilder(
    column: $table.toAccountId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recordJson => $composableBuilder(
    column: $table.recordJson,
    builder: (column) => column,
  );
}

class $$LocalRecurringTasksTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalRecurringTasksTable,
          LocalRecurringTask,
          $$LocalRecurringTasksTableFilterComposer,
          $$LocalRecurringTasksTableOrderingComposer,
          $$LocalRecurringTasksTableAnnotationComposer,
          $$LocalRecurringTasksTableCreateCompanionBuilder,
          $$LocalRecurringTasksTableUpdateCompanionBuilder,
          (
            LocalRecurringTask,
            BaseReferences<
              _$CashewDatabase,
              $LocalRecurringTasksTable,
              LocalRecurringTask
            >,
          ),
          LocalRecurringTask,
          PrefetchHooks Function()
        > {
  $$LocalRecurringTasksTableTableManager(
    _$CashewDatabase db,
    $LocalRecurringTasksTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalRecurringTasksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalRecurringTasksTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalRecurringTasksTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> id = const Value.absent(),
                Value<String?> ledgerId = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<String?> toAccountId = const Value.absent(),
                Value<String> recordJson = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalRecurringTasksCompanion(
                instanceId: instanceId,
                userId: userId,
                id: id,
                ledgerId: ledgerId,
                categoryId: categoryId,
                accountId: accountId,
                toAccountId: toAccountId,
                recordJson: recordJson,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String instanceId,
                required String userId,
                required String id,
                Value<String?> ledgerId = const Value.absent(),
                Value<String?> categoryId = const Value.absent(),
                required String accountId,
                Value<String?> toAccountId = const Value.absent(),
                required String recordJson,
                Value<int> rowid = const Value.absent(),
              }) => LocalRecurringTasksCompanion.insert(
                instanceId: instanceId,
                userId: userId,
                id: id,
                ledgerId: ledgerId,
                categoryId: categoryId,
                accountId: accountId,
                toAccountId: toAccountId,
                recordJson: recordJson,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalRecurringTasksTable, LocalRecurringTask>(
                    table,
                  ),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalRecurringTasksTable,
                    LocalRecurringTask
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalRecurringTasksTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalRecurringTasksTable,
      LocalRecurringTask,
      $$LocalRecurringTasksTableFilterComposer,
      $$LocalRecurringTasksTableOrderingComposer,
      $$LocalRecurringTasksTableAnnotationComposer,
      $$LocalRecurringTasksTableCreateCompanionBuilder,
      $$LocalRecurringTasksTableUpdateCompanionBuilder,
      (
        LocalRecurringTask,
        BaseReferences<
          _$CashewDatabase,
          $LocalRecurringTasksTable,
          LocalRecurringTask
        >,
      ),
      LocalRecurringTask,
      PrefetchHooks Function()
    >;
typedef $$LocalSavingPlansTableCreateCompanionBuilder =
    LocalSavingPlansCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String name,
      Value<String> icon,
      required int targetAmountCent,
      Value<String?> accountId,
      required String startDate,
      Value<String?> endDate,
      Value<String> status,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });
typedef $$LocalSavingPlansTableUpdateCompanionBuilder =
    LocalSavingPlansCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> name,
      Value<String> icon,
      Value<int> targetAmountCent,
      Value<String?> accountId,
      Value<String> startDate,
      Value<String?> endDate,
      Value<String> status,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });

class $$LocalSavingPlansTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalSavingPlansTable> {
  $$LocalSavingPlansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get targetAmountCent => $composableBuilder(
    column: $table.targetAmountCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalSavingPlansTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalSavingPlansTable> {
  $$LocalSavingPlansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get icon => $composableBuilder(
    column: $table.icon,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get targetAmountCent => $composableBuilder(
    column: $table.targetAmountCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalSavingPlansTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalSavingPlansTable> {
  $$LocalSavingPlansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get icon =>
      $composableBuilder(column: $table.icon, builder: (column) => column);

  GeneratedColumn<int> get targetAmountCent => $composableBuilder(
    column: $table.targetAmountCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<String> get startDate =>
      $composableBuilder(column: $table.startDate, builder: (column) => column);

  GeneratedColumn<String> get endDate =>
      $composableBuilder(column: $table.endDate, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);
}

class $$LocalSavingPlansTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalSavingPlansTable,
          LocalSavingPlan,
          $$LocalSavingPlansTableFilterComposer,
          $$LocalSavingPlansTableOrderingComposer,
          $$LocalSavingPlansTableAnnotationComposer,
          $$LocalSavingPlansTableCreateCompanionBuilder,
          $$LocalSavingPlansTableUpdateCompanionBuilder,
          (
            LocalSavingPlan,
            BaseReferences<
              _$CashewDatabase,
              $LocalSavingPlansTable,
              LocalSavingPlan
            >,
          ),
          LocalSavingPlan,
          PrefetchHooks Function()
        > {
  $$LocalSavingPlansTableTableManager(
    _$CashewDatabase db,
    $LocalSavingPlansTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalSavingPlansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LocalSavingPlansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LocalSavingPlansTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> icon = const Value.absent(),
                Value<int> targetAmountCent = const Value.absent(),
                Value<String?> accountId = const Value.absent(),
                Value<String> startDate = const Value.absent(),
                Value<String?> endDate = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingPlansCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                name: name,
                icon: icon,
                targetAmountCent: targetAmountCent,
                accountId: accountId,
                startDate: startDate,
                endDate: endDate,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String name,
                Value<String> icon = const Value.absent(),
                required int targetAmountCent,
                Value<String?> accountId = const Value.absent(),
                required String startDate,
                Value<String?> endDate = const Value.absent(),
                Value<String> status = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalSavingPlansCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                name: name,
                icon: icon,
                targetAmountCent: targetAmountCent,
                accountId: accountId,
                startDate: startDate,
                endDate: endDate,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$LocalSavingPlansTable, LocalSavingPlan>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalSavingPlansTable,
                    LocalSavingPlan
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalSavingPlansTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalSavingPlansTable,
      LocalSavingPlan,
      $$LocalSavingPlansTableFilterComposer,
      $$LocalSavingPlansTableOrderingComposer,
      $$LocalSavingPlansTableAnnotationComposer,
      $$LocalSavingPlansTableCreateCompanionBuilder,
      $$LocalSavingPlansTableUpdateCompanionBuilder,
      (
        LocalSavingPlan,
        BaseReferences<
          _$CashewDatabase,
          $LocalSavingPlansTable,
          LocalSavingPlan
        >,
      ),
      LocalSavingPlan,
      PrefetchHooks Function()
    >;
typedef $$LocalAccountAdjustmentsTableCreateCompanionBuilder =
    LocalAccountAdjustmentsCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String accountId,
      required int deltaCent,
      required int targetBalanceCent,
      required String effectiveDate,
      Value<String?> reason,
      Value<String> baselineAccountVersion,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });
typedef $$LocalAccountAdjustmentsTableUpdateCompanionBuilder =
    LocalAccountAdjustmentsCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> accountId,
      Value<int> deltaCent,
      Value<int> targetBalanceCent,
      Value<String> effectiveDate,
      Value<String?> reason,
      Value<String> baselineAccountVersion,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });

class $$LocalAccountAdjustmentsTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalAccountAdjustmentsTable> {
  $$LocalAccountAdjustmentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deltaCent => $composableBuilder(
    column: $table.deltaCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get targetBalanceCent => $composableBuilder(
    column: $table.targetBalanceCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get effectiveDate => $composableBuilder(
    column: $table.effectiveDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baselineAccountVersion => $composableBuilder(
    column: $table.baselineAccountVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalAccountAdjustmentsTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalAccountAdjustmentsTable> {
  $$LocalAccountAdjustmentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deltaCent => $composableBuilder(
    column: $table.deltaCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get targetBalanceCent => $composableBuilder(
    column: $table.targetBalanceCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get effectiveDate => $composableBuilder(
    column: $table.effectiveDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baselineAccountVersion => $composableBuilder(
    column: $table.baselineAccountVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalAccountAdjustmentsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalAccountAdjustmentsTable> {
  $$LocalAccountAdjustmentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<int> get deltaCent =>
      $composableBuilder(column: $table.deltaCent, builder: (column) => column);

  GeneratedColumn<int> get targetBalanceCent => $composableBuilder(
    column: $table.targetBalanceCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get effectiveDate => $composableBuilder(
    column: $table.effectiveDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<String> get baselineAccountVersion => $composableBuilder(
    column: $table.baselineAccountVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);
}

class $$LocalAccountAdjustmentsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalAccountAdjustmentsTable,
          LocalAccountAdjustment,
          $$LocalAccountAdjustmentsTableFilterComposer,
          $$LocalAccountAdjustmentsTableOrderingComposer,
          $$LocalAccountAdjustmentsTableAnnotationComposer,
          $$LocalAccountAdjustmentsTableCreateCompanionBuilder,
          $$LocalAccountAdjustmentsTableUpdateCompanionBuilder,
          (
            LocalAccountAdjustment,
            BaseReferences<
              _$CashewDatabase,
              $LocalAccountAdjustmentsTable,
              LocalAccountAdjustment
            >,
          ),
          LocalAccountAdjustment,
          PrefetchHooks Function()
        > {
  $$LocalAccountAdjustmentsTableTableManager(
    _$CashewDatabase db,
    $LocalAccountAdjustmentsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalAccountAdjustmentsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalAccountAdjustmentsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalAccountAdjustmentsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<int> deltaCent = const Value.absent(),
                Value<int> targetBalanceCent = const Value.absent(),
                Value<String> effectiveDate = const Value.absent(),
                Value<String?> reason = const Value.absent(),
                Value<String> baselineAccountVersion = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountAdjustmentsCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                accountId: accountId,
                deltaCent: deltaCent,
                targetBalanceCent: targetBalanceCent,
                effectiveDate: effectiveDate,
                reason: reason,
                baselineAccountVersion: baselineAccountVersion,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String accountId,
                required int deltaCent,
                required int targetBalanceCent,
                required String effectiveDate,
                Value<String?> reason = const Value.absent(),
                Value<String> baselineAccountVersion = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountAdjustmentsCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                accountId: accountId,
                deltaCent: deltaCent,
                targetBalanceCent: targetBalanceCent,
                effectiveDate: effectiveDate,
                reason: reason,
                baselineAccountVersion: baselineAccountVersion,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalAccountAdjustmentsTable,
                    LocalAccountAdjustment
                  >(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalAccountAdjustmentsTable,
                    LocalAccountAdjustment
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalAccountAdjustmentsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalAccountAdjustmentsTable,
      LocalAccountAdjustment,
      $$LocalAccountAdjustmentsTableFilterComposer,
      $$LocalAccountAdjustmentsTableOrderingComposer,
      $$LocalAccountAdjustmentsTableAnnotationComposer,
      $$LocalAccountAdjustmentsTableCreateCompanionBuilder,
      $$LocalAccountAdjustmentsTableUpdateCompanionBuilder,
      (
        LocalAccountAdjustment,
        BaseReferences<
          _$CashewDatabase,
          $LocalAccountAdjustmentsTable,
          LocalAccountAdjustment
        >,
      ),
      LocalAccountAdjustment,
      PrefetchHooks Function()
    >;
typedef $$LocalAccountValuationsTableCreateCompanionBuilder =
    LocalAccountValuationsCompanion Function({
      required String id,
      required String instanceId,
      required String userId,
      required String accountId,
      required int deltaCent,
      required int targetBalanceCent,
      required String effectiveDate,
      Value<String?> reason,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });
typedef $$LocalAccountValuationsTableUpdateCompanionBuilder =
    LocalAccountValuationsCompanion Function({
      Value<String> id,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> accountId,
      Value<int> deltaCent,
      Value<int> targetBalanceCent,
      Value<String> effectiveDate,
      Value<String?> reason,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> lastSeq,
      Value<int> rowid,
    });

class $$LocalAccountValuationsTableFilterComposer
    extends Composer<_$CashewDatabase, $LocalAccountValuationsTable> {
  $$LocalAccountValuationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deltaCent => $composableBuilder(
    column: $table.deltaCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get targetBalanceCent => $composableBuilder(
    column: $table.targetBalanceCent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get effectiveDate => $composableBuilder(
    column: $table.effectiveDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LocalAccountValuationsTableOrderingComposer
    extends Composer<_$CashewDatabase, $LocalAccountValuationsTable> {
  $$LocalAccountValuationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountId => $composableBuilder(
    column: $table.accountId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deltaCent => $composableBuilder(
    column: $table.deltaCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get targetBalanceCent => $composableBuilder(
    column: $table.targetBalanceCent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get effectiveDate => $composableBuilder(
    column: $table.effectiveDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reason => $composableBuilder(
    column: $table.reason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSeq => $composableBuilder(
    column: $table.lastSeq,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LocalAccountValuationsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $LocalAccountValuationsTable> {
  $$LocalAccountValuationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get accountId =>
      $composableBuilder(column: $table.accountId, builder: (column) => column);

  GeneratedColumn<int> get deltaCent =>
      $composableBuilder(column: $table.deltaCent, builder: (column) => column);

  GeneratedColumn<int> get targetBalanceCent => $composableBuilder(
    column: $table.targetBalanceCent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get effectiveDate => $composableBuilder(
    column: $table.effectiveDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get lastSeq =>
      $composableBuilder(column: $table.lastSeq, builder: (column) => column);
}

class $$LocalAccountValuationsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $LocalAccountValuationsTable,
          LocalAccountValuation,
          $$LocalAccountValuationsTableFilterComposer,
          $$LocalAccountValuationsTableOrderingComposer,
          $$LocalAccountValuationsTableAnnotationComposer,
          $$LocalAccountValuationsTableCreateCompanionBuilder,
          $$LocalAccountValuationsTableUpdateCompanionBuilder,
          (
            LocalAccountValuation,
            BaseReferences<
              _$CashewDatabase,
              $LocalAccountValuationsTable,
              LocalAccountValuation
            >,
          ),
          LocalAccountValuation,
          PrefetchHooks Function()
        > {
  $$LocalAccountValuationsTableTableManager(
    _$CashewDatabase db,
    $LocalAccountValuationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LocalAccountValuationsTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$LocalAccountValuationsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$LocalAccountValuationsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> accountId = const Value.absent(),
                Value<int> deltaCent = const Value.absent(),
                Value<int> targetBalanceCent = const Value.absent(),
                Value<String> effectiveDate = const Value.absent(),
                Value<String?> reason = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountValuationsCompanion(
                id: id,
                instanceId: instanceId,
                userId: userId,
                accountId: accountId,
                deltaCent: deltaCent,
                targetBalanceCent: targetBalanceCent,
                effectiveDate: effectiveDate,
                reason: reason,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String instanceId,
                required String userId,
                required String accountId,
                required int deltaCent,
                required int targetBalanceCent,
                required String effectiveDate,
                Value<String?> reason = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<String> lastSeq = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LocalAccountValuationsCompanion.insert(
                id: id,
                instanceId: instanceId,
                userId: userId,
                accountId: accountId,
                deltaCent: deltaCent,
                targetBalanceCent: targetBalanceCent,
                effectiveDate: effectiveDate,
                reason: reason,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lastSeq: lastSeq,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $LocalAccountValuationsTable,
                    LocalAccountValuation
                  >(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $LocalAccountValuationsTable,
                    LocalAccountValuation
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LocalAccountValuationsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $LocalAccountValuationsTable,
      LocalAccountValuation,
      $$LocalAccountValuationsTableFilterComposer,
      $$LocalAccountValuationsTableOrderingComposer,
      $$LocalAccountValuationsTableAnnotationComposer,
      $$LocalAccountValuationsTableCreateCompanionBuilder,
      $$LocalAccountValuationsTableUpdateCompanionBuilder,
      (
        LocalAccountValuation,
        BaseReferences<
          _$CashewDatabase,
          $LocalAccountValuationsTable,
          LocalAccountValuation
        >,
      ),
      LocalAccountValuation,
      PrefetchHooks Function()
    >;
typedef $$OutboxMutationsTableCreateCompanionBuilder =
    OutboxMutationsCompanion Function({
      required String mutationId,
      required String instanceId,
      required String userId,
      required String scope,
      required String entityType,
      required String operation,
      required String entityId,
      Value<String?> ledgerId,
      Value<String> dependsOnJson,
      required String payloadJson,
      Value<String> payloadHash,
      Value<String?> membershipEpoch,
      Value<String?> contentEpoch,
      Value<String?> baseSeq,
      Value<int> retryCount,
      Value<String?> lastErrorCode,
      Value<String> status,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$OutboxMutationsTableUpdateCompanionBuilder =
    OutboxMutationsCompanion Function({
      Value<String> mutationId,
      Value<String> instanceId,
      Value<String> userId,
      Value<String> scope,
      Value<String> entityType,
      Value<String> operation,
      Value<String> entityId,
      Value<String?> ledgerId,
      Value<String> dependsOnJson,
      Value<String> payloadJson,
      Value<String> payloadHash,
      Value<String?> membershipEpoch,
      Value<String?> contentEpoch,
      Value<String?> baseSeq,
      Value<int> retryCount,
      Value<String?> lastErrorCode,
      Value<String> status,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$OutboxMutationsTableFilterComposer
    extends Composer<_$CashewDatabase, $OutboxMutationsTable> {
  $$OutboxMutationsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get mutationId => $composableBuilder(
    column: $table.mutationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dependsOnJson => $composableBuilder(
    column: $table.dependsOnJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get baseSeq => $composableBuilder(
    column: $table.baseSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$OutboxMutationsTableOrderingComposer
    extends Composer<_$CashewDatabase, $OutboxMutationsTable> {
  $$OutboxMutationsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get mutationId => $composableBuilder(
    column: $table.mutationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dependsOnJson => $composableBuilder(
    column: $table.dependsOnJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get baseSeq => $composableBuilder(
    column: $table.baseSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$OutboxMutationsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $OutboxMutationsTable> {
  $$OutboxMutationsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get mutationId => $composableBuilder(
    column: $table.mutationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get operation =>
      $composableBuilder(column: $table.operation, builder: (column) => column);

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<String> get dependsOnJson => $composableBuilder(
    column: $table.dependsOnJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get payloadHash => $composableBuilder(
    column: $table.payloadHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get membershipEpoch => $composableBuilder(
    column: $table.membershipEpoch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contentEpoch => $composableBuilder(
    column: $table.contentEpoch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get baseSeq =>
      $composableBuilder(column: $table.baseSeq, builder: (column) => column);

  GeneratedColumn<int> get retryCount => $composableBuilder(
    column: $table.retryCount,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastErrorCode => $composableBuilder(
    column: $table.lastErrorCode,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$OutboxMutationsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $OutboxMutationsTable,
          OutboxMutation,
          $$OutboxMutationsTableFilterComposer,
          $$OutboxMutationsTableOrderingComposer,
          $$OutboxMutationsTableAnnotationComposer,
          $$OutboxMutationsTableCreateCompanionBuilder,
          $$OutboxMutationsTableUpdateCompanionBuilder,
          (
            OutboxMutation,
            BaseReferences<
              _$CashewDatabase,
              $OutboxMutationsTable,
              OutboxMutation
            >,
          ),
          OutboxMutation,
          PrefetchHooks Function()
        > {
  $$OutboxMutationsTableTableManager(
    _$CashewDatabase db,
    $OutboxMutationsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$OutboxMutationsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$OutboxMutationsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$OutboxMutationsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> mutationId = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> operation = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<String?> ledgerId = const Value.absent(),
                Value<String> dependsOnJson = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> payloadHash = const Value.absent(),
                Value<String?> membershipEpoch = const Value.absent(),
                Value<String?> contentEpoch = const Value.absent(),
                Value<String?> baseSeq = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => OutboxMutationsCompanion(
                mutationId: mutationId,
                instanceId: instanceId,
                userId: userId,
                scope: scope,
                entityType: entityType,
                operation: operation,
                entityId: entityId,
                ledgerId: ledgerId,
                dependsOnJson: dependsOnJson,
                payloadJson: payloadJson,
                payloadHash: payloadHash,
                membershipEpoch: membershipEpoch,
                contentEpoch: contentEpoch,
                baseSeq: baseSeq,
                retryCount: retryCount,
                lastErrorCode: lastErrorCode,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String mutationId,
                required String instanceId,
                required String userId,
                required String scope,
                required String entityType,
                required String operation,
                required String entityId,
                Value<String?> ledgerId = const Value.absent(),
                Value<String> dependsOnJson = const Value.absent(),
                required String payloadJson,
                Value<String> payloadHash = const Value.absent(),
                Value<String?> membershipEpoch = const Value.absent(),
                Value<String?> contentEpoch = const Value.absent(),
                Value<String?> baseSeq = const Value.absent(),
                Value<int> retryCount = const Value.absent(),
                Value<String?> lastErrorCode = const Value.absent(),
                Value<String> status = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => OutboxMutationsCompanion.insert(
                mutationId: mutationId,
                instanceId: instanceId,
                userId: userId,
                scope: scope,
                entityType: entityType,
                operation: operation,
                entityId: entityId,
                ledgerId: ledgerId,
                dependsOnJson: dependsOnJson,
                payloadJson: payloadJson,
                payloadHash: payloadHash,
                membershipEpoch: membershipEpoch,
                contentEpoch: contentEpoch,
                baseSeq: baseSeq,
                retryCount: retryCount,
                lastErrorCode: lastErrorCode,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$OutboxMutationsTable, OutboxMutation>(table),
                  BaseReferences<
                    _$CashewDatabase,
                    $OutboxMutationsTable,
                    OutboxMutation
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$OutboxMutationsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $OutboxMutationsTable,
      OutboxMutation,
      $$OutboxMutationsTableFilterComposer,
      $$OutboxMutationsTableOrderingComposer,
      $$OutboxMutationsTableAnnotationComposer,
      $$OutboxMutationsTableCreateCompanionBuilder,
      $$OutboxMutationsTableUpdateCompanionBuilder,
      (
        OutboxMutation,
        BaseReferences<_$CashewDatabase, $OutboxMutationsTable, OutboxMutation>,
      ),
      OutboxMutation,
      PrefetchHooks Function()
    >;
typedef $$SyncConflictDraftsTableCreateCompanionBuilder =
    SyncConflictDraftsCompanion Function({
      required String draftId,
      required String instanceId,
      required String userId,
      Value<String?> originalMutationId,
      required String category,
      required String scope,
      required String entityType,
      required String operation,
      required String entityId,
      Value<String?> ledgerId,
      required String localPayloadJson,
      Value<String?> serverRecordJson,
      Value<bool> serverDeleted,
      Value<String?> serverLatestSeq,
      required String errorCode,
      required String errorMessage,
      Value<bool> retryable,
      Value<String> status,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$SyncConflictDraftsTableUpdateCompanionBuilder =
    SyncConflictDraftsCompanion Function({
      Value<String> draftId,
      Value<String> instanceId,
      Value<String> userId,
      Value<String?> originalMutationId,
      Value<String> category,
      Value<String> scope,
      Value<String> entityType,
      Value<String> operation,
      Value<String> entityId,
      Value<String?> ledgerId,
      Value<String> localPayloadJson,
      Value<String?> serverRecordJson,
      Value<bool> serverDeleted,
      Value<String?> serverLatestSeq,
      Value<String> errorCode,
      Value<String> errorMessage,
      Value<bool> retryable,
      Value<String> status,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$SyncConflictDraftsTableFilterComposer
    extends Composer<_$CashewDatabase, $SyncConflictDraftsTable> {
  $$SyncConflictDraftsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get draftId => $composableBuilder(
    column: $table.draftId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalMutationId => $composableBuilder(
    column: $table.originalMutationId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localPayloadJson => $composableBuilder(
    column: $table.localPayloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serverRecordJson => $composableBuilder(
    column: $table.serverRecordJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get serverDeleted => $composableBuilder(
    column: $table.serverDeleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get serverLatestSeq => $composableBuilder(
    column: $table.serverLatestSeq,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorCode => $composableBuilder(
    column: $table.errorCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get retryable => $composableBuilder(
    column: $table.retryable,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncConflictDraftsTableOrderingComposer
    extends Composer<_$CashewDatabase, $SyncConflictDraftsTable> {
  $$SyncConflictDraftsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get draftId => $composableBuilder(
    column: $table.draftId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalMutationId => $composableBuilder(
    column: $table.originalMutationId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get category => $composableBuilder(
    column: $table.category,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get scope => $composableBuilder(
    column: $table.scope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ledgerId => $composableBuilder(
    column: $table.ledgerId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localPayloadJson => $composableBuilder(
    column: $table.localPayloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serverRecordJson => $composableBuilder(
    column: $table.serverRecordJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get serverDeleted => $composableBuilder(
    column: $table.serverDeleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get serverLatestSeq => $composableBuilder(
    column: $table.serverLatestSeq,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorCode => $composableBuilder(
    column: $table.errorCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get retryable => $composableBuilder(
    column: $table.retryable,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncConflictDraftsTableAnnotationComposer
    extends Composer<_$CashewDatabase, $SyncConflictDraftsTable> {
  $$SyncConflictDraftsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get draftId =>
      $composableBuilder(column: $table.draftId, builder: (column) => column);

  GeneratedColumn<String> get instanceId => $composableBuilder(
    column: $table.instanceId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get originalMutationId => $composableBuilder(
    column: $table.originalMutationId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get category =>
      $composableBuilder(column: $table.category, builder: (column) => column);

  GeneratedColumn<String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get operation =>
      $composableBuilder(column: $table.operation, builder: (column) => column);

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get ledgerId =>
      $composableBuilder(column: $table.ledgerId, builder: (column) => column);

  GeneratedColumn<String> get localPayloadJson => $composableBuilder(
    column: $table.localPayloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get serverRecordJson => $composableBuilder(
    column: $table.serverRecordJson,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get serverDeleted => $composableBuilder(
    column: $table.serverDeleted,
    builder: (column) => column,
  );

  GeneratedColumn<String> get serverLatestSeq => $composableBuilder(
    column: $table.serverLatestSeq,
    builder: (column) => column,
  );

  GeneratedColumn<String> get errorCode =>
      $composableBuilder(column: $table.errorCode, builder: (column) => column);

  GeneratedColumn<String> get errorMessage => $composableBuilder(
    column: $table.errorMessage,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get retryable =>
      $composableBuilder(column: $table.retryable, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$SyncConflictDraftsTableTableManager
    extends
        RootTableManager<
          _$CashewDatabase,
          $SyncConflictDraftsTable,
          SyncConflictDraft,
          $$SyncConflictDraftsTableFilterComposer,
          $$SyncConflictDraftsTableOrderingComposer,
          $$SyncConflictDraftsTableAnnotationComposer,
          $$SyncConflictDraftsTableCreateCompanionBuilder,
          $$SyncConflictDraftsTableUpdateCompanionBuilder,
          (
            SyncConflictDraft,
            BaseReferences<
              _$CashewDatabase,
              $SyncConflictDraftsTable,
              SyncConflictDraft
            >,
          ),
          SyncConflictDraft,
          PrefetchHooks Function()
        > {
  $$SyncConflictDraftsTableTableManager(
    _$CashewDatabase db,
    $SyncConflictDraftsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncConflictDraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncConflictDraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncConflictDraftsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> draftId = const Value.absent(),
                Value<String> instanceId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String?> originalMutationId = const Value.absent(),
                Value<String> category = const Value.absent(),
                Value<String> scope = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> operation = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<String?> ledgerId = const Value.absent(),
                Value<String> localPayloadJson = const Value.absent(),
                Value<String?> serverRecordJson = const Value.absent(),
                Value<bool> serverDeleted = const Value.absent(),
                Value<String?> serverLatestSeq = const Value.absent(),
                Value<String> errorCode = const Value.absent(),
                Value<String> errorMessage = const Value.absent(),
                Value<bool> retryable = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncConflictDraftsCompanion(
                draftId: draftId,
                instanceId: instanceId,
                userId: userId,
                originalMutationId: originalMutationId,
                category: category,
                scope: scope,
                entityType: entityType,
                operation: operation,
                entityId: entityId,
                ledgerId: ledgerId,
                localPayloadJson: localPayloadJson,
                serverRecordJson: serverRecordJson,
                serverDeleted: serverDeleted,
                serverLatestSeq: serverLatestSeq,
                errorCode: errorCode,
                errorMessage: errorMessage,
                retryable: retryable,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String draftId,
                required String instanceId,
                required String userId,
                Value<String?> originalMutationId = const Value.absent(),
                required String category,
                required String scope,
                required String entityType,
                required String operation,
                required String entityId,
                Value<String?> ledgerId = const Value.absent(),
                required String localPayloadJson,
                Value<String?> serverRecordJson = const Value.absent(),
                Value<bool> serverDeleted = const Value.absent(),
                Value<String?> serverLatestSeq = const Value.absent(),
                required String errorCode,
                required String errorMessage,
                Value<bool> retryable = const Value.absent(),
                Value<String> status = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => SyncConflictDraftsCompanion.insert(
                draftId: draftId,
                instanceId: instanceId,
                userId: userId,
                originalMutationId: originalMutationId,
                category: category,
                scope: scope,
                entityType: entityType,
                operation: operation,
                entityId: entityId,
                ledgerId: ledgerId,
                localPayloadJson: localPayloadJson,
                serverRecordJson: serverRecordJson,
                serverDeleted: serverDeleted,
                serverLatestSeq: serverLatestSeq,
                errorCode: errorCode,
                errorMessage: errorMessage,
                retryable: retryable,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncConflictDraftsTable, SyncConflictDraft>(
                    table,
                  ),
                  BaseReferences<
                    _$CashewDatabase,
                    $SyncConflictDraftsTable,
                    SyncConflictDraft
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncConflictDraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$CashewDatabase,
      $SyncConflictDraftsTable,
      SyncConflictDraft,
      $$SyncConflictDraftsTableFilterComposer,
      $$SyncConflictDraftsTableOrderingComposer,
      $$SyncConflictDraftsTableAnnotationComposer,
      $$SyncConflictDraftsTableCreateCompanionBuilder,
      $$SyncConflictDraftsTableUpdateCompanionBuilder,
      (
        SyncConflictDraft,
        BaseReferences<
          _$CashewDatabase,
          $SyncConflictDraftsTable,
          SyncConflictDraft
        >,
      ),
      SyncConflictDraft,
      PrefetchHooks Function()
    >;

class $CashewDatabaseManager {
  final _$CashewDatabase _db;
  $CashewDatabaseManager(this._db);
  $$LocalPreferencesTableTableManager get localPreferences =>
      $$LocalPreferencesTableTableManager(_db, _db.localPreferences);
  $$ServerSessionsTableTableManager get serverSessions =>
      $$ServerSessionsTableTableManager(_db, _db.serverSessions);
  $$SyncCursorsTableTableManager get syncCursors =>
      $$SyncCursorsTableTableManager(_db, _db.syncCursors);
  $$LocalLedgersTableTableManager get localLedgers =>
      $$LocalLedgersTableTableManager(_db, _db.localLedgers);
  $$LocalLedgerBoundAccountsTableTableManager get localLedgerBoundAccounts =>
      $$LocalLedgerBoundAccountsTableTableManager(
        _db,
        _db.localLedgerBoundAccounts,
      );
  $$LocalCategoriesTableTableManager get localCategories =>
      $$LocalCategoriesTableTableManager(_db, _db.localCategories);
  $$LocalAccountsTableTableManager get localAccounts =>
      $$LocalAccountsTableTableManager(_db, _db.localAccounts);
  $$LocalTransactionsTableTableManager get localTransactions =>
      $$LocalTransactionsTableTableManager(_db, _db.localTransactions);
  $$LocalRecurringTasksTableTableManager get localRecurringTasks =>
      $$LocalRecurringTasksTableTableManager(_db, _db.localRecurringTasks);
  $$LocalSavingPlansTableTableManager get localSavingPlans =>
      $$LocalSavingPlansTableTableManager(_db, _db.localSavingPlans);
  $$LocalAccountAdjustmentsTableTableManager get localAccountAdjustments =>
      $$LocalAccountAdjustmentsTableTableManager(
        _db,
        _db.localAccountAdjustments,
      );
  $$LocalAccountValuationsTableTableManager get localAccountValuations =>
      $$LocalAccountValuationsTableTableManager(
        _db,
        _db.localAccountValuations,
      );
  $$OutboxMutationsTableTableManager get outboxMutations =>
      $$OutboxMutationsTableTableManager(_db, _db.outboxMutations);
  $$SyncConflictDraftsTableTableManager get syncConflictDrafts =>
      $$SyncConflictDraftsTableTableManager(_db, _db.syncConflictDrafts);
}
