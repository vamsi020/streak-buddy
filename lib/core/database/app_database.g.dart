// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $IdentityProfilesTable extends IdentityProfiles
    with TableInfo<$IdentityProfilesTable, IdentityProfileRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $IdentityProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _anonymousIdMeta = const VerificationMeta(
    'anonymousId',
  );
  @override
  late final GeneratedColumn<String> anonymousId = GeneratedColumn<String>(
    'anonymous_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _publicKeyB64Meta = const VerificationMeta(
    'publicKeyB64',
  );
  @override
  late final GeneratedColumn<String> publicKeyB64 = GeneratedColumn<String>(
    'public_key_b64',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _publicKeyFingerprintMeta =
      const VerificationMeta('publicKeyFingerprint');
  @override
  late final GeneratedColumn<String> publicKeyFingerprint =
      GeneratedColumn<String>(
        'public_key_fingerprint',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      );
  static const VerificationMeta _displayHandleMeta = const VerificationMeta(
    'displayHandle',
  );
  @override
  late final GeneratedColumn<String> displayHandle = GeneratedColumn<String>(
    'display_handle',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _disclosureAcknowledgedAtMeta =
      const VerificationMeta('disclosureAcknowledgedAt');
  @override
  late final GeneratedColumn<String> disclosureAcknowledgedAt =
      GeneratedColumn<String>(
        'disclosure_acknowledged_at',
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    anonymousId,
    publicKeyB64,
    publicKeyFingerprint,
    displayHandle,
    disclosureAcknowledgedAt,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'identity_profile';
  @override
  VerificationContext validateIntegrity(
    Insertable<IdentityProfileRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('anonymous_id')) {
      context.handle(
        _anonymousIdMeta,
        anonymousId.isAcceptableOrUnknown(
          data['anonymous_id']!,
          _anonymousIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_anonymousIdMeta);
    }
    if (data.containsKey('public_key_b64')) {
      context.handle(
        _publicKeyB64Meta,
        publicKeyB64.isAcceptableOrUnknown(
          data['public_key_b64']!,
          _publicKeyB64Meta,
        ),
      );
    } else if (isInserting) {
      context.missing(_publicKeyB64Meta);
    }
    if (data.containsKey('public_key_fingerprint')) {
      context.handle(
        _publicKeyFingerprintMeta,
        publicKeyFingerprint.isAcceptableOrUnknown(
          data['public_key_fingerprint']!,
          _publicKeyFingerprintMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_publicKeyFingerprintMeta);
    }
    if (data.containsKey('display_handle')) {
      context.handle(
        _displayHandleMeta,
        displayHandle.isAcceptableOrUnknown(
          data['display_handle']!,
          _displayHandleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_displayHandleMeta);
    }
    if (data.containsKey('disclosure_acknowledged_at')) {
      context.handle(
        _disclosureAcknowledgedAtMeta,
        disclosureAcknowledgedAt.isAcceptableOrUnknown(
          data['disclosure_acknowledged_at']!,
          _disclosureAcknowledgedAtMeta,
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  IdentityProfileRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return IdentityProfileRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      anonymousId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}anonymous_id'],
      )!,
      publicKeyB64: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}public_key_b64'],
      )!,
      publicKeyFingerprint: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}public_key_fingerprint'],
      )!,
      displayHandle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_handle'],
      )!,
      disclosureAcknowledgedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}disclosure_acknowledged_at'],
      ),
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
  $IdentityProfilesTable createAlias(String alias) {
    return $IdentityProfilesTable(attachedDatabase, alias);
  }
}

class IdentityProfileRow extends DataClass
    implements Insertable<IdentityProfileRow> {
  final String id;
  final String anonymousId;
  final String publicKeyB64;
  final String publicKeyFingerprint;
  final String displayHandle;
  final String? disclosureAcknowledgedAt;
  final String createdAt;
  final String updatedAt;
  const IdentityProfileRow({
    required this.id,
    required this.anonymousId,
    required this.publicKeyB64,
    required this.publicKeyFingerprint,
    required this.displayHandle,
    this.disclosureAcknowledgedAt,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['anonymous_id'] = Variable<String>(anonymousId);
    map['public_key_b64'] = Variable<String>(publicKeyB64);
    map['public_key_fingerprint'] = Variable<String>(publicKeyFingerprint);
    map['display_handle'] = Variable<String>(displayHandle);
    if (!nullToAbsent || disclosureAcknowledgedAt != null) {
      map['disclosure_acknowledged_at'] = Variable<String>(
        disclosureAcknowledgedAt,
      );
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  IdentityProfilesCompanion toCompanion(bool nullToAbsent) {
    return IdentityProfilesCompanion(
      id: Value(id),
      anonymousId: Value(anonymousId),
      publicKeyB64: Value(publicKeyB64),
      publicKeyFingerprint: Value(publicKeyFingerprint),
      displayHandle: Value(displayHandle),
      disclosureAcknowledgedAt: disclosureAcknowledgedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(disclosureAcknowledgedAt),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory IdentityProfileRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return IdentityProfileRow(
      id: serializer.fromJson<String>(json['id']),
      anonymousId: serializer.fromJson<String>(json['anonymousId']),
      publicKeyB64: serializer.fromJson<String>(json['publicKeyB64']),
      publicKeyFingerprint: serializer.fromJson<String>(
        json['publicKeyFingerprint'],
      ),
      displayHandle: serializer.fromJson<String>(json['displayHandle']),
      disclosureAcknowledgedAt: serializer.fromJson<String?>(
        json['disclosureAcknowledgedAt'],
      ),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'anonymousId': serializer.toJson<String>(anonymousId),
      'publicKeyB64': serializer.toJson<String>(publicKeyB64),
      'publicKeyFingerprint': serializer.toJson<String>(publicKeyFingerprint),
      'displayHandle': serializer.toJson<String>(displayHandle),
      'disclosureAcknowledgedAt': serializer.toJson<String?>(
        disclosureAcknowledgedAt,
      ),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  IdentityProfileRow copyWith({
    String? id,
    String? anonymousId,
    String? publicKeyB64,
    String? publicKeyFingerprint,
    String? displayHandle,
    Value<String?> disclosureAcknowledgedAt = const Value.absent(),
    String? createdAt,
    String? updatedAt,
  }) => IdentityProfileRow(
    id: id ?? this.id,
    anonymousId: anonymousId ?? this.anonymousId,
    publicKeyB64: publicKeyB64 ?? this.publicKeyB64,
    publicKeyFingerprint: publicKeyFingerprint ?? this.publicKeyFingerprint,
    displayHandle: displayHandle ?? this.displayHandle,
    disclosureAcknowledgedAt: disclosureAcknowledgedAt.present
        ? disclosureAcknowledgedAt.value
        : this.disclosureAcknowledgedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  IdentityProfileRow copyWithCompanion(IdentityProfilesCompanion data) {
    return IdentityProfileRow(
      id: data.id.present ? data.id.value : this.id,
      anonymousId: data.anonymousId.present
          ? data.anonymousId.value
          : this.anonymousId,
      publicKeyB64: data.publicKeyB64.present
          ? data.publicKeyB64.value
          : this.publicKeyB64,
      publicKeyFingerprint: data.publicKeyFingerprint.present
          ? data.publicKeyFingerprint.value
          : this.publicKeyFingerprint,
      displayHandle: data.displayHandle.present
          ? data.displayHandle.value
          : this.displayHandle,
      disclosureAcknowledgedAt: data.disclosureAcknowledgedAt.present
          ? data.disclosureAcknowledgedAt.value
          : this.disclosureAcknowledgedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('IdentityProfileRow(')
          ..write('id: $id, ')
          ..write('anonymousId: $anonymousId, ')
          ..write('publicKeyB64: $publicKeyB64, ')
          ..write('publicKeyFingerprint: $publicKeyFingerprint, ')
          ..write('displayHandle: $displayHandle, ')
          ..write('disclosureAcknowledgedAt: $disclosureAcknowledgedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    anonymousId,
    publicKeyB64,
    publicKeyFingerprint,
    displayHandle,
    disclosureAcknowledgedAt,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is IdentityProfileRow &&
          other.id == this.id &&
          other.anonymousId == this.anonymousId &&
          other.publicKeyB64 == this.publicKeyB64 &&
          other.publicKeyFingerprint == this.publicKeyFingerprint &&
          other.displayHandle == this.displayHandle &&
          other.disclosureAcknowledgedAt == this.disclosureAcknowledgedAt &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class IdentityProfilesCompanion extends UpdateCompanion<IdentityProfileRow> {
  final Value<String> id;
  final Value<String> anonymousId;
  final Value<String> publicKeyB64;
  final Value<String> publicKeyFingerprint;
  final Value<String> displayHandle;
  final Value<String?> disclosureAcknowledgedAt;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const IdentityProfilesCompanion({
    this.id = const Value.absent(),
    this.anonymousId = const Value.absent(),
    this.publicKeyB64 = const Value.absent(),
    this.publicKeyFingerprint = const Value.absent(),
    this.displayHandle = const Value.absent(),
    this.disclosureAcknowledgedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  IdentityProfilesCompanion.insert({
    required String id,
    required String anonymousId,
    required String publicKeyB64,
    required String publicKeyFingerprint,
    required String displayHandle,
    this.disclosureAcknowledgedAt = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       anonymousId = Value(anonymousId),
       publicKeyB64 = Value(publicKeyB64),
       publicKeyFingerprint = Value(publicKeyFingerprint),
       displayHandle = Value(displayHandle),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<IdentityProfileRow> custom({
    Expression<String>? id,
    Expression<String>? anonymousId,
    Expression<String>? publicKeyB64,
    Expression<String>? publicKeyFingerprint,
    Expression<String>? displayHandle,
    Expression<String>? disclosureAcknowledgedAt,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (anonymousId != null) 'anonymous_id': anonymousId,
      if (publicKeyB64 != null) 'public_key_b64': publicKeyB64,
      if (publicKeyFingerprint != null)
        'public_key_fingerprint': publicKeyFingerprint,
      if (displayHandle != null) 'display_handle': displayHandle,
      if (disclosureAcknowledgedAt != null)
        'disclosure_acknowledged_at': disclosureAcknowledgedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  IdentityProfilesCompanion copyWith({
    Value<String>? id,
    Value<String>? anonymousId,
    Value<String>? publicKeyB64,
    Value<String>? publicKeyFingerprint,
    Value<String>? displayHandle,
    Value<String?>? disclosureAcknowledgedAt,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return IdentityProfilesCompanion(
      id: id ?? this.id,
      anonymousId: anonymousId ?? this.anonymousId,
      publicKeyB64: publicKeyB64 ?? this.publicKeyB64,
      publicKeyFingerprint: publicKeyFingerprint ?? this.publicKeyFingerprint,
      displayHandle: displayHandle ?? this.displayHandle,
      disclosureAcknowledgedAt:
          disclosureAcknowledgedAt ?? this.disclosureAcknowledgedAt,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (anonymousId.present) {
      map['anonymous_id'] = Variable<String>(anonymousId.value);
    }
    if (publicKeyB64.present) {
      map['public_key_b64'] = Variable<String>(publicKeyB64.value);
    }
    if (publicKeyFingerprint.present) {
      map['public_key_fingerprint'] = Variable<String>(
        publicKeyFingerprint.value,
      );
    }
    if (displayHandle.present) {
      map['display_handle'] = Variable<String>(displayHandle.value);
    }
    if (disclosureAcknowledgedAt.present) {
      map['disclosure_acknowledged_at'] = Variable<String>(
        disclosureAcknowledgedAt.value,
      );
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
    return (StringBuffer('IdentityProfilesCompanion(')
          ..write('id: $id, ')
          ..write('anonymousId: $anonymousId, ')
          ..write('publicKeyB64: $publicKeyB64, ')
          ..write('publicKeyFingerprint: $publicKeyFingerprint, ')
          ..write('displayHandle: $displayHandle, ')
          ..write('disclosureAcknowledgedAt: $disclosureAcknowledgedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CloudAccountTable extends CloudAccount
    with TableInfo<$CloudAccountTable, CloudAccountRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CloudAccountTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local'),
  );
  static const VerificationMeta _userIdMeta = const VerificationMeta('userId');
  @override
  late final GeneratedColumn<String> userId = GeneratedColumn<String>(
    'user_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _primaryHandleMeta = const VerificationMeta(
    'primaryHandle',
  );
  @override
  late final GeneratedColumn<String> primaryHandle = GeneratedColumn<String>(
    'primary_handle',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _accountStateMeta = const VerificationMeta(
    'accountState',
  );
  @override
  late final GeneratedColumn<String> accountState = GeneratedColumn<String>(
    'account_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('local_only'),
  );
  static const VerificationMeta _visibilityTierMeta = const VerificationMeta(
    'visibilityTier',
  );
  @override
  late final GeneratedColumn<String> visibilityTier = GeneratedColumn<String>(
    'visibility_tier',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('anonymous'),
  );
  static const VerificationMeta _lastPulledRevMeta = const VerificationMeta(
    'lastPulledRev',
  );
  @override
  late final GeneratedColumn<int> lastPulledRev = GeneratedColumn<int>(
    'last_pulled_rev',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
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
  static const VerificationMeta _lastSyncErrorMeta = const VerificationMeta(
    'lastSyncError',
  );
  @override
  late final GeneratedColumn<String> lastSyncError = GeneratedColumn<String>(
    'last_sync_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _claimIdempotencyKeyMeta =
      const VerificationMeta('claimIdempotencyKey');
  @override
  late final GeneratedColumn<String> claimIdempotencyKey =
      GeneratedColumn<String>(
        'claim_idempotency_key',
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    userId,
    primaryHandle,
    accountState,
    visibilityTier,
    lastPulledRev,
    lastSyncedAt,
    lastSyncError,
    claimIdempotencyKey,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'cloud_account';
  @override
  VerificationContext validateIntegrity(
    Insertable<CloudAccountRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    }
    if (data.containsKey('primary_handle')) {
      context.handle(
        _primaryHandleMeta,
        primaryHandle.isAcceptableOrUnknown(
          data['primary_handle']!,
          _primaryHandleMeta,
        ),
      );
    }
    if (data.containsKey('account_state')) {
      context.handle(
        _accountStateMeta,
        accountState.isAcceptableOrUnknown(
          data['account_state']!,
          _accountStateMeta,
        ),
      );
    }
    if (data.containsKey('visibility_tier')) {
      context.handle(
        _visibilityTierMeta,
        visibilityTier.isAcceptableOrUnknown(
          data['visibility_tier']!,
          _visibilityTierMeta,
        ),
      );
    }
    if (data.containsKey('last_pulled_rev')) {
      context.handle(
        _lastPulledRevMeta,
        lastPulledRev.isAcceptableOrUnknown(
          data['last_pulled_rev']!,
          _lastPulledRevMeta,
        ),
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
    if (data.containsKey('last_sync_error')) {
      context.handle(
        _lastSyncErrorMeta,
        lastSyncError.isAcceptableOrUnknown(
          data['last_sync_error']!,
          _lastSyncErrorMeta,
        ),
      );
    }
    if (data.containsKey('claim_idempotency_key')) {
      context.handle(
        _claimIdempotencyKeyMeta,
        claimIdempotencyKey.isAcceptableOrUnknown(
          data['claim_idempotency_key']!,
          _claimIdempotencyKeyMeta,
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  CloudAccountRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CloudAccountRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      ),
      primaryHandle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}primary_handle'],
      ),
      accountState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}account_state'],
      )!,
      visibilityTier: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}visibility_tier'],
      )!,
      lastPulledRev: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_pulled_rev'],
      )!,
      lastSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_synced_at'],
      ),
      lastSyncError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_sync_error'],
      ),
      claimIdempotencyKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}claim_idempotency_key'],
      ),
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
  $CloudAccountTable createAlias(String alias) {
    return $CloudAccountTable(attachedDatabase, alias);
  }
}

class CloudAccountRow extends DataClass implements Insertable<CloudAccountRow> {
  final String id;
  final String? userId;

  /// Account-level primary pseudonym handle adopted/preserved by Claim or
  /// sign-in, persisted so it survives local reloads (never an email/token).
  final String? primaryHandle;
  final String accountState;
  final String visibilityTier;
  final int lastPulledRev;
  final String? lastSyncedAt;
  final String? lastSyncError;
  final String? claimIdempotencyKey;
  final String createdAt;
  final String updatedAt;
  const CloudAccountRow({
    required this.id,
    this.userId,
    this.primaryHandle,
    required this.accountState,
    required this.visibilityTier,
    required this.lastPulledRev,
    this.lastSyncedAt,
    this.lastSyncError,
    this.claimIdempotencyKey,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    if (!nullToAbsent || userId != null) {
      map['user_id'] = Variable<String>(userId);
    }
    if (!nullToAbsent || primaryHandle != null) {
      map['primary_handle'] = Variable<String>(primaryHandle);
    }
    map['account_state'] = Variable<String>(accountState);
    map['visibility_tier'] = Variable<String>(visibilityTier);
    map['last_pulled_rev'] = Variable<int>(lastPulledRev);
    if (!nullToAbsent || lastSyncedAt != null) {
      map['last_synced_at'] = Variable<String>(lastSyncedAt);
    }
    if (!nullToAbsent || lastSyncError != null) {
      map['last_sync_error'] = Variable<String>(lastSyncError);
    }
    if (!nullToAbsent || claimIdempotencyKey != null) {
      map['claim_idempotency_key'] = Variable<String>(claimIdempotencyKey);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  CloudAccountCompanion toCompanion(bool nullToAbsent) {
    return CloudAccountCompanion(
      id: Value(id),
      userId: userId == null && nullToAbsent
          ? const Value.absent()
          : Value(userId),
      primaryHandle: primaryHandle == null && nullToAbsent
          ? const Value.absent()
          : Value(primaryHandle),
      accountState: Value(accountState),
      visibilityTier: Value(visibilityTier),
      lastPulledRev: Value(lastPulledRev),
      lastSyncedAt: lastSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncedAt),
      lastSyncError: lastSyncError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncError),
      claimIdempotencyKey: claimIdempotencyKey == null && nullToAbsent
          ? const Value.absent()
          : Value(claimIdempotencyKey),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory CloudAccountRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CloudAccountRow(
      id: serializer.fromJson<String>(json['id']),
      userId: serializer.fromJson<String?>(json['userId']),
      primaryHandle: serializer.fromJson<String?>(json['primaryHandle']),
      accountState: serializer.fromJson<String>(json['accountState']),
      visibilityTier: serializer.fromJson<String>(json['visibilityTier']),
      lastPulledRev: serializer.fromJson<int>(json['lastPulledRev']),
      lastSyncedAt: serializer.fromJson<String?>(json['lastSyncedAt']),
      lastSyncError: serializer.fromJson<String?>(json['lastSyncError']),
      claimIdempotencyKey: serializer.fromJson<String?>(
        json['claimIdempotencyKey'],
      ),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'userId': serializer.toJson<String?>(userId),
      'primaryHandle': serializer.toJson<String?>(primaryHandle),
      'accountState': serializer.toJson<String>(accountState),
      'visibilityTier': serializer.toJson<String>(visibilityTier),
      'lastPulledRev': serializer.toJson<int>(lastPulledRev),
      'lastSyncedAt': serializer.toJson<String?>(lastSyncedAt),
      'lastSyncError': serializer.toJson<String?>(lastSyncError),
      'claimIdempotencyKey': serializer.toJson<String?>(claimIdempotencyKey),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  CloudAccountRow copyWith({
    String? id,
    Value<String?> userId = const Value.absent(),
    Value<String?> primaryHandle = const Value.absent(),
    String? accountState,
    String? visibilityTier,
    int? lastPulledRev,
    Value<String?> lastSyncedAt = const Value.absent(),
    Value<String?> lastSyncError = const Value.absent(),
    Value<String?> claimIdempotencyKey = const Value.absent(),
    String? createdAt,
    String? updatedAt,
  }) => CloudAccountRow(
    id: id ?? this.id,
    userId: userId.present ? userId.value : this.userId,
    primaryHandle: primaryHandle.present
        ? primaryHandle.value
        : this.primaryHandle,
    accountState: accountState ?? this.accountState,
    visibilityTier: visibilityTier ?? this.visibilityTier,
    lastPulledRev: lastPulledRev ?? this.lastPulledRev,
    lastSyncedAt: lastSyncedAt.present ? lastSyncedAt.value : this.lastSyncedAt,
    lastSyncError: lastSyncError.present
        ? lastSyncError.value
        : this.lastSyncError,
    claimIdempotencyKey: claimIdempotencyKey.present
        ? claimIdempotencyKey.value
        : this.claimIdempotencyKey,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  CloudAccountRow copyWithCompanion(CloudAccountCompanion data) {
    return CloudAccountRow(
      id: data.id.present ? data.id.value : this.id,
      userId: data.userId.present ? data.userId.value : this.userId,
      primaryHandle: data.primaryHandle.present
          ? data.primaryHandle.value
          : this.primaryHandle,
      accountState: data.accountState.present
          ? data.accountState.value
          : this.accountState,
      visibilityTier: data.visibilityTier.present
          ? data.visibilityTier.value
          : this.visibilityTier,
      lastPulledRev: data.lastPulledRev.present
          ? data.lastPulledRev.value
          : this.lastPulledRev,
      lastSyncedAt: data.lastSyncedAt.present
          ? data.lastSyncedAt.value
          : this.lastSyncedAt,
      lastSyncError: data.lastSyncError.present
          ? data.lastSyncError.value
          : this.lastSyncError,
      claimIdempotencyKey: data.claimIdempotencyKey.present
          ? data.claimIdempotencyKey.value
          : this.claimIdempotencyKey,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CloudAccountRow(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('primaryHandle: $primaryHandle, ')
          ..write('accountState: $accountState, ')
          ..write('visibilityTier: $visibilityTier, ')
          ..write('lastPulledRev: $lastPulledRev, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('lastSyncError: $lastSyncError, ')
          ..write('claimIdempotencyKey: $claimIdempotencyKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    userId,
    primaryHandle,
    accountState,
    visibilityTier,
    lastPulledRev,
    lastSyncedAt,
    lastSyncError,
    claimIdempotencyKey,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CloudAccountRow &&
          other.id == this.id &&
          other.userId == this.userId &&
          other.primaryHandle == this.primaryHandle &&
          other.accountState == this.accountState &&
          other.visibilityTier == this.visibilityTier &&
          other.lastPulledRev == this.lastPulledRev &&
          other.lastSyncedAt == this.lastSyncedAt &&
          other.lastSyncError == this.lastSyncError &&
          other.claimIdempotencyKey == this.claimIdempotencyKey &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class CloudAccountCompanion extends UpdateCompanion<CloudAccountRow> {
  final Value<String> id;
  final Value<String?> userId;
  final Value<String?> primaryHandle;
  final Value<String> accountState;
  final Value<String> visibilityTier;
  final Value<int> lastPulledRev;
  final Value<String?> lastSyncedAt;
  final Value<String?> lastSyncError;
  final Value<String?> claimIdempotencyKey;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const CloudAccountCompanion({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.primaryHandle = const Value.absent(),
    this.accountState = const Value.absent(),
    this.visibilityTier = const Value.absent(),
    this.lastPulledRev = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.lastSyncError = const Value.absent(),
    this.claimIdempotencyKey = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CloudAccountCompanion.insert({
    this.id = const Value.absent(),
    this.userId = const Value.absent(),
    this.primaryHandle = const Value.absent(),
    this.accountState = const Value.absent(),
    this.visibilityTier = const Value.absent(),
    this.lastPulledRev = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.lastSyncError = const Value.absent(),
    this.claimIdempotencyKey = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<CloudAccountRow> custom({
    Expression<String>? id,
    Expression<String>? userId,
    Expression<String>? primaryHandle,
    Expression<String>? accountState,
    Expression<String>? visibilityTier,
    Expression<int>? lastPulledRev,
    Expression<String>? lastSyncedAt,
    Expression<String>? lastSyncError,
    Expression<String>? claimIdempotencyKey,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (userId != null) 'user_id': userId,
      if (primaryHandle != null) 'primary_handle': primaryHandle,
      if (accountState != null) 'account_state': accountState,
      if (visibilityTier != null) 'visibility_tier': visibilityTier,
      if (lastPulledRev != null) 'last_pulled_rev': lastPulledRev,
      if (lastSyncedAt != null) 'last_synced_at': lastSyncedAt,
      if (lastSyncError != null) 'last_sync_error': lastSyncError,
      if (claimIdempotencyKey != null)
        'claim_idempotency_key': claimIdempotencyKey,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CloudAccountCompanion copyWith({
    Value<String>? id,
    Value<String?>? userId,
    Value<String?>? primaryHandle,
    Value<String>? accountState,
    Value<String>? visibilityTier,
    Value<int>? lastPulledRev,
    Value<String?>? lastSyncedAt,
    Value<String?>? lastSyncError,
    Value<String?>? claimIdempotencyKey,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return CloudAccountCompanion(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      primaryHandle: primaryHandle ?? this.primaryHandle,
      accountState: accountState ?? this.accountState,
      visibilityTier: visibilityTier ?? this.visibilityTier,
      lastPulledRev: lastPulledRev ?? this.lastPulledRev,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastSyncError: lastSyncError ?? this.lastSyncError,
      claimIdempotencyKey: claimIdempotencyKey ?? this.claimIdempotencyKey,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (primaryHandle.present) {
      map['primary_handle'] = Variable<String>(primaryHandle.value);
    }
    if (accountState.present) {
      map['account_state'] = Variable<String>(accountState.value);
    }
    if (visibilityTier.present) {
      map['visibility_tier'] = Variable<String>(visibilityTier.value);
    }
    if (lastPulledRev.present) {
      map['last_pulled_rev'] = Variable<int>(lastPulledRev.value);
    }
    if (lastSyncedAt.present) {
      map['last_synced_at'] = Variable<String>(lastSyncedAt.value);
    }
    if (lastSyncError.present) {
      map['last_sync_error'] = Variable<String>(lastSyncError.value);
    }
    if (claimIdempotencyKey.present) {
      map['claim_idempotency_key'] = Variable<String>(
        claimIdempotencyKey.value,
      );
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
    return (StringBuffer('CloudAccountCompanion(')
          ..write('id: $id, ')
          ..write('userId: $userId, ')
          ..write('primaryHandle: $primaryHandle, ')
          ..write('accountState: $accountState, ')
          ..write('visibilityTier: $visibilityTier, ')
          ..write('lastPulledRev: $lastPulledRev, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('lastSyncError: $lastSyncError, ')
          ..write('claimIdempotencyKey: $claimIdempotencyKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitsTable extends Habits with TableInfo<$HabitsTable, HabitRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _descriptionMeta = const VerificationMeta(
    'description',
  );
  @override
  late final GeneratedColumn<String> description = GeneratedColumn<String>(
    'description',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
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
  static const VerificationMeta _colorKeyMeta = const VerificationMeta(
    'colorKey',
  );
  @override
  late final GeneratedColumn<String> colorKey = GeneratedColumn<String>(
    'color_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _frequencyTypeMeta = const VerificationMeta(
    'frequencyType',
  );
  @override
  late final GeneratedColumn<String> frequencyType = GeneratedColumn<String>(
    'frequency_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _targetDaysPerWeekMeta = const VerificationMeta(
    'targetDaysPerWeek',
  );
  @override
  late final GeneratedColumn<int> targetDaysPerWeek = GeneratedColumn<int>(
    'target_days_per_week',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _restDaysPerWeekMeta = const VerificationMeta(
    'restDaysPerWeek',
  );
  @override
  late final GeneratedColumn<int> restDaysPerWeek = GeneratedColumn<int>(
    'rest_days_per_week',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _initialShieldsMeta = const VerificationMeta(
    'initialShields',
  );
  @override
  late final GeneratedColumn<int> initialShields = GeneratedColumn<int>(
    'initial_shields',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _shieldsRemainingMeta = const VerificationMeta(
    'shieldsRemaining',
  );
  @override
  late final GeneratedColumn<int> shieldsRemaining = GeneratedColumn<int>(
    'shields_remaining',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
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
    title,
    description,
    iconKey,
    colorKey,
    frequencyType,
    targetDaysPerWeek,
    restDaysPerWeek,
    initialShields,
    shieldsRemaining,
    createdAt,
    updatedAt,
    archivedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habits';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('description')) {
      context.handle(
        _descriptionMeta,
        description.isAcceptableOrUnknown(
          data['description']!,
          _descriptionMeta,
        ),
      );
    }
    if (data.containsKey('icon_key')) {
      context.handle(
        _iconKeyMeta,
        iconKey.isAcceptableOrUnknown(data['icon_key']!, _iconKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_iconKeyMeta);
    }
    if (data.containsKey('color_key')) {
      context.handle(
        _colorKeyMeta,
        colorKey.isAcceptableOrUnknown(data['color_key']!, _colorKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_colorKeyMeta);
    }
    if (data.containsKey('frequency_type')) {
      context.handle(
        _frequencyTypeMeta,
        frequencyType.isAcceptableOrUnknown(
          data['frequency_type']!,
          _frequencyTypeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_frequencyTypeMeta);
    }
    if (data.containsKey('target_days_per_week')) {
      context.handle(
        _targetDaysPerWeekMeta,
        targetDaysPerWeek.isAcceptableOrUnknown(
          data['target_days_per_week']!,
          _targetDaysPerWeekMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_targetDaysPerWeekMeta);
    }
    if (data.containsKey('rest_days_per_week')) {
      context.handle(
        _restDaysPerWeekMeta,
        restDaysPerWeek.isAcceptableOrUnknown(
          data['rest_days_per_week']!,
          _restDaysPerWeekMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_restDaysPerWeekMeta);
    }
    if (data.containsKey('initial_shields')) {
      context.handle(
        _initialShieldsMeta,
        initialShields.isAcceptableOrUnknown(
          data['initial_shields']!,
          _initialShieldsMeta,
        ),
      );
    }
    if (data.containsKey('shields_remaining')) {
      context.handle(
        _shieldsRemainingMeta,
        shieldsRemaining.isAcceptableOrUnknown(
          data['shields_remaining']!,
          _shieldsRemainingMeta,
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
    if (data.containsKey('archived_at')) {
      context.handle(
        _archivedAtMeta,
        archivedAt.isAcceptableOrUnknown(data['archived_at']!, _archivedAtMeta),
      );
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HabitRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      iconKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}icon_key'],
      )!,
      colorKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color_key'],
      )!,
      frequencyType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}frequency_type'],
      )!,
      targetDaysPerWeek: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}target_days_per_week'],
      )!,
      restDaysPerWeek: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rest_days_per_week'],
      )!,
      initialShields: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}initial_shields'],
      )!,
      shieldsRemaining: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}shields_remaining'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
      archivedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}archived_at'],
      ),
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}deleted_at'],
      ),
    );
  }

  @override
  $HabitsTable createAlias(String alias) {
    return $HabitsTable(attachedDatabase, alias);
  }
}

class HabitRow extends DataClass implements Insertable<HabitRow> {
  final String id;
  final String title;
  final String? description;
  final String iconKey;
  final String colorKey;
  final String frequencyType;
  final int targetDaysPerWeek;
  final int restDaysPerWeek;
  final int initialShields;
  final int shieldsRemaining;
  final String createdAt;
  final String updatedAt;
  final String? archivedAt;
  final String? deletedAt;
  const HabitRow({
    required this.id,
    required this.title,
    this.description,
    required this.iconKey,
    required this.colorKey,
    required this.frequencyType,
    required this.targetDaysPerWeek,
    required this.restDaysPerWeek,
    required this.initialShields,
    required this.shieldsRemaining,
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['icon_key'] = Variable<String>(iconKey);
    map['color_key'] = Variable<String>(colorKey);
    map['frequency_type'] = Variable<String>(frequencyType);
    map['target_days_per_week'] = Variable<int>(targetDaysPerWeek);
    map['rest_days_per_week'] = Variable<int>(restDaysPerWeek);
    map['initial_shields'] = Variable<int>(initialShields);
    map['shields_remaining'] = Variable<int>(shieldsRemaining);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || archivedAt != null) {
      map['archived_at'] = Variable<String>(archivedAt);
    }
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    return map;
  }

  HabitsCompanion toCompanion(bool nullToAbsent) {
    return HabitsCompanion(
      id: Value(id),
      title: Value(title),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      iconKey: Value(iconKey),
      colorKey: Value(colorKey),
      frequencyType: Value(frequencyType),
      targetDaysPerWeek: Value(targetDaysPerWeek),
      restDaysPerWeek: Value(restDaysPerWeek),
      initialShields: Value(initialShields),
      shieldsRemaining: Value(shieldsRemaining),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      archivedAt: archivedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(archivedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory HabitRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitRow(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      description: serializer.fromJson<String?>(json['description']),
      iconKey: serializer.fromJson<String>(json['iconKey']),
      colorKey: serializer.fromJson<String>(json['colorKey']),
      frequencyType: serializer.fromJson<String>(json['frequencyType']),
      targetDaysPerWeek: serializer.fromJson<int>(json['targetDaysPerWeek']),
      restDaysPerWeek: serializer.fromJson<int>(json['restDaysPerWeek']),
      initialShields: serializer.fromJson<int>(json['initialShields']),
      shieldsRemaining: serializer.fromJson<int>(json['shieldsRemaining']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      archivedAt: serializer.fromJson<String?>(json['archivedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'description': serializer.toJson<String?>(description),
      'iconKey': serializer.toJson<String>(iconKey),
      'colorKey': serializer.toJson<String>(colorKey),
      'frequencyType': serializer.toJson<String>(frequencyType),
      'targetDaysPerWeek': serializer.toJson<int>(targetDaysPerWeek),
      'restDaysPerWeek': serializer.toJson<int>(restDaysPerWeek),
      'initialShields': serializer.toJson<int>(initialShields),
      'shieldsRemaining': serializer.toJson<int>(shieldsRemaining),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'archivedAt': serializer.toJson<String?>(archivedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
    };
  }

  HabitRow copyWith({
    String? id,
    String? title,
    Value<String?> description = const Value.absent(),
    String? iconKey,
    String? colorKey,
    String? frequencyType,
    int? targetDaysPerWeek,
    int? restDaysPerWeek,
    int? initialShields,
    int? shieldsRemaining,
    String? createdAt,
    String? updatedAt,
    Value<String?> archivedAt = const Value.absent(),
    Value<String?> deletedAt = const Value.absent(),
  }) => HabitRow(
    id: id ?? this.id,
    title: title ?? this.title,
    description: description.present ? description.value : this.description,
    iconKey: iconKey ?? this.iconKey,
    colorKey: colorKey ?? this.colorKey,
    frequencyType: frequencyType ?? this.frequencyType,
    targetDaysPerWeek: targetDaysPerWeek ?? this.targetDaysPerWeek,
    restDaysPerWeek: restDaysPerWeek ?? this.restDaysPerWeek,
    initialShields: initialShields ?? this.initialShields,
    shieldsRemaining: shieldsRemaining ?? this.shieldsRemaining,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    archivedAt: archivedAt.present ? archivedAt.value : this.archivedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  HabitRow copyWithCompanion(HabitsCompanion data) {
    return HabitRow(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      description: data.description.present
          ? data.description.value
          : this.description,
      iconKey: data.iconKey.present ? data.iconKey.value : this.iconKey,
      colorKey: data.colorKey.present ? data.colorKey.value : this.colorKey,
      frequencyType: data.frequencyType.present
          ? data.frequencyType.value
          : this.frequencyType,
      targetDaysPerWeek: data.targetDaysPerWeek.present
          ? data.targetDaysPerWeek.value
          : this.targetDaysPerWeek,
      restDaysPerWeek: data.restDaysPerWeek.present
          ? data.restDaysPerWeek.value
          : this.restDaysPerWeek,
      initialShields: data.initialShields.present
          ? data.initialShields.value
          : this.initialShields,
      shieldsRemaining: data.shieldsRemaining.present
          ? data.shieldsRemaining.value
          : this.shieldsRemaining,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      archivedAt: data.archivedAt.present
          ? data.archivedAt.value
          : this.archivedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitRow(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorKey: $colorKey, ')
          ..write('frequencyType: $frequencyType, ')
          ..write('targetDaysPerWeek: $targetDaysPerWeek, ')
          ..write('restDaysPerWeek: $restDaysPerWeek, ')
          ..write('initialShields: $initialShields, ')
          ..write('shieldsRemaining: $shieldsRemaining, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    description,
    iconKey,
    colorKey,
    frequencyType,
    targetDaysPerWeek,
    restDaysPerWeek,
    initialShields,
    shieldsRemaining,
    createdAt,
    updatedAt,
    archivedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitRow &&
          other.id == this.id &&
          other.title == this.title &&
          other.description == this.description &&
          other.iconKey == this.iconKey &&
          other.colorKey == this.colorKey &&
          other.frequencyType == this.frequencyType &&
          other.targetDaysPerWeek == this.targetDaysPerWeek &&
          other.restDaysPerWeek == this.restDaysPerWeek &&
          other.initialShields == this.initialShields &&
          other.shieldsRemaining == this.shieldsRemaining &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.archivedAt == this.archivedAt &&
          other.deletedAt == this.deletedAt);
}

class HabitsCompanion extends UpdateCompanion<HabitRow> {
  final Value<String> id;
  final Value<String> title;
  final Value<String?> description;
  final Value<String> iconKey;
  final Value<String> colorKey;
  final Value<String> frequencyType;
  final Value<int> targetDaysPerWeek;
  final Value<int> restDaysPerWeek;
  final Value<int> initialShields;
  final Value<int> shieldsRemaining;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> archivedAt;
  final Value<String?> deletedAt;
  final Value<int> rowid;
  const HabitsCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.description = const Value.absent(),
    this.iconKey = const Value.absent(),
    this.colorKey = const Value.absent(),
    this.frequencyType = const Value.absent(),
    this.targetDaysPerWeek = const Value.absent(),
    this.restDaysPerWeek = const Value.absent(),
    this.initialShields = const Value.absent(),
    this.shieldsRemaining = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.archivedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitsCompanion.insert({
    required String id,
    required String title,
    this.description = const Value.absent(),
    required String iconKey,
    required String colorKey,
    required String frequencyType,
    required int targetDaysPerWeek,
    required int restDaysPerWeek,
    this.initialShields = const Value.absent(),
    this.shieldsRemaining = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.archivedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       iconKey = Value(iconKey),
       colorKey = Value(colorKey),
       frequencyType = Value(frequencyType),
       targetDaysPerWeek = Value(targetDaysPerWeek),
       restDaysPerWeek = Value(restDaysPerWeek),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<HabitRow> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? description,
    Expression<String>? iconKey,
    Expression<String>? colorKey,
    Expression<String>? frequencyType,
    Expression<int>? targetDaysPerWeek,
    Expression<int>? restDaysPerWeek,
    Expression<int>? initialShields,
    Expression<int>? shieldsRemaining,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? archivedAt,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (description != null) 'description': description,
      if (iconKey != null) 'icon_key': iconKey,
      if (colorKey != null) 'color_key': colorKey,
      if (frequencyType != null) 'frequency_type': frequencyType,
      if (targetDaysPerWeek != null) 'target_days_per_week': targetDaysPerWeek,
      if (restDaysPerWeek != null) 'rest_days_per_week': restDaysPerWeek,
      if (initialShields != null) 'initial_shields': initialShields,
      if (shieldsRemaining != null) 'shields_remaining': shieldsRemaining,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (archivedAt != null) 'archived_at': archivedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitsCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String?>? description,
    Value<String>? iconKey,
    Value<String>? colorKey,
    Value<String>? frequencyType,
    Value<int>? targetDaysPerWeek,
    Value<int>? restDaysPerWeek,
    Value<int>? initialShields,
    Value<int>? shieldsRemaining,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? archivedAt,
    Value<String?>? deletedAt,
    Value<int>? rowid,
  }) {
    return HabitsCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      iconKey: iconKey ?? this.iconKey,
      colorKey: colorKey ?? this.colorKey,
      frequencyType: frequencyType ?? this.frequencyType,
      targetDaysPerWeek: targetDaysPerWeek ?? this.targetDaysPerWeek,
      restDaysPerWeek: restDaysPerWeek ?? this.restDaysPerWeek,
      initialShields: initialShields ?? this.initialShields,
      shieldsRemaining: shieldsRemaining ?? this.shieldsRemaining,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      archivedAt: archivedAt ?? this.archivedAt,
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
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (iconKey.present) {
      map['icon_key'] = Variable<String>(iconKey.value);
    }
    if (colorKey.present) {
      map['color_key'] = Variable<String>(colorKey.value);
    }
    if (frequencyType.present) {
      map['frequency_type'] = Variable<String>(frequencyType.value);
    }
    if (targetDaysPerWeek.present) {
      map['target_days_per_week'] = Variable<int>(targetDaysPerWeek.value);
    }
    if (restDaysPerWeek.present) {
      map['rest_days_per_week'] = Variable<int>(restDaysPerWeek.value);
    }
    if (initialShields.present) {
      map['initial_shields'] = Variable<int>(initialShields.value);
    }
    if (shieldsRemaining.present) {
      map['shields_remaining'] = Variable<int>(shieldsRemaining.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<String>(updatedAt.value);
    }
    if (archivedAt.present) {
      map['archived_at'] = Variable<String>(archivedAt.value);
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
    return (StringBuffer('HabitsCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('description: $description, ')
          ..write('iconKey: $iconKey, ')
          ..write('colorKey: $colorKey, ')
          ..write('frequencyType: $frequencyType, ')
          ..write('targetDaysPerWeek: $targetDaysPerWeek, ')
          ..write('restDaysPerWeek: $restDaysPerWeek, ')
          ..write('initialShields: $initialShields, ')
          ..write('shieldsRemaining: $shieldsRemaining, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('archivedAt: $archivedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitPausePeriodsTable extends HabitPausePeriods
    with TableInfo<$HabitPausePeriodsTable, HabitPausePeriod> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitPausePeriodsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habits (id)',
    ),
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
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<String> startedAt = GeneratedColumn<String>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endedAtMeta = const VerificationMeta(
    'endedAt',
  );
  @override
  late final GeneratedColumn<String> endedAt = GeneratedColumn<String>(
    'ended_at',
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
    id,
    habitId,
    startDate,
    endDate,
    startedAt,
    endedAt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_pause_periods';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitPausePeriod> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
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
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('ended_at')) {
      context.handle(
        _endedAtMeta,
        endedAt.isAcceptableOrUnknown(data['ended_at']!, _endedAtMeta),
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HabitPausePeriod map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitPausePeriod(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      )!,
      startDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}start_date'],
      )!,
      endDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}end_date'],
      ),
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}started_at'],
      )!,
      endedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ended_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $HabitPausePeriodsTable createAlias(String alias) {
    return $HabitPausePeriodsTable(attachedDatabase, alias);
  }
}

class HabitPausePeriod extends DataClass
    implements Insertable<HabitPausePeriod> {
  final String id;
  final String habitId;
  final String startDate;
  final String? endDate;
  final String startedAt;
  final String? endedAt;
  final String createdAt;
  const HabitPausePeriod({
    required this.id,
    required this.habitId,
    required this.startDate,
    this.endDate,
    required this.startedAt,
    this.endedAt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['habit_id'] = Variable<String>(habitId);
    map['start_date'] = Variable<String>(startDate);
    if (!nullToAbsent || endDate != null) {
      map['end_date'] = Variable<String>(endDate);
    }
    map['started_at'] = Variable<String>(startedAt);
    if (!nullToAbsent || endedAt != null) {
      map['ended_at'] = Variable<String>(endedAt);
    }
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  HabitPausePeriodsCompanion toCompanion(bool nullToAbsent) {
    return HabitPausePeriodsCompanion(
      id: Value(id),
      habitId: Value(habitId),
      startDate: Value(startDate),
      endDate: endDate == null && nullToAbsent
          ? const Value.absent()
          : Value(endDate),
      startedAt: Value(startedAt),
      endedAt: endedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endedAt),
      createdAt: Value(createdAt),
    );
  }

  factory HabitPausePeriod.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitPausePeriod(
      id: serializer.fromJson<String>(json['id']),
      habitId: serializer.fromJson<String>(json['habitId']),
      startDate: serializer.fromJson<String>(json['startDate']),
      endDate: serializer.fromJson<String?>(json['endDate']),
      startedAt: serializer.fromJson<String>(json['startedAt']),
      endedAt: serializer.fromJson<String?>(json['endedAt']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'habitId': serializer.toJson<String>(habitId),
      'startDate': serializer.toJson<String>(startDate),
      'endDate': serializer.toJson<String?>(endDate),
      'startedAt': serializer.toJson<String>(startedAt),
      'endedAt': serializer.toJson<String?>(endedAt),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  HabitPausePeriod copyWith({
    String? id,
    String? habitId,
    String? startDate,
    Value<String?> endDate = const Value.absent(),
    String? startedAt,
    Value<String?> endedAt = const Value.absent(),
    String? createdAt,
  }) => HabitPausePeriod(
    id: id ?? this.id,
    habitId: habitId ?? this.habitId,
    startDate: startDate ?? this.startDate,
    endDate: endDate.present ? endDate.value : this.endDate,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt.present ? endedAt.value : this.endedAt,
    createdAt: createdAt ?? this.createdAt,
  );
  HabitPausePeriod copyWithCompanion(HabitPausePeriodsCompanion data) {
    return HabitPausePeriod(
      id: data.id.present ? data.id.value : this.id,
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      startDate: data.startDate.present ? data.startDate.value : this.startDate,
      endDate: data.endDate.present ? data.endDate.value : this.endDate,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      endedAt: data.endedAt.present ? data.endedAt.value : this.endedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitPausePeriod(')
          ..write('id: $id, ')
          ..write('habitId: $habitId, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    habitId,
    startDate,
    endDate,
    startedAt,
    endedAt,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitPausePeriod &&
          other.id == this.id &&
          other.habitId == this.habitId &&
          other.startDate == this.startDate &&
          other.endDate == this.endDate &&
          other.startedAt == this.startedAt &&
          other.endedAt == this.endedAt &&
          other.createdAt == this.createdAt);
}

class HabitPausePeriodsCompanion extends UpdateCompanion<HabitPausePeriod> {
  final Value<String> id;
  final Value<String> habitId;
  final Value<String> startDate;
  final Value<String?> endDate;
  final Value<String> startedAt;
  final Value<String?> endedAt;
  final Value<String> createdAt;
  final Value<int> rowid;
  const HabitPausePeriodsCompanion({
    this.id = const Value.absent(),
    this.habitId = const Value.absent(),
    this.startDate = const Value.absent(),
    this.endDate = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitPausePeriodsCompanion.insert({
    required String id,
    required String habitId,
    required String startDate,
    this.endDate = const Value.absent(),
    required String startedAt,
    this.endedAt = const Value.absent(),
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       habitId = Value(habitId),
       startDate = Value(startDate),
       startedAt = Value(startedAt),
       createdAt = Value(createdAt);
  static Insertable<HabitPausePeriod> custom({
    Expression<String>? id,
    Expression<String>? habitId,
    Expression<String>? startDate,
    Expression<String>? endDate,
    Expression<String>? startedAt,
    Expression<String>? endedAt,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (habitId != null) 'habit_id': habitId,
      if (startDate != null) 'start_date': startDate,
      if (endDate != null) 'end_date': endDate,
      if (startedAt != null) 'started_at': startedAt,
      if (endedAt != null) 'ended_at': endedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitPausePeriodsCompanion copyWith({
    Value<String>? id,
    Value<String>? habitId,
    Value<String>? startDate,
    Value<String?>? endDate,
    Value<String>? startedAt,
    Value<String?>? endedAt,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return HabitPausePeriodsCompanion(
      id: id ?? this.id,
      habitId: habitId ?? this.habitId,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (startDate.present) {
      map['start_date'] = Variable<String>(startDate.value);
    }
    if (endDate.present) {
      map['end_date'] = Variable<String>(endDate.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<String>(startedAt.value);
    }
    if (endedAt.present) {
      map['ended_at'] = Variable<String>(endedAt.value);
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
    return (StringBuffer('HabitPausePeriodsCompanion(')
          ..write('id: $id, ')
          ..write('habitId: $habitId, ')
          ..write('startDate: $startDate, ')
          ..write('endDate: $endDate, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $CheckInsTable extends CheckIns
    with TableInfo<$CheckInsTable, CheckInRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CheckInsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habits (id)',
    ),
  );
  static const VerificationMeta _localDateMeta = const VerificationMeta(
    'localDate',
  );
  @override
  late final GeneratedColumn<String> localDate = GeneratedColumn<String>(
    'local_date',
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
    habitId,
    localDate,
    note,
    createdAt,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'check_ins';
  @override
  VerificationContext validateIntegrity(
    Insertable<CheckInRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
    }
    if (data.containsKey('local_date')) {
      context.handle(
        _localDateMeta,
        localDate.isAcceptableOrUnknown(data['local_date']!, _localDateMeta),
      );
    } else if (isInserting) {
      context.missing(_localDateMeta);
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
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
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {habitId, localDate},
  ];
  @override
  CheckInRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return CheckInRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      )!,
      localDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_date'],
      )!,
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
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
    );
  }

  @override
  $CheckInsTable createAlias(String alias) {
    return $CheckInsTable(attachedDatabase, alias);
  }
}

class CheckInRow extends DataClass implements Insertable<CheckInRow> {
  final String id;
  final String habitId;
  final String localDate;
  final String? note;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  const CheckInRow({
    required this.id,
    required this.habitId,
    required this.localDate,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['habit_id'] = Variable<String>(habitId);
    map['local_date'] = Variable<String>(localDate);
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    return map;
  }

  CheckInsCompanion toCompanion(bool nullToAbsent) {
    return CheckInsCompanion(
      id: Value(id),
      habitId: Value(habitId),
      localDate: Value(localDate),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory CheckInRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return CheckInRow(
      id: serializer.fromJson<String>(json['id']),
      habitId: serializer.fromJson<String>(json['habitId']),
      localDate: serializer.fromJson<String>(json['localDate']),
      note: serializer.fromJson<String?>(json['note']),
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
      'habitId': serializer.toJson<String>(habitId),
      'localDate': serializer.toJson<String>(localDate),
      'note': serializer.toJson<String?>(note),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
    };
  }

  CheckInRow copyWith({
    String? id,
    String? habitId,
    String? localDate,
    Value<String?> note = const Value.absent(),
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
  }) => CheckInRow(
    id: id ?? this.id,
    habitId: habitId ?? this.habitId,
    localDate: localDate ?? this.localDate,
    note: note.present ? note.value : this.note,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  CheckInRow copyWithCompanion(CheckInsCompanion data) {
    return CheckInRow(
      id: data.id.present ? data.id.value : this.id,
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      localDate: data.localDate.present ? data.localDate.value : this.localDate,
      note: data.note.present ? data.note.value : this.note,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('CheckInRow(')
          ..write('id: $id, ')
          ..write('habitId: $habitId, ')
          ..write('localDate: $localDate, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    habitId,
    localDate,
    note,
    createdAt,
    updatedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CheckInRow &&
          other.id == this.id &&
          other.habitId == this.habitId &&
          other.localDate == this.localDate &&
          other.note == this.note &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class CheckInsCompanion extends UpdateCompanion<CheckInRow> {
  final Value<String> id;
  final Value<String> habitId;
  final Value<String> localDate;
  final Value<String?> note;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<int> rowid;
  const CheckInsCompanion({
    this.id = const Value.absent(),
    this.habitId = const Value.absent(),
    this.localDate = const Value.absent(),
    this.note = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  CheckInsCompanion.insert({
    required String id,
    required String habitId,
    required String localDate,
    this.note = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       habitId = Value(habitId),
       localDate = Value(localDate),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<CheckInRow> custom({
    Expression<String>? id,
    Expression<String>? habitId,
    Expression<String>? localDate,
    Expression<String>? note,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (habitId != null) 'habit_id': habitId,
      if (localDate != null) 'local_date': localDate,
      if (note != null) 'note': note,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  CheckInsCompanion copyWith({
    Value<String>? id,
    Value<String>? habitId,
    Value<String>? localDate,
    Value<String?>? note,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<int>? rowid,
  }) {
    return CheckInsCompanion(
      id: id ?? this.id,
      habitId: habitId ?? this.habitId,
      localDate: localDate ?? this.localDate,
      note: note ?? this.note,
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
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (localDate.present) {
      map['local_date'] = Variable<String>(localDate.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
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
    return (StringBuffer('CheckInsCompanion(')
          ..write('id: $id, ')
          ..write('habitId: $habitId, ')
          ..write('localDate: $localDate, ')
          ..write('note: $note, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ShieldUsagesTable extends ShieldUsages
    with TableInfo<$ShieldUsagesTable, ShieldUsageRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ShieldUsagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habits (id)',
    ),
  );
  static const VerificationMeta _coveredDateMeta = const VerificationMeta(
    'coveredDate',
  );
  @override
  late final GeneratedColumn<String> coveredDate = GeneratedColumn<String>(
    'covered_date',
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    habitId,
    coveredDate,
    reason,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'shield_usages';
  @override
  VerificationContext validateIntegrity(
    Insertable<ShieldUsageRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
    }
    if (data.containsKey('covered_date')) {
      context.handle(
        _coveredDateMeta,
        coveredDate.isAcceptableOrUnknown(
          data['covered_date']!,
          _coveredDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_coveredDateMeta);
    }
    if (data.containsKey('reason')) {
      context.handle(
        _reasonMeta,
        reason.isAcceptableOrUnknown(data['reason']!, _reasonMeta),
      );
    } else if (isInserting) {
      context.missing(_reasonMeta);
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {habitId, coveredDate},
  ];
  @override
  ShieldUsageRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ShieldUsageRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      )!,
      coveredDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}covered_date'],
      )!,
      reason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reason'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $ShieldUsagesTable createAlias(String alias) {
    return $ShieldUsagesTable(attachedDatabase, alias);
  }
}

class ShieldUsageRow extends DataClass implements Insertable<ShieldUsageRow> {
  final String id;
  final String habitId;
  final String coveredDate;
  final String reason;
  final String createdAt;
  const ShieldUsageRow({
    required this.id,
    required this.habitId,
    required this.coveredDate,
    required this.reason,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['habit_id'] = Variable<String>(habitId);
    map['covered_date'] = Variable<String>(coveredDate);
    map['reason'] = Variable<String>(reason);
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  ShieldUsagesCompanion toCompanion(bool nullToAbsent) {
    return ShieldUsagesCompanion(
      id: Value(id),
      habitId: Value(habitId),
      coveredDate: Value(coveredDate),
      reason: Value(reason),
      createdAt: Value(createdAt),
    );
  }

  factory ShieldUsageRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ShieldUsageRow(
      id: serializer.fromJson<String>(json['id']),
      habitId: serializer.fromJson<String>(json['habitId']),
      coveredDate: serializer.fromJson<String>(json['coveredDate']),
      reason: serializer.fromJson<String>(json['reason']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'habitId': serializer.toJson<String>(habitId),
      'coveredDate': serializer.toJson<String>(coveredDate),
      'reason': serializer.toJson<String>(reason),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  ShieldUsageRow copyWith({
    String? id,
    String? habitId,
    String? coveredDate,
    String? reason,
    String? createdAt,
  }) => ShieldUsageRow(
    id: id ?? this.id,
    habitId: habitId ?? this.habitId,
    coveredDate: coveredDate ?? this.coveredDate,
    reason: reason ?? this.reason,
    createdAt: createdAt ?? this.createdAt,
  );
  ShieldUsageRow copyWithCompanion(ShieldUsagesCompanion data) {
    return ShieldUsageRow(
      id: data.id.present ? data.id.value : this.id,
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      coveredDate: data.coveredDate.present
          ? data.coveredDate.value
          : this.coveredDate,
      reason: data.reason.present ? data.reason.value : this.reason,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ShieldUsageRow(')
          ..write('id: $id, ')
          ..write('habitId: $habitId, ')
          ..write('coveredDate: $coveredDate, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, habitId, coveredDate, reason, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShieldUsageRow &&
          other.id == this.id &&
          other.habitId == this.habitId &&
          other.coveredDate == this.coveredDate &&
          other.reason == this.reason &&
          other.createdAt == this.createdAt);
}

class ShieldUsagesCompanion extends UpdateCompanion<ShieldUsageRow> {
  final Value<String> id;
  final Value<String> habitId;
  final Value<String> coveredDate;
  final Value<String> reason;
  final Value<String> createdAt;
  final Value<int> rowid;
  const ShieldUsagesCompanion({
    this.id = const Value.absent(),
    this.habitId = const Value.absent(),
    this.coveredDate = const Value.absent(),
    this.reason = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ShieldUsagesCompanion.insert({
    required String id,
    required String habitId,
    required String coveredDate,
    required String reason,
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       habitId = Value(habitId),
       coveredDate = Value(coveredDate),
       reason = Value(reason),
       createdAt = Value(createdAt);
  static Insertable<ShieldUsageRow> custom({
    Expression<String>? id,
    Expression<String>? habitId,
    Expression<String>? coveredDate,
    Expression<String>? reason,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (habitId != null) 'habit_id': habitId,
      if (coveredDate != null) 'covered_date': coveredDate,
      if (reason != null) 'reason': reason,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ShieldUsagesCompanion copyWith({
    Value<String>? id,
    Value<String>? habitId,
    Value<String>? coveredDate,
    Value<String>? reason,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return ShieldUsagesCompanion(
      id: id ?? this.id,
      habitId: habitId ?? this.habitId,
      coveredDate: coveredDate ?? this.coveredDate,
      reason: reason ?? this.reason,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (coveredDate.present) {
      map['covered_date'] = Variable<String>(coveredDate.value);
    }
    if (reason.present) {
      map['reason'] = Variable<String>(reason.value);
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
    return (StringBuffer('ShieldUsagesCompanion(')
          ..write('id: $id, ')
          ..write('habitId: $habitId, ')
          ..write('coveredDate: $coveredDate, ')
          ..write('reason: $reason, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $BadgeUnlocksTable extends BadgeUnlocks
    with TableInfo<$BadgeUnlocksTable, BadgeUnlockRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BadgeUnlocksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _badgeIdMeta = const VerificationMeta(
    'badgeId',
  );
  @override
  late final GeneratedColumn<String> badgeId = GeneratedColumn<String>(
    'badge_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _habitIdMeta = const VerificationMeta(
    'habitId',
  );
  @override
  late final GeneratedColumn<String> habitId = GeneratedColumn<String>(
    'habit_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habits (id)',
    ),
  );
  static const VerificationMeta _unlockedAtMeta = const VerificationMeta(
    'unlockedAt',
  );
  @override
  late final GeneratedColumn<String> unlockedAt = GeneratedColumn<String>(
    'unlocked_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [badgeId, habitId, unlockedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'badge_unlocks';
  @override
  VerificationContext validateIntegrity(
    Insertable<BadgeUnlockRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('badge_id')) {
      context.handle(
        _badgeIdMeta,
        badgeId.isAcceptableOrUnknown(data['badge_id']!, _badgeIdMeta),
      );
    } else if (isInserting) {
      context.missing(_badgeIdMeta);
    }
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    }
    if (data.containsKey('unlocked_at')) {
      context.handle(
        _unlockedAtMeta,
        unlockedAt.isAcceptableOrUnknown(data['unlocked_at']!, _unlockedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_unlockedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {badgeId};
  @override
  BadgeUnlockRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BadgeUnlockRow(
      badgeId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}badge_id'],
      )!,
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
      ),
      unlockedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}unlocked_at'],
      )!,
    );
  }

  @override
  $BadgeUnlocksTable createAlias(String alias) {
    return $BadgeUnlocksTable(attachedDatabase, alias);
  }
}

class BadgeUnlockRow extends DataClass implements Insertable<BadgeUnlockRow> {
  final String badgeId;
  final String? habitId;
  final String unlockedAt;
  const BadgeUnlockRow({
    required this.badgeId,
    this.habitId,
    required this.unlockedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['badge_id'] = Variable<String>(badgeId);
    if (!nullToAbsent || habitId != null) {
      map['habit_id'] = Variable<String>(habitId);
    }
    map['unlocked_at'] = Variable<String>(unlockedAt);
    return map;
  }

  BadgeUnlocksCompanion toCompanion(bool nullToAbsent) {
    return BadgeUnlocksCompanion(
      badgeId: Value(badgeId),
      habitId: habitId == null && nullToAbsent
          ? const Value.absent()
          : Value(habitId),
      unlockedAt: Value(unlockedAt),
    );
  }

  factory BadgeUnlockRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BadgeUnlockRow(
      badgeId: serializer.fromJson<String>(json['badgeId']),
      habitId: serializer.fromJson<String?>(json['habitId']),
      unlockedAt: serializer.fromJson<String>(json['unlockedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'badgeId': serializer.toJson<String>(badgeId),
      'habitId': serializer.toJson<String?>(habitId),
      'unlockedAt': serializer.toJson<String>(unlockedAt),
    };
  }

  BadgeUnlockRow copyWith({
    String? badgeId,
    Value<String?> habitId = const Value.absent(),
    String? unlockedAt,
  }) => BadgeUnlockRow(
    badgeId: badgeId ?? this.badgeId,
    habitId: habitId.present ? habitId.value : this.habitId,
    unlockedAt: unlockedAt ?? this.unlockedAt,
  );
  BadgeUnlockRow copyWithCompanion(BadgeUnlocksCompanion data) {
    return BadgeUnlockRow(
      badgeId: data.badgeId.present ? data.badgeId.value : this.badgeId,
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      unlockedAt: data.unlockedAt.present
          ? data.unlockedAt.value
          : this.unlockedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BadgeUnlockRow(')
          ..write('badgeId: $badgeId, ')
          ..write('habitId: $habitId, ')
          ..write('unlockedAt: $unlockedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(badgeId, habitId, unlockedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BadgeUnlockRow &&
          other.badgeId == this.badgeId &&
          other.habitId == this.habitId &&
          other.unlockedAt == this.unlockedAt);
}

class BadgeUnlocksCompanion extends UpdateCompanion<BadgeUnlockRow> {
  final Value<String> badgeId;
  final Value<String?> habitId;
  final Value<String> unlockedAt;
  final Value<int> rowid;
  const BadgeUnlocksCompanion({
    this.badgeId = const Value.absent(),
    this.habitId = const Value.absent(),
    this.unlockedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BadgeUnlocksCompanion.insert({
    required String badgeId,
    this.habitId = const Value.absent(),
    required String unlockedAt,
    this.rowid = const Value.absent(),
  }) : badgeId = Value(badgeId),
       unlockedAt = Value(unlockedAt);
  static Insertable<BadgeUnlockRow> custom({
    Expression<String>? badgeId,
    Expression<String>? habitId,
    Expression<String>? unlockedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (badgeId != null) 'badge_id': badgeId,
      if (habitId != null) 'habit_id': habitId,
      if (unlockedAt != null) 'unlocked_at': unlockedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BadgeUnlocksCompanion copyWith({
    Value<String>? badgeId,
    Value<String?>? habitId,
    Value<String>? unlockedAt,
    Value<int>? rowid,
  }) {
    return BadgeUnlocksCompanion(
      badgeId: badgeId ?? this.badgeId,
      habitId: habitId ?? this.habitId,
      unlockedAt: unlockedAt ?? this.unlockedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (badgeId.present) {
      map['badge_id'] = Variable<String>(badgeId.value);
    }
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
    }
    if (unlockedAt.present) {
      map['unlocked_at'] = Variable<String>(unlockedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BadgeUnlocksCompanion(')
          ..write('badgeId: $badgeId, ')
          ..write('habitId: $habitId, ')
          ..write('unlockedAt: $unlockedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SyncOutboxTable extends SyncOutbox
    with TableInfo<$SyncOutboxTable, SyncOutboxRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SyncOutboxTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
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
  static const VerificationMeta _attemptsMeta = const VerificationMeta(
    'attempts',
  );
  @override
  late final GeneratedColumn<int> attempts = GeneratedColumn<int>(
    'attempts',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lastErrorMeta = const VerificationMeta(
    'lastError',
  );
  @override
  late final GeneratedColumn<String> lastError = GeneratedColumn<String>(
    'last_error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nextAttemptAtMeta = const VerificationMeta(
    'nextAttemptAt',
  );
  @override
  late final GeneratedColumn<String> nextAttemptAt = GeneratedColumn<String>(
    'next_attempt_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _deadAtMeta = const VerificationMeta('deadAt');
  @override
  late final GeneratedColumn<String> deadAt = GeneratedColumn<String>(
    'dead_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    entityType,
    entityId,
    operation,
    payloadJson,
    createdAt,
    attempts,
    lastError,
    nextAttemptAt,
    deadAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sync_outbox';
  @override
  VerificationContext validateIntegrity(
    Insertable<SyncOutboxRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('entity_type')) {
      context.handle(
        _entityTypeMeta,
        entityType.isAcceptableOrUnknown(data['entity_type']!, _entityTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_entityTypeMeta);
    }
    if (data.containsKey('entity_id')) {
      context.handle(
        _entityIdMeta,
        entityId.isAcceptableOrUnknown(data['entity_id']!, _entityIdMeta),
      );
    } else if (isInserting) {
      context.missing(_entityIdMeta);
    }
    if (data.containsKey('operation')) {
      context.handle(
        _operationMeta,
        operation.isAcceptableOrUnknown(data['operation']!, _operationMeta),
      );
    } else if (isInserting) {
      context.missing(_operationMeta);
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
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('attempts')) {
      context.handle(
        _attemptsMeta,
        attempts.isAcceptableOrUnknown(data['attempts']!, _attemptsMeta),
      );
    }
    if (data.containsKey('last_error')) {
      context.handle(
        _lastErrorMeta,
        lastError.isAcceptableOrUnknown(data['last_error']!, _lastErrorMeta),
      );
    }
    if (data.containsKey('next_attempt_at')) {
      context.handle(
        _nextAttemptAtMeta,
        nextAttemptAt.isAcceptableOrUnknown(
          data['next_attempt_at']!,
          _nextAttemptAtMeta,
        ),
      );
    }
    if (data.containsKey('dead_at')) {
      context.handle(
        _deadAtMeta,
        deadAt.isAcceptableOrUnknown(data['dead_at']!, _deadAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SyncOutboxRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SyncOutboxRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      entityType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_type'],
      )!,
      entityId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}entity_id'],
      )!,
      operation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}operation'],
      )!,
      payloadJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}payload_json'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
      attempts: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}attempts'],
      )!,
      lastError: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_error'],
      ),
      nextAttemptAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}next_attempt_at'],
      ),
      deadAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dead_at'],
      ),
    );
  }

  @override
  $SyncOutboxTable createAlias(String alias) {
    return $SyncOutboxTable(attachedDatabase, alias);
  }
}

class SyncOutboxRow extends DataClass implements Insertable<SyncOutboxRow> {
  final String id;

  /// Local entity family: `habit`, `habit_pause_period`, `check_in`,
  /// `shield_usage`, `badge_unlock`, or `profile`; intentionally text so
  /// future entity contracts do not require a SQL enum.
  final String entityType;
  final String entityId;
  final String operation;
  final String payloadJson;
  final String createdAt;
  final int attempts;
  final String? lastError;

  /// Earliest UTC ISO-8601 instant at which transient backoff permits retry;
  /// `null` means eligible immediately.
  final String? nextAttemptAt;

  /// UTC ISO-8601 timestamp set when an event is permanently rejected and
  /// excluded from active draining unless manually retried.
  final String? deadAt;
  const SyncOutboxRow({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payloadJson,
    required this.createdAt,
    required this.attempts,
    this.lastError,
    this.nextAttemptAt,
    this.deadAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['entity_type'] = Variable<String>(entityType);
    map['entity_id'] = Variable<String>(entityId);
    map['operation'] = Variable<String>(operation);
    map['payload_json'] = Variable<String>(payloadJson);
    map['created_at'] = Variable<String>(createdAt);
    map['attempts'] = Variable<int>(attempts);
    if (!nullToAbsent || lastError != null) {
      map['last_error'] = Variable<String>(lastError);
    }
    if (!nullToAbsent || nextAttemptAt != null) {
      map['next_attempt_at'] = Variable<String>(nextAttemptAt);
    }
    if (!nullToAbsent || deadAt != null) {
      map['dead_at'] = Variable<String>(deadAt);
    }
    return map;
  }

  SyncOutboxCompanion toCompanion(bool nullToAbsent) {
    return SyncOutboxCompanion(
      id: Value(id),
      entityType: Value(entityType),
      entityId: Value(entityId),
      operation: Value(operation),
      payloadJson: Value(payloadJson),
      createdAt: Value(createdAt),
      attempts: Value(attempts),
      lastError: lastError == null && nullToAbsent
          ? const Value.absent()
          : Value(lastError),
      nextAttemptAt: nextAttemptAt == null && nullToAbsent
          ? const Value.absent()
          : Value(nextAttemptAt),
      deadAt: deadAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deadAt),
    );
  }

  factory SyncOutboxRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SyncOutboxRow(
      id: serializer.fromJson<String>(json['id']),
      entityType: serializer.fromJson<String>(json['entityType']),
      entityId: serializer.fromJson<String>(json['entityId']),
      operation: serializer.fromJson<String>(json['operation']),
      payloadJson: serializer.fromJson<String>(json['payloadJson']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      attempts: serializer.fromJson<int>(json['attempts']),
      lastError: serializer.fromJson<String?>(json['lastError']),
      nextAttemptAt: serializer.fromJson<String?>(json['nextAttemptAt']),
      deadAt: serializer.fromJson<String?>(json['deadAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'entityType': serializer.toJson<String>(entityType),
      'entityId': serializer.toJson<String>(entityId),
      'operation': serializer.toJson<String>(operation),
      'payloadJson': serializer.toJson<String>(payloadJson),
      'createdAt': serializer.toJson<String>(createdAt),
      'attempts': serializer.toJson<int>(attempts),
      'lastError': serializer.toJson<String?>(lastError),
      'nextAttemptAt': serializer.toJson<String?>(nextAttemptAt),
      'deadAt': serializer.toJson<String?>(deadAt),
    };
  }

  SyncOutboxRow copyWith({
    String? id,
    String? entityType,
    String? entityId,
    String? operation,
    String? payloadJson,
    String? createdAt,
    int? attempts,
    Value<String?> lastError = const Value.absent(),
    Value<String?> nextAttemptAt = const Value.absent(),
    Value<String?> deadAt = const Value.absent(),
  }) => SyncOutboxRow(
    id: id ?? this.id,
    entityType: entityType ?? this.entityType,
    entityId: entityId ?? this.entityId,
    operation: operation ?? this.operation,
    payloadJson: payloadJson ?? this.payloadJson,
    createdAt: createdAt ?? this.createdAt,
    attempts: attempts ?? this.attempts,
    lastError: lastError.present ? lastError.value : this.lastError,
    nextAttemptAt: nextAttemptAt.present
        ? nextAttemptAt.value
        : this.nextAttemptAt,
    deadAt: deadAt.present ? deadAt.value : this.deadAt,
  );
  SyncOutboxRow copyWithCompanion(SyncOutboxCompanion data) {
    return SyncOutboxRow(
      id: data.id.present ? data.id.value : this.id,
      entityType: data.entityType.present
          ? data.entityType.value
          : this.entityType,
      entityId: data.entityId.present ? data.entityId.value : this.entityId,
      operation: data.operation.present ? data.operation.value : this.operation,
      payloadJson: data.payloadJson.present
          ? data.payloadJson.value
          : this.payloadJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      attempts: data.attempts.present ? data.attempts.value : this.attempts,
      lastError: data.lastError.present ? data.lastError.value : this.lastError,
      nextAttemptAt: data.nextAttemptAt.present
          ? data.nextAttemptAt.value
          : this.nextAttemptAt,
      deadAt: data.deadAt.present ? data.deadAt.value : this.deadAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxRow(')
          ..write('id: $id, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('operation: $operation, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('attempts: $attempts, ')
          ..write('lastError: $lastError, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('deadAt: $deadAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    entityType,
    entityId,
    operation,
    payloadJson,
    createdAt,
    attempts,
    lastError,
    nextAttemptAt,
    deadAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SyncOutboxRow &&
          other.id == this.id &&
          other.entityType == this.entityType &&
          other.entityId == this.entityId &&
          other.operation == this.operation &&
          other.payloadJson == this.payloadJson &&
          other.createdAt == this.createdAt &&
          other.attempts == this.attempts &&
          other.lastError == this.lastError &&
          other.nextAttemptAt == this.nextAttemptAt &&
          other.deadAt == this.deadAt);
}

class SyncOutboxCompanion extends UpdateCompanion<SyncOutboxRow> {
  final Value<String> id;
  final Value<String> entityType;
  final Value<String> entityId;
  final Value<String> operation;
  final Value<String> payloadJson;
  final Value<String> createdAt;
  final Value<int> attempts;
  final Value<String?> lastError;
  final Value<String?> nextAttemptAt;
  final Value<String?> deadAt;
  final Value<int> rowid;
  const SyncOutboxCompanion({
    this.id = const Value.absent(),
    this.entityType = const Value.absent(),
    this.entityId = const Value.absent(),
    this.operation = const Value.absent(),
    this.payloadJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.attempts = const Value.absent(),
    this.lastError = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.deadAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SyncOutboxCompanion.insert({
    required String id,
    required String entityType,
    required String entityId,
    required String operation,
    required String payloadJson,
    required String createdAt,
    this.attempts = const Value.absent(),
    this.lastError = const Value.absent(),
    this.nextAttemptAt = const Value.absent(),
    this.deadAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       entityType = Value(entityType),
       entityId = Value(entityId),
       operation = Value(operation),
       payloadJson = Value(payloadJson),
       createdAt = Value(createdAt);
  static Insertable<SyncOutboxRow> custom({
    Expression<String>? id,
    Expression<String>? entityType,
    Expression<String>? entityId,
    Expression<String>? operation,
    Expression<String>? payloadJson,
    Expression<String>? createdAt,
    Expression<int>? attempts,
    Expression<String>? lastError,
    Expression<String>? nextAttemptAt,
    Expression<String>? deadAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (entityType != null) 'entity_type': entityType,
      if (entityId != null) 'entity_id': entityId,
      if (operation != null) 'operation': operation,
      if (payloadJson != null) 'payload_json': payloadJson,
      if (createdAt != null) 'created_at': createdAt,
      if (attempts != null) 'attempts': attempts,
      if (lastError != null) 'last_error': lastError,
      if (nextAttemptAt != null) 'next_attempt_at': nextAttemptAt,
      if (deadAt != null) 'dead_at': deadAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SyncOutboxCompanion copyWith({
    Value<String>? id,
    Value<String>? entityType,
    Value<String>? entityId,
    Value<String>? operation,
    Value<String>? payloadJson,
    Value<String>? createdAt,
    Value<int>? attempts,
    Value<String?>? lastError,
    Value<String?>? nextAttemptAt,
    Value<String?>? deadAt,
    Value<int>? rowid,
  }) {
    return SyncOutboxCompanion(
      id: id ?? this.id,
      entityType: entityType ?? this.entityType,
      entityId: entityId ?? this.entityId,
      operation: operation ?? this.operation,
      payloadJson: payloadJson ?? this.payloadJson,
      createdAt: createdAt ?? this.createdAt,
      attempts: attempts ?? this.attempts,
      lastError: lastError ?? this.lastError,
      nextAttemptAt: nextAttemptAt ?? this.nextAttemptAt,
      deadAt: deadAt ?? this.deadAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (entityType.present) {
      map['entity_type'] = Variable<String>(entityType.value);
    }
    if (entityId.present) {
      map['entity_id'] = Variable<String>(entityId.value);
    }
    if (operation.present) {
      map['operation'] = Variable<String>(operation.value);
    }
    if (payloadJson.present) {
      map['payload_json'] = Variable<String>(payloadJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<String>(createdAt.value);
    }
    if (attempts.present) {
      map['attempts'] = Variable<int>(attempts.value);
    }
    if (lastError.present) {
      map['last_error'] = Variable<String>(lastError.value);
    }
    if (nextAttemptAt.present) {
      map['next_attempt_at'] = Variable<String>(nextAttemptAt.value);
    }
    if (deadAt.present) {
      map['dead_at'] = Variable<String>(deadAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SyncOutboxCompanion(')
          ..write('id: $id, ')
          ..write('entityType: $entityType, ')
          ..write('entityId: $entityId, ')
          ..write('operation: $operation, ')
          ..write('payloadJson: $payloadJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('attempts: $attempts, ')
          ..write('lastError: $lastError, ')
          ..write('nextAttemptAt: $nextAttemptAt, ')
          ..write('deadAt: $deadAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $IdentityProfilesTable identityProfiles = $IdentityProfilesTable(
    this,
  );
  late final $CloudAccountTable cloudAccount = $CloudAccountTable(this);
  late final $HabitsTable habits = $HabitsTable(this);
  late final $HabitPausePeriodsTable habitPausePeriods =
      $HabitPausePeriodsTable(this);
  late final $CheckInsTable checkIns = $CheckInsTable(this);
  late final $ShieldUsagesTable shieldUsages = $ShieldUsagesTable(this);
  late final $BadgeUnlocksTable badgeUnlocks = $BadgeUnlocksTable(this);
  late final $SyncOutboxTable syncOutbox = $SyncOutboxTable(this);
  late final Index idxCheckInsHabitDate = Index(
    'idx_check_ins_habit_date',
    'CREATE INDEX idx_check_ins_habit_date ON check_ins (habit_id, local_date)',
  );
  late final Index idxSyncOutboxDrain = Index(
    'idx_sync_outbox_drain',
    'CREATE INDEX idx_sync_outbox_drain ON sync_outbox (dead_at, next_attempt_at, created_at, id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    identityProfiles,
    cloudAccount,
    habits,
    habitPausePeriods,
    checkIns,
    shieldUsages,
    badgeUnlocks,
    syncOutbox,
    idxCheckInsHabitDate,
    idxSyncOutboxDrain,
  ];
}

typedef $$IdentityProfilesTableCreateCompanionBuilder =
    IdentityProfilesCompanion Function({
      required String id,
      required String anonymousId,
      required String publicKeyB64,
      required String publicKeyFingerprint,
      required String displayHandle,
      Value<String?> disclosureAcknowledgedAt,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$IdentityProfilesTableUpdateCompanionBuilder =
    IdentityProfilesCompanion Function({
      Value<String> id,
      Value<String> anonymousId,
      Value<String> publicKeyB64,
      Value<String> publicKeyFingerprint,
      Value<String> displayHandle,
      Value<String?> disclosureAcknowledgedAt,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$IdentityProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $IdentityProfilesTable> {
  $$IdentityProfilesTableFilterComposer({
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

  ColumnFilters<String> get anonymousId => $composableBuilder(
    column: $table.anonymousId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get publicKeyB64 => $composableBuilder(
    column: $table.publicKeyB64,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get publicKeyFingerprint => $composableBuilder(
    column: $table.publicKeyFingerprint,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get displayHandle => $composableBuilder(
    column: $table.displayHandle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get disclosureAcknowledgedAt => $composableBuilder(
    column: $table.disclosureAcknowledgedAt,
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

class $$IdentityProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $IdentityProfilesTable> {
  $$IdentityProfilesTableOrderingComposer({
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

  ColumnOrderings<String> get anonymousId => $composableBuilder(
    column: $table.anonymousId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get publicKeyB64 => $composableBuilder(
    column: $table.publicKeyB64,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get publicKeyFingerprint => $composableBuilder(
    column: $table.publicKeyFingerprint,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get displayHandle => $composableBuilder(
    column: $table.displayHandle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get disclosureAcknowledgedAt => $composableBuilder(
    column: $table.disclosureAcknowledgedAt,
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

class $$IdentityProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $IdentityProfilesTable> {
  $$IdentityProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get anonymousId => $composableBuilder(
    column: $table.anonymousId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get publicKeyB64 => $composableBuilder(
    column: $table.publicKeyB64,
    builder: (column) => column,
  );

  GeneratedColumn<String> get publicKeyFingerprint => $composableBuilder(
    column: $table.publicKeyFingerprint,
    builder: (column) => column,
  );

  GeneratedColumn<String> get displayHandle => $composableBuilder(
    column: $table.displayHandle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get disclosureAcknowledgedAt => $composableBuilder(
    column: $table.disclosureAcknowledgedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$IdentityProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $IdentityProfilesTable,
          IdentityProfileRow,
          $$IdentityProfilesTableFilterComposer,
          $$IdentityProfilesTableOrderingComposer,
          $$IdentityProfilesTableAnnotationComposer,
          $$IdentityProfilesTableCreateCompanionBuilder,
          $$IdentityProfilesTableUpdateCompanionBuilder,
          (
            IdentityProfileRow,
            BaseReferences<
              _$AppDatabase,
              $IdentityProfilesTable,
              IdentityProfileRow
            >,
          ),
          IdentityProfileRow,
          PrefetchHooks Function()
        > {
  $$IdentityProfilesTableTableManager(
    _$AppDatabase db,
    $IdentityProfilesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$IdentityProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$IdentityProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$IdentityProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> anonymousId = const Value.absent(),
                Value<String> publicKeyB64 = const Value.absent(),
                Value<String> publicKeyFingerprint = const Value.absent(),
                Value<String> displayHandle = const Value.absent(),
                Value<String?> disclosureAcknowledgedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => IdentityProfilesCompanion(
                id: id,
                anonymousId: anonymousId,
                publicKeyB64: publicKeyB64,
                publicKeyFingerprint: publicKeyFingerprint,
                displayHandle: displayHandle,
                disclosureAcknowledgedAt: disclosureAcknowledgedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String anonymousId,
                required String publicKeyB64,
                required String publicKeyFingerprint,
                required String displayHandle,
                Value<String?> disclosureAcknowledgedAt = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => IdentityProfilesCompanion.insert(
                id: id,
                anonymousId: anonymousId,
                publicKeyB64: publicKeyB64,
                publicKeyFingerprint: publicKeyFingerprint,
                displayHandle: displayHandle,
                disclosureAcknowledgedAt: disclosureAcknowledgedAt,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$IdentityProfilesTable, IdentityProfileRow>(
                    table,
                  ),
                  BaseReferences<
                    _$AppDatabase,
                    $IdentityProfilesTable,
                    IdentityProfileRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$IdentityProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $IdentityProfilesTable,
      IdentityProfileRow,
      $$IdentityProfilesTableFilterComposer,
      $$IdentityProfilesTableOrderingComposer,
      $$IdentityProfilesTableAnnotationComposer,
      $$IdentityProfilesTableCreateCompanionBuilder,
      $$IdentityProfilesTableUpdateCompanionBuilder,
      (
        IdentityProfileRow,
        BaseReferences<
          _$AppDatabase,
          $IdentityProfilesTable,
          IdentityProfileRow
        >,
      ),
      IdentityProfileRow,
      PrefetchHooks Function()
    >;
typedef $$CloudAccountTableCreateCompanionBuilder =
    CloudAccountCompanion Function({
      Value<String> id,
      Value<String?> userId,
      Value<String?> primaryHandle,
      Value<String> accountState,
      Value<String> visibilityTier,
      Value<int> lastPulledRev,
      Value<String?> lastSyncedAt,
      Value<String?> lastSyncError,
      Value<String?> claimIdempotencyKey,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$CloudAccountTableUpdateCompanionBuilder =
    CloudAccountCompanion Function({
      Value<String> id,
      Value<String?> userId,
      Value<String?> primaryHandle,
      Value<String> accountState,
      Value<String> visibilityTier,
      Value<int> lastPulledRev,
      Value<String?> lastSyncedAt,
      Value<String?> lastSyncError,
      Value<String?> claimIdempotencyKey,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$CloudAccountTableFilterComposer
    extends Composer<_$AppDatabase, $CloudAccountTable> {
  $$CloudAccountTableFilterComposer({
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

  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get primaryHandle => $composableBuilder(
    column: $table.primaryHandle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get accountState => $composableBuilder(
    column: $table.accountState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get visibilityTier => $composableBuilder(
    column: $table.visibilityTier,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastPulledRev => $composableBuilder(
    column: $table.lastPulledRev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSyncError => $composableBuilder(
    column: $table.lastSyncError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get claimIdempotencyKey => $composableBuilder(
    column: $table.claimIdempotencyKey,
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

class $$CloudAccountTableOrderingComposer
    extends Composer<_$AppDatabase, $CloudAccountTable> {
  $$CloudAccountTableOrderingComposer({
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

  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get primaryHandle => $composableBuilder(
    column: $table.primaryHandle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get accountState => $composableBuilder(
    column: $table.accountState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get visibilityTier => $composableBuilder(
    column: $table.visibilityTier,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastPulledRev => $composableBuilder(
    column: $table.lastPulledRev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSyncError => $composableBuilder(
    column: $table.lastSyncError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get claimIdempotencyKey => $composableBuilder(
    column: $table.claimIdempotencyKey,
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

class $$CloudAccountTableAnnotationComposer
    extends Composer<_$AppDatabase, $CloudAccountTable> {
  $$CloudAccountTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get primaryHandle => $composableBuilder(
    column: $table.primaryHandle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get accountState => $composableBuilder(
    column: $table.accountState,
    builder: (column) => column,
  );

  GeneratedColumn<String> get visibilityTier => $composableBuilder(
    column: $table.visibilityTier,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastPulledRev => $composableBuilder(
    column: $table.lastPulledRev,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSyncError => $composableBuilder(
    column: $table.lastSyncError,
    builder: (column) => column,
  );

  GeneratedColumn<String> get claimIdempotencyKey => $composableBuilder(
    column: $table.claimIdempotencyKey,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$CloudAccountTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CloudAccountTable,
          CloudAccountRow,
          $$CloudAccountTableFilterComposer,
          $$CloudAccountTableOrderingComposer,
          $$CloudAccountTableAnnotationComposer,
          $$CloudAccountTableCreateCompanionBuilder,
          $$CloudAccountTableUpdateCompanionBuilder,
          (
            CloudAccountRow,
            BaseReferences<_$AppDatabase, $CloudAccountTable, CloudAccountRow>,
          ),
          CloudAccountRow,
          PrefetchHooks Function()
        > {
  $$CloudAccountTableTableManager(_$AppDatabase db, $CloudAccountTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CloudAccountTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CloudAccountTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CloudAccountTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> userId = const Value.absent(),
                Value<String?> primaryHandle = const Value.absent(),
                Value<String> accountState = const Value.absent(),
                Value<String> visibilityTier = const Value.absent(),
                Value<int> lastPulledRev = const Value.absent(),
                Value<String?> lastSyncedAt = const Value.absent(),
                Value<String?> lastSyncError = const Value.absent(),
                Value<String?> claimIdempotencyKey = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CloudAccountCompanion(
                id: id,
                userId: userId,
                primaryHandle: primaryHandle,
                accountState: accountState,
                visibilityTier: visibilityTier,
                lastPulledRev: lastPulledRev,
                lastSyncedAt: lastSyncedAt,
                lastSyncError: lastSyncError,
                claimIdempotencyKey: claimIdempotencyKey,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String?> userId = const Value.absent(),
                Value<String?> primaryHandle = const Value.absent(),
                Value<String> accountState = const Value.absent(),
                Value<String> visibilityTier = const Value.absent(),
                Value<int> lastPulledRev = const Value.absent(),
                Value<String?> lastSyncedAt = const Value.absent(),
                Value<String?> lastSyncError = const Value.absent(),
                Value<String?> claimIdempotencyKey = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => CloudAccountCompanion.insert(
                id: id,
                userId: userId,
                primaryHandle: primaryHandle,
                accountState: accountState,
                visibilityTier: visibilityTier,
                lastPulledRev: lastPulledRev,
                lastSyncedAt: lastSyncedAt,
                lastSyncError: lastSyncError,
                claimIdempotencyKey: claimIdempotencyKey,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CloudAccountTable, CloudAccountRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $CloudAccountTable,
                    CloudAccountRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CloudAccountTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CloudAccountTable,
      CloudAccountRow,
      $$CloudAccountTableFilterComposer,
      $$CloudAccountTableOrderingComposer,
      $$CloudAccountTableAnnotationComposer,
      $$CloudAccountTableCreateCompanionBuilder,
      $$CloudAccountTableUpdateCompanionBuilder,
      (
        CloudAccountRow,
        BaseReferences<_$AppDatabase, $CloudAccountTable, CloudAccountRow>,
      ),
      CloudAccountRow,
      PrefetchHooks Function()
    >;
typedef $$HabitsTableCreateCompanionBuilder = HabitsCompanion Function({
  required String id,
  required String title,
  Value<String?> description,
  required String iconKey,
  required String colorKey,
  required String frequencyType,
  required int targetDaysPerWeek,
  required int restDaysPerWeek,
  Value<int> initialShields,
  Value<int> shieldsRemaining,
  required String createdAt,
  required String updatedAt,
  Value<String?> archivedAt,
  Value<String?> deletedAt,
  Value<int> rowid,
});
typedef $$HabitsTableUpdateCompanionBuilder = HabitsCompanion Function({
  Value<String> id,
  Value<String> title,
  Value<String?> description,
  Value<String> iconKey,
  Value<String> colorKey,
  Value<String> frequencyType,
  Value<int> targetDaysPerWeek,
  Value<int> restDaysPerWeek,
  Value<int> initialShields,
  Value<int> shieldsRemaining,
  Value<String> createdAt,
  Value<String> updatedAt,
  Value<String?> archivedAt,
  Value<String?> deletedAt,
  Value<int> rowid,
});

final class $$HabitsTableReferences
    extends BaseReferences<_$AppDatabase, $HabitsTable, HabitRow> {
  $$HabitsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$HabitPausePeriodsTable, List<HabitPausePeriod>>
  _habitPausePeriodsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.habitPausePeriods,
        aliasName: 'habits__id__habit_pause_periods__habit_id',
      );

  $$HabitPausePeriodsTableProcessedTableManager get habitPausePeriodsRefs {
    final manager = $$HabitPausePeriodsTableTableManager(
      $_db,
      $_db.habitPausePeriods,
    ).filter((f) => f.habitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _habitPausePeriodsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$CheckInsTable, List<CheckInRow>>
  _checkInsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.checkIns,
    aliasName: 'habits__id__check_ins__habit_id',
  );

  $$CheckInsTableProcessedTableManager get checkInsRefs {
    final manager = $$CheckInsTableTableManager(
      $_db,
      $_db.checkIns,
    ).filter((f) => f.habitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_checkInsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ShieldUsagesTable, List<ShieldUsageRow>>
  _shieldUsagesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.shieldUsages,
    aliasName: 'habits__id__shield_usages__habit_id',
  );

  $$ShieldUsagesTableProcessedTableManager get shieldUsagesRefs {
    final manager = $$ShieldUsagesTableTableManager(
      $_db,
      $_db.shieldUsages,
    ).filter((f) => f.habitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_shieldUsagesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$BadgeUnlocksTable, List<BadgeUnlockRow>>
  _badgeUnlocksRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.badgeUnlocks,
    aliasName: 'habits__id__badge_unlocks__habit_id',
  );

  $$BadgeUnlocksTableProcessedTableManager get badgeUnlocksRefs {
    final manager = $$BadgeUnlocksTableTableManager(
      $_db,
      $_db.badgeUnlocks,
    ).filter((f) => f.habitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_badgeUnlocksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$HabitsTableFilterComposer
    extends Composer<_$AppDatabase, $HabitsTable> {
  $$HabitsTableFilterComposer({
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

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get frequencyType => $composableBuilder(
    column: $table.frequencyType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get targetDaysPerWeek => $composableBuilder(
    column: $table.targetDaysPerWeek,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get restDaysPerWeek => $composableBuilder(
    column: $table.restDaysPerWeek,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get initialShields => $composableBuilder(
    column: $table.initialShields,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get shieldsRemaining => $composableBuilder(
    column: $table.shieldsRemaining,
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

  ColumnFilters<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> habitPausePeriodsRefs(
    Expression<bool> Function($$HabitPausePeriodsTableFilterComposer f) f,
  ) {
    final $$HabitPausePeriodsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitPausePeriods,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitPausePeriodsTableFilterComposer(
            $db: $db,
            $table: $db.habitPausePeriods,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> checkInsRefs(
    Expression<bool> Function($$CheckInsTableFilterComposer f) f,
  ) {
    final $$CheckInsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.checkIns,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CheckInsTableFilterComposer(
            $db: $db,
            $table: $db.checkIns,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> shieldUsagesRefs(
    Expression<bool> Function($$ShieldUsagesTableFilterComposer f) f,
  ) {
    final $$ShieldUsagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.shieldUsages,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShieldUsagesTableFilterComposer(
            $db: $db,
            $table: $db.shieldUsages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> badgeUnlocksRefs(
    Expression<bool> Function($$BadgeUnlocksTableFilterComposer f) f,
  ) {
    final $$BadgeUnlocksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.badgeUnlocks,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BadgeUnlocksTableFilterComposer(
            $db: $db,
            $table: $db.badgeUnlocks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$HabitsTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitsTable> {
  $$HabitsTableOrderingComposer({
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

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get iconKey => $composableBuilder(
    column: $table.iconKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get colorKey => $composableBuilder(
    column: $table.colorKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get frequencyType => $composableBuilder(
    column: $table.frequencyType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get targetDaysPerWeek => $composableBuilder(
    column: $table.targetDaysPerWeek,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get restDaysPerWeek => $composableBuilder(
    column: $table.restDaysPerWeek,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get initialShields => $composableBuilder(
    column: $table.initialShields,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get shieldsRemaining => $composableBuilder(
    column: $table.shieldsRemaining,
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

  ColumnOrderings<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HabitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitsTable> {
  $$HabitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<String> get iconKey =>
      $composableBuilder(column: $table.iconKey, builder: (column) => column);

  GeneratedColumn<String> get colorKey =>
      $composableBuilder(column: $table.colorKey, builder: (column) => column);

  GeneratedColumn<String> get frequencyType => $composableBuilder(
    column: $table.frequencyType,
    builder: (column) => column,
  );

  GeneratedColumn<int> get targetDaysPerWeek => $composableBuilder(
    column: $table.targetDaysPerWeek,
    builder: (column) => column,
  );

  GeneratedColumn<int> get restDaysPerWeek => $composableBuilder(
    column: $table.restDaysPerWeek,
    builder: (column) => column,
  );

  GeneratedColumn<int> get initialShields => $composableBuilder(
    column: $table.initialShields,
    builder: (column) => column,
  );

  GeneratedColumn<int> get shieldsRemaining => $composableBuilder(
    column: $table.shieldsRemaining,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get archivedAt => $composableBuilder(
    column: $table.archivedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  Expression<T> habitPausePeriodsRefs<T extends Object>(
    Expression<T> Function($$HabitPausePeriodsTableAnnotationComposer a) f,
  ) {
    final $$HabitPausePeriodsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.habitPausePeriods,
          getReferencedColumn: (t) => t.habitId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$HabitPausePeriodsTableAnnotationComposer(
                $db: $db,
                $table: $db.habitPausePeriods,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> checkInsRefs<T extends Object>(
    Expression<T> Function($$CheckInsTableAnnotationComposer a) f,
  ) {
    final $$CheckInsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.checkIns,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$CheckInsTableAnnotationComposer(
            $db: $db,
            $table: $db.checkIns,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> shieldUsagesRefs<T extends Object>(
    Expression<T> Function($$ShieldUsagesTableAnnotationComposer a) f,
  ) {
    final $$ShieldUsagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.shieldUsages,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ShieldUsagesTableAnnotationComposer(
            $db: $db,
            $table: $db.shieldUsages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> badgeUnlocksRefs<T extends Object>(
    Expression<T> Function($$BadgeUnlocksTableAnnotationComposer a) f,
  ) {
    final $$BadgeUnlocksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.badgeUnlocks,
      getReferencedColumn: (t) => t.habitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$BadgeUnlocksTableAnnotationComposer(
            $db: $db,
            $table: $db.badgeUnlocks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$HabitsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitsTable,
          HabitRow,
          $$HabitsTableFilterComposer,
          $$HabitsTableOrderingComposer,
          $$HabitsTableAnnotationComposer,
          $$HabitsTableCreateCompanionBuilder,
          $$HabitsTableUpdateCompanionBuilder,
          (HabitRow, $$HabitsTableReferences),
          HabitRow,
          PrefetchHooks Function({
            bool habitPausePeriodsRefs,
            bool checkInsRefs,
            bool shieldUsagesRefs,
            bool badgeUnlocksRefs,
          })
        > {
  $$HabitsTableTableManager(_$AppDatabase db, $HabitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<String> iconKey = const Value.absent(),
                Value<String> colorKey = const Value.absent(),
                Value<String> frequencyType = const Value.absent(),
                Value<int> targetDaysPerWeek = const Value.absent(),
                Value<int> restDaysPerWeek = const Value.absent(),
                Value<int> initialShields = const Value.absent(),
                Value<int> shieldsRemaining = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> archivedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitsCompanion(
                id: id,
                title: title,
                description: description,
                iconKey: iconKey,
                colorKey: colorKey,
                frequencyType: frequencyType,
                targetDaysPerWeek: targetDaysPerWeek,
                restDaysPerWeek: restDaysPerWeek,
                initialShields: initialShields,
                shieldsRemaining: shieldsRemaining,
                createdAt: createdAt,
                updatedAt: updatedAt,
                archivedAt: archivedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                Value<String?> description = const Value.absent(),
                required String iconKey,
                required String colorKey,
                required String frequencyType,
                required int targetDaysPerWeek,
                required int restDaysPerWeek,
                Value<int> initialShields = const Value.absent(),
                Value<int> shieldsRemaining = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> archivedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitsCompanion.insert(
                id: id,
                title: title,
                description: description,
                iconKey: iconKey,
                colorKey: colorKey,
                frequencyType: frequencyType,
                targetDaysPerWeek: targetDaysPerWeek,
                restDaysPerWeek: restDaysPerWeek,
                initialShields: initialShields,
                shieldsRemaining: shieldsRemaining,
                createdAt: createdAt,
                updatedAt: updatedAt,
                archivedAt: archivedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitsTable, HabitRow>(table),
                  $$HabitsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                habitPausePeriodsRefs = false,
                checkInsRefs = false,
                shieldUsagesRefs = false,
                badgeUnlocksRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (habitPausePeriodsRefs) db.habitPausePeriods,
                    if (checkInsRefs) db.checkIns,
                    if (shieldUsagesRefs) db.shieldUsages,
                    if (badgeUnlocksRefs) db.badgeUnlocks,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (habitPausePeriodsRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitRow,
                          $HabitsTable,
                          HabitPausePeriod,
                          $HabitPausePeriodsTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitsTableReferences
                              ._habitPausePeriodsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitPausePeriodsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'habit_id',
                          typedResults: items,
                        ),
                      if (checkInsRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitRow,
                          $HabitsTable,
                          CheckInRow,
                          $CheckInsTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitsTableReferences
                              ._checkInsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitsTableReferences(
                                db,
                                table,
                                p0,
                              ).checkInsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'habit_id',
                          typedResults: items,
                        ),
                      if (shieldUsagesRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitRow,
                          $HabitsTable,
                          ShieldUsageRow,
                          $ShieldUsagesTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitsTableReferences
                              ._shieldUsagesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitsTableReferences(
                                db,
                                table,
                                p0,
                              ).shieldUsagesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'habit_id',
                          typedResults: items,
                        ),
                      if (badgeUnlocksRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitRow,
                          $HabitsTable,
                          BadgeUnlockRow,
                          $BadgeUnlocksTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitsTableReferences
                              ._badgeUnlocksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitsTableReferences(
                                db,
                                table,
                                p0,
                              ).badgeUnlocksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'habit_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$HabitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitsTable,
      HabitRow,
      $$HabitsTableFilterComposer,
      $$HabitsTableOrderingComposer,
      $$HabitsTableAnnotationComposer,
      $$HabitsTableCreateCompanionBuilder,
      $$HabitsTableUpdateCompanionBuilder,
      (HabitRow, $$HabitsTableReferences),
      HabitRow,
      PrefetchHooks Function({
        bool habitPausePeriodsRefs,
        bool checkInsRefs,
        bool shieldUsagesRefs,
        bool badgeUnlocksRefs,
      })
    >;
typedef $$HabitPausePeriodsTableCreateCompanionBuilder =
    HabitPausePeriodsCompanion Function({
      required String id,
      required String habitId,
      required String startDate,
      Value<String?> endDate,
      required String startedAt,
      Value<String?> endedAt,
      required String createdAt,
      Value<int> rowid,
    });
typedef $$HabitPausePeriodsTableUpdateCompanionBuilder =
    HabitPausePeriodsCompanion Function({
      Value<String> id,
      Value<String> habitId,
      Value<String> startDate,
      Value<String?> endDate,
      Value<String> startedAt,
      Value<String?> endedAt,
      Value<String> createdAt,
      Value<int> rowid,
    });

final class $$HabitPausePeriodsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $HabitPausePeriodsTable,
          HabitPausePeriod
        > {
  $$HabitPausePeriodsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $HabitsTable _habitIdTable(_$AppDatabase db) =>
      db.habits.createAlias('habit_pause_periods__habit_id__habits__id');

  $$HabitsTableProcessedTableManager get habitId {
    final $_column = $_itemColumn<String>('habit_id')!;

    final manager = $$HabitsTableTableManager(
      $_db,
      $_db.habits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_habitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitPausePeriodsTableFilterComposer
    extends Composer<_$AppDatabase, $HabitPausePeriodsTable> {
  $$HabitPausePeriodsTableFilterComposer({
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

  ColumnFilters<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get endedAt => $composableBuilder(
    column: $table.endedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$HabitsTableFilterComposer get habitId {
    final $$HabitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableFilterComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitPausePeriodsTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitPausePeriodsTable> {
  $$HabitPausePeriodsTableOrderingComposer({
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

  ColumnOrderings<String> get startDate => $composableBuilder(
    column: $table.startDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endDate => $composableBuilder(
    column: $table.endDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get endedAt => $composableBuilder(
    column: $table.endedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$HabitsTableOrderingComposer get habitId {
    final $$HabitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableOrderingComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitPausePeriodsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitPausePeriodsTable> {
  $$HabitPausePeriodsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get startDate =>
      $composableBuilder(column: $table.startDate, builder: (column) => column);

  GeneratedColumn<String> get endDate =>
      $composableBuilder(column: $table.endDate, builder: (column) => column);

  GeneratedColumn<String> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<String> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$HabitsTableAnnotationComposer get habitId {
    final $$HabitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableAnnotationComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitPausePeriodsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitPausePeriodsTable,
          HabitPausePeriod,
          $$HabitPausePeriodsTableFilterComposer,
          $$HabitPausePeriodsTableOrderingComposer,
          $$HabitPausePeriodsTableAnnotationComposer,
          $$HabitPausePeriodsTableCreateCompanionBuilder,
          $$HabitPausePeriodsTableUpdateCompanionBuilder,
          (HabitPausePeriod, $$HabitPausePeriodsTableReferences),
          HabitPausePeriod,
          PrefetchHooks Function({bool habitId})
        > {
  $$HabitPausePeriodsTableTableManager(
    _$AppDatabase db,
    $HabitPausePeriodsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitPausePeriodsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitPausePeriodsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitPausePeriodsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> habitId = const Value.absent(),
                Value<String> startDate = const Value.absent(),
                Value<String?> endDate = const Value.absent(),
                Value<String> startedAt = const Value.absent(),
                Value<String?> endedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitPausePeriodsCompanion(
                id: id,
                habitId: habitId,
                startDate: startDate,
                endDate: endDate,
                startedAt: startedAt,
                endedAt: endedAt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String habitId,
                required String startDate,
                Value<String?> endDate = const Value.absent(),
                required String startedAt,
                Value<String?> endedAt = const Value.absent(),
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => HabitPausePeriodsCompanion.insert(
                id: id,
                habitId: habitId,
                startDate: startDate,
                endDate: endDate,
                startedAt: startedAt,
                endedAt: endedAt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitPausePeriodsTable, HabitPausePeriod>(table),
                  $$HabitPausePeriodsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({habitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (habitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.habitId,
                        referencedTable: $$HabitPausePeriodsTableReferences
                            ._habitIdTable(db),
                        referencedColumn: $$HabitPausePeriodsTableReferences
                            ._habitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$HabitPausePeriodsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitPausePeriodsTable,
      HabitPausePeriod,
      $$HabitPausePeriodsTableFilterComposer,
      $$HabitPausePeriodsTableOrderingComposer,
      $$HabitPausePeriodsTableAnnotationComposer,
      $$HabitPausePeriodsTableCreateCompanionBuilder,
      $$HabitPausePeriodsTableUpdateCompanionBuilder,
      (HabitPausePeriod, $$HabitPausePeriodsTableReferences),
      HabitPausePeriod,
      PrefetchHooks Function({bool habitId})
    >;
typedef $$CheckInsTableCreateCompanionBuilder = CheckInsCompanion Function({
  required String id,
  required String habitId,
  required String localDate,
  Value<String?> note,
  required String createdAt,
  required String updatedAt,
  Value<String?> deletedAt,
  Value<int> rowid,
});
typedef $$CheckInsTableUpdateCompanionBuilder = CheckInsCompanion Function({
  Value<String> id,
  Value<String> habitId,
  Value<String> localDate,
  Value<String?> note,
  Value<String> createdAt,
  Value<String> updatedAt,
  Value<String?> deletedAt,
  Value<int> rowid,
});

final class $$CheckInsTableReferences
    extends BaseReferences<_$AppDatabase, $CheckInsTable, CheckInRow> {
  $$CheckInsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $HabitsTable _habitIdTable(_$AppDatabase db) =>
      db.habits.createAlias('check_ins__habit_id__habits__id');

  $$HabitsTableProcessedTableManager get habitId {
    final $_column = $_itemColumn<String>('habit_id')!;

    final manager = $$HabitsTableTableManager(
      $_db,
      $_db.habits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_habitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$CheckInsTableFilterComposer
    extends Composer<_$AppDatabase, $CheckInsTable> {
  $$CheckInsTableFilterComposer({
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

  ColumnFilters<String> get localDate => $composableBuilder(
    column: $table.localDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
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

  $$HabitsTableFilterComposer get habitId {
    final $$HabitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableFilterComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CheckInsTableOrderingComposer
    extends Composer<_$AppDatabase, $CheckInsTable> {
  $$CheckInsTableOrderingComposer({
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

  ColumnOrderings<String> get localDate => $composableBuilder(
    column: $table.localDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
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

  $$HabitsTableOrderingComposer get habitId {
    final $$HabitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableOrderingComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CheckInsTableAnnotationComposer
    extends Composer<_$AppDatabase, $CheckInsTable> {
  $$CheckInsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get localDate =>
      $composableBuilder(column: $table.localDate, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  $$HabitsTableAnnotationComposer get habitId {
    final $$HabitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableAnnotationComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$CheckInsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CheckInsTable,
          CheckInRow,
          $$CheckInsTableFilterComposer,
          $$CheckInsTableOrderingComposer,
          $$CheckInsTableAnnotationComposer,
          $$CheckInsTableCreateCompanionBuilder,
          $$CheckInsTableUpdateCompanionBuilder,
          (CheckInRow, $$CheckInsTableReferences),
          CheckInRow,
          PrefetchHooks Function({bool habitId})
        > {
  $$CheckInsTableTableManager(_$AppDatabase db, $CheckInsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CheckInsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CheckInsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CheckInsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> habitId = const Value.absent(),
                Value<String> localDate = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CheckInsCompanion(
                id: id,
                habitId: habitId,
                localDate: localDate,
                note: note,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String habitId,
                required String localDate,
                Value<String?> note = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => CheckInsCompanion.insert(
                id: id,
                habitId: habitId,
                localDate: localDate,
                note: note,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CheckInsTable, CheckInRow>(table),
                  $$CheckInsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({habitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (habitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.habitId,
                        referencedTable: $$CheckInsTableReferences
                            ._habitIdTable(db),
                        referencedColumn: $$CheckInsTableReferences
                            ._habitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$CheckInsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CheckInsTable,
      CheckInRow,
      $$CheckInsTableFilterComposer,
      $$CheckInsTableOrderingComposer,
      $$CheckInsTableAnnotationComposer,
      $$CheckInsTableCreateCompanionBuilder,
      $$CheckInsTableUpdateCompanionBuilder,
      (CheckInRow, $$CheckInsTableReferences),
      CheckInRow,
      PrefetchHooks Function({bool habitId})
    >;
typedef $$ShieldUsagesTableCreateCompanionBuilder =
    ShieldUsagesCompanion Function({
      required String id,
      required String habitId,
      required String coveredDate,
      required String reason,
      required String createdAt,
      Value<int> rowid,
    });
typedef $$ShieldUsagesTableUpdateCompanionBuilder =
    ShieldUsagesCompanion Function({
      Value<String> id,
      Value<String> habitId,
      Value<String> coveredDate,
      Value<String> reason,
      Value<String> createdAt,
      Value<int> rowid,
    });

final class $$ShieldUsagesTableReferences
    extends BaseReferences<_$AppDatabase, $ShieldUsagesTable, ShieldUsageRow> {
  $$ShieldUsagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $HabitsTable _habitIdTable(_$AppDatabase db) =>
      db.habits.createAlias('shield_usages__habit_id__habits__id');

  $$HabitsTableProcessedTableManager get habitId {
    final $_column = $_itemColumn<String>('habit_id')!;

    final manager = $$HabitsTableTableManager(
      $_db,
      $_db.habits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_habitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ShieldUsagesTableFilterComposer
    extends Composer<_$AppDatabase, $ShieldUsagesTable> {
  $$ShieldUsagesTableFilterComposer({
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

  ColumnFilters<String> get coveredDate => $composableBuilder(
    column: $table.coveredDate,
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

  $$HabitsTableFilterComposer get habitId {
    final $$HabitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableFilterComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShieldUsagesTableOrderingComposer
    extends Composer<_$AppDatabase, $ShieldUsagesTable> {
  $$ShieldUsagesTableOrderingComposer({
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

  ColumnOrderings<String> get coveredDate => $composableBuilder(
    column: $table.coveredDate,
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

  $$HabitsTableOrderingComposer get habitId {
    final $$HabitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableOrderingComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShieldUsagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ShieldUsagesTable> {
  $$ShieldUsagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get coveredDate => $composableBuilder(
    column: $table.coveredDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get reason =>
      $composableBuilder(column: $table.reason, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$HabitsTableAnnotationComposer get habitId {
    final $$HabitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableAnnotationComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ShieldUsagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ShieldUsagesTable,
          ShieldUsageRow,
          $$ShieldUsagesTableFilterComposer,
          $$ShieldUsagesTableOrderingComposer,
          $$ShieldUsagesTableAnnotationComposer,
          $$ShieldUsagesTableCreateCompanionBuilder,
          $$ShieldUsagesTableUpdateCompanionBuilder,
          (ShieldUsageRow, $$ShieldUsagesTableReferences),
          ShieldUsageRow,
          PrefetchHooks Function({bool habitId})
        > {
  $$ShieldUsagesTableTableManager(_$AppDatabase db, $ShieldUsagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ShieldUsagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ShieldUsagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ShieldUsagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> habitId = const Value.absent(),
                Value<String> coveredDate = const Value.absent(),
                Value<String> reason = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ShieldUsagesCompanion(
                id: id,
                habitId: habitId,
                coveredDate: coveredDate,
                reason: reason,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String habitId,
                required String coveredDate,
                required String reason,
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ShieldUsagesCompanion.insert(
                id: id,
                habitId: habitId,
                coveredDate: coveredDate,
                reason: reason,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ShieldUsagesTable, ShieldUsageRow>(table),
                  $$ShieldUsagesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({habitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (habitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.habitId,
                        referencedTable: $$ShieldUsagesTableReferences
                            ._habitIdTable(db),
                        referencedColumn: $$ShieldUsagesTableReferences
                            ._habitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ShieldUsagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ShieldUsagesTable,
      ShieldUsageRow,
      $$ShieldUsagesTableFilterComposer,
      $$ShieldUsagesTableOrderingComposer,
      $$ShieldUsagesTableAnnotationComposer,
      $$ShieldUsagesTableCreateCompanionBuilder,
      $$ShieldUsagesTableUpdateCompanionBuilder,
      (ShieldUsageRow, $$ShieldUsagesTableReferences),
      ShieldUsageRow,
      PrefetchHooks Function({bool habitId})
    >;
typedef $$BadgeUnlocksTableCreateCompanionBuilder =
    BadgeUnlocksCompanion Function({
      required String badgeId,
      Value<String?> habitId,
      required String unlockedAt,
      Value<int> rowid,
    });
typedef $$BadgeUnlocksTableUpdateCompanionBuilder =
    BadgeUnlocksCompanion Function({
      Value<String> badgeId,
      Value<String?> habitId,
      Value<String> unlockedAt,
      Value<int> rowid,
    });

final class $$BadgeUnlocksTableReferences
    extends BaseReferences<_$AppDatabase, $BadgeUnlocksTable, BadgeUnlockRow> {
  $$BadgeUnlocksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $HabitsTable _habitIdTable(_$AppDatabase db) =>
      db.habits.createAlias('badge_unlocks__habit_id__habits__id');

  $$HabitsTableProcessedTableManager? get habitId {
    final $_column = $_itemColumn<String>('habit_id');
    if ($_column == null) return null;
    final manager = $$HabitsTableTableManager(
      $_db,
      $_db.habits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_habitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$BadgeUnlocksTableFilterComposer
    extends Composer<_$AppDatabase, $BadgeUnlocksTable> {
  $$BadgeUnlocksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get badgeId => $composableBuilder(
    column: $table.badgeId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get unlockedAt => $composableBuilder(
    column: $table.unlockedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$HabitsTableFilterComposer get habitId {
    final $$HabitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableFilterComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BadgeUnlocksTableOrderingComposer
    extends Composer<_$AppDatabase, $BadgeUnlocksTable> {
  $$BadgeUnlocksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get badgeId => $composableBuilder(
    column: $table.badgeId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get unlockedAt => $composableBuilder(
    column: $table.unlockedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$HabitsTableOrderingComposer get habitId {
    final $$HabitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableOrderingComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BadgeUnlocksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BadgeUnlocksTable> {
  $$BadgeUnlocksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get badgeId =>
      $composableBuilder(column: $table.badgeId, builder: (column) => column);

  GeneratedColumn<String> get unlockedAt => $composableBuilder(
    column: $table.unlockedAt,
    builder: (column) => column,
  );

  $$HabitsTableAnnotationComposer get habitId {
    final $$HabitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.habitId,
      referencedTable: $db.habits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitsTableAnnotationComposer(
            $db: $db,
            $table: $db.habits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$BadgeUnlocksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BadgeUnlocksTable,
          BadgeUnlockRow,
          $$BadgeUnlocksTableFilterComposer,
          $$BadgeUnlocksTableOrderingComposer,
          $$BadgeUnlocksTableAnnotationComposer,
          $$BadgeUnlocksTableCreateCompanionBuilder,
          $$BadgeUnlocksTableUpdateCompanionBuilder,
          (BadgeUnlockRow, $$BadgeUnlocksTableReferences),
          BadgeUnlockRow,
          PrefetchHooks Function({bool habitId})
        > {
  $$BadgeUnlocksTableTableManager(_$AppDatabase db, $BadgeUnlocksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BadgeUnlocksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BadgeUnlocksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BadgeUnlocksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> badgeId = const Value.absent(),
                Value<String?> habitId = const Value.absent(),
                Value<String> unlockedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BadgeUnlocksCompanion(
                badgeId: badgeId,
                habitId: habitId,
                unlockedAt: unlockedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String badgeId,
                Value<String?> habitId = const Value.absent(),
                required String unlockedAt,
                Value<int> rowid = const Value.absent(),
              }) => BadgeUnlocksCompanion.insert(
                badgeId: badgeId,
                habitId: habitId,
                unlockedAt: unlockedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$BadgeUnlocksTable, BadgeUnlockRow>(table),
                  $$BadgeUnlocksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({habitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (habitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.habitId,
                        referencedTable: $$BadgeUnlocksTableReferences
                            ._habitIdTable(db),
                        referencedColumn: $$BadgeUnlocksTableReferences
                            ._habitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$BadgeUnlocksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BadgeUnlocksTable,
      BadgeUnlockRow,
      $$BadgeUnlocksTableFilterComposer,
      $$BadgeUnlocksTableOrderingComposer,
      $$BadgeUnlocksTableAnnotationComposer,
      $$BadgeUnlocksTableCreateCompanionBuilder,
      $$BadgeUnlocksTableUpdateCompanionBuilder,
      (BadgeUnlockRow, $$BadgeUnlocksTableReferences),
      BadgeUnlockRow,
      PrefetchHooks Function({bool habitId})
    >;
typedef $$SyncOutboxTableCreateCompanionBuilder = SyncOutboxCompanion Function({
  required String id,
  required String entityType,
  required String entityId,
  required String operation,
  required String payloadJson,
  required String createdAt,
  Value<int> attempts,
  Value<String?> lastError,
  Value<String?> nextAttemptAt,
  Value<String?> deadAt,
  Value<int> rowid,
});
typedef $$SyncOutboxTableUpdateCompanionBuilder = SyncOutboxCompanion Function({
  Value<String> id,
  Value<String> entityType,
  Value<String> entityId,
  Value<String> operation,
  Value<String> payloadJson,
  Value<String> createdAt,
  Value<int> attempts,
  Value<String?> lastError,
  Value<String?> nextAttemptAt,
  Value<String?> deadAt,
  Value<int> rowid,
});

class $$SyncOutboxTableFilterComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableFilterComposer({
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

  ColumnFilters<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get deadAt => $composableBuilder(
    column: $table.deadAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SyncOutboxTableOrderingComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableOrderingComposer({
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

  ColumnOrderings<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get entityId => $composableBuilder(
    column: $table.entityId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get operation => $composableBuilder(
    column: $table.operation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get attempts => $composableBuilder(
    column: $table.attempts,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastError => $composableBuilder(
    column: $table.lastError,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get deadAt => $composableBuilder(
    column: $table.deadAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SyncOutboxTableAnnotationComposer
    extends Composer<_$AppDatabase, $SyncOutboxTable> {
  $$SyncOutboxTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get entityType => $composableBuilder(
    column: $table.entityType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get entityId =>
      $composableBuilder(column: $table.entityId, builder: (column) => column);

  GeneratedColumn<String> get operation =>
      $composableBuilder(column: $table.operation, builder: (column) => column);

  GeneratedColumn<String> get payloadJson => $composableBuilder(
    column: $table.payloadJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get attempts =>
      $composableBuilder(column: $table.attempts, builder: (column) => column);

  GeneratedColumn<String> get lastError =>
      $composableBuilder(column: $table.lastError, builder: (column) => column);

  GeneratedColumn<String> get nextAttemptAt => $composableBuilder(
    column: $table.nextAttemptAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get deadAt =>
      $composableBuilder(column: $table.deadAt, builder: (column) => column);
}

class $$SyncOutboxTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SyncOutboxTable,
          SyncOutboxRow,
          $$SyncOutboxTableFilterComposer,
          $$SyncOutboxTableOrderingComposer,
          $$SyncOutboxTableAnnotationComposer,
          $$SyncOutboxTableCreateCompanionBuilder,
          $$SyncOutboxTableUpdateCompanionBuilder,
          (
            SyncOutboxRow,
            BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxRow>,
          ),
          SyncOutboxRow,
          PrefetchHooks Function()
        > {
  $$SyncOutboxTableTableManager(_$AppDatabase db, $SyncOutboxTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SyncOutboxTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SyncOutboxTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SyncOutboxTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> entityType = const Value.absent(),
                Value<String> entityId = const Value.absent(),
                Value<String> operation = const Value.absent(),
                Value<String> payloadJson = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> attempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<String?> nextAttemptAt = const Value.absent(),
                Value<String?> deadAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncOutboxCompanion(
                id: id,
                entityType: entityType,
                entityId: entityId,
                operation: operation,
                payloadJson: payloadJson,
                createdAt: createdAt,
                attempts: attempts,
                lastError: lastError,
                nextAttemptAt: nextAttemptAt,
                deadAt: deadAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String entityType,
                required String entityId,
                required String operation,
                required String payloadJson,
                required String createdAt,
                Value<int> attempts = const Value.absent(),
                Value<String?> lastError = const Value.absent(),
                Value<String?> nextAttemptAt = const Value.absent(),
                Value<String?> deadAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SyncOutboxCompanion.insert(
                id: id,
                entityType: entityType,
                entityId: entityId,
                operation: operation,
                payloadJson: payloadJson,
                createdAt: createdAt,
                attempts: attempts,
                lastError: lastError,
                nextAttemptAt: nextAttemptAt,
                deadAt: deadAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SyncOutboxTable, SyncOutboxRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $SyncOutboxTable,
                    SyncOutboxRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$SyncOutboxTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SyncOutboxTable,
      SyncOutboxRow,
      $$SyncOutboxTableFilterComposer,
      $$SyncOutboxTableOrderingComposer,
      $$SyncOutboxTableAnnotationComposer,
      $$SyncOutboxTableCreateCompanionBuilder,
      $$SyncOutboxTableUpdateCompanionBuilder,
      (
        SyncOutboxRow,
        BaseReferences<_$AppDatabase, $SyncOutboxTable, SyncOutboxRow>,
      ),
      SyncOutboxRow,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$IdentityProfilesTableTableManager get identityProfiles =>
      $$IdentityProfilesTableTableManager(_db, _db.identityProfiles);
  $$CloudAccountTableTableManager get cloudAccount =>
      $$CloudAccountTableTableManager(_db, _db.cloudAccount);
  $$HabitsTableTableManager get habits =>
      $$HabitsTableTableManager(_db, _db.habits);
  $$HabitPausePeriodsTableTableManager get habitPausePeriods =>
      $$HabitPausePeriodsTableTableManager(_db, _db.habitPausePeriods);
  $$CheckInsTableTableManager get checkIns =>
      $$CheckInsTableTableManager(_db, _db.checkIns);
  $$ShieldUsagesTableTableManager get shieldUsages =>
      $$ShieldUsagesTableTableManager(_db, _db.shieldUsages);
  $$BadgeUnlocksTableTableManager get badgeUnlocks =>
      $$BadgeUnlocksTableTableManager(_db, _db.badgeUnlocks);
  $$SyncOutboxTableTableManager get syncOutbox =>
      $$SyncOutboxTableTableManager(_db, _db.syncOutbox);
}
