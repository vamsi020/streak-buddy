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
  static const VerificationMeta _lastPulseRevMeta = const VerificationMeta(
    'lastPulseRev',
  );
  @override
  late final GeneratedColumn<int> lastPulseRev = GeneratedColumn<int>(
    'last_pulse_rev',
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
  static const VerificationMeta _lastGroupsPulledAtMeta =
      const VerificationMeta('lastGroupsPulledAt');
  @override
  late final GeneratedColumn<String> lastGroupsPulledAt =
      GeneratedColumn<String>(
        'last_groups_pulled_at',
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
    lastPulseRev,
    lastSyncedAt,
    lastGroupsPulledAt,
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
    if (data.containsKey('last_pulse_rev')) {
      context.handle(
        _lastPulseRevMeta,
        lastPulseRev.isAcceptableOrUnknown(
          data['last_pulse_rev']!,
          _lastPulseRevMeta,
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
    if (data.containsKey('last_groups_pulled_at')) {
      context.handle(
        _lastGroupsPulledAtMeta,
        lastGroupsPulledAt.isAcceptableOrUnknown(
          data['last_groups_pulled_at']!,
          _lastGroupsPulledAtMeta,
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
      lastPulseRev: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_pulse_rev'],
      )!,
      lastSyncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_synced_at'],
      ),
      lastGroupsPulledAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_groups_pulled_at'],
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

  /// Incremental cursor for `pulse_pull` (reset on disconnect or user switch).
  final int lastPulseRev;
  final String? lastSyncedAt;

  /// Timestamp of the last committed Habit Groups snapshot (independent of
  /// Slice 2 incremental sync freshness).
  final String? lastGroupsPulledAt;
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
    required this.lastPulseRev,
    this.lastSyncedAt,
    this.lastGroupsPulledAt,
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
    map['last_pulse_rev'] = Variable<int>(lastPulseRev);
    if (!nullToAbsent || lastSyncedAt != null) {
      map['last_synced_at'] = Variable<String>(lastSyncedAt);
    }
    if (!nullToAbsent || lastGroupsPulledAt != null) {
      map['last_groups_pulled_at'] = Variable<String>(lastGroupsPulledAt);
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
      lastPulseRev: Value(lastPulseRev),
      lastSyncedAt: lastSyncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastSyncedAt),
      lastGroupsPulledAt: lastGroupsPulledAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastGroupsPulledAt),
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
      lastPulseRev: serializer.fromJson<int>(json['lastPulseRev']),
      lastSyncedAt: serializer.fromJson<String?>(json['lastSyncedAt']),
      lastGroupsPulledAt: serializer.fromJson<String?>(
        json['lastGroupsPulledAt'],
      ),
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
      'lastPulseRev': serializer.toJson<int>(lastPulseRev),
      'lastSyncedAt': serializer.toJson<String?>(lastSyncedAt),
      'lastGroupsPulledAt': serializer.toJson<String?>(lastGroupsPulledAt),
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
    int? lastPulseRev,
    Value<String?> lastSyncedAt = const Value.absent(),
    Value<String?> lastGroupsPulledAt = const Value.absent(),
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
    lastPulseRev: lastPulseRev ?? this.lastPulseRev,
    lastSyncedAt: lastSyncedAt.present ? lastSyncedAt.value : this.lastSyncedAt,
    lastGroupsPulledAt: lastGroupsPulledAt.present
        ? lastGroupsPulledAt.value
        : this.lastGroupsPulledAt,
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
      lastPulseRev: data.lastPulseRev.present
          ? data.lastPulseRev.value
          : this.lastPulseRev,
      lastSyncedAt: data.lastSyncedAt.present
          ? data.lastSyncedAt.value
          : this.lastSyncedAt,
      lastGroupsPulledAt: data.lastGroupsPulledAt.present
          ? data.lastGroupsPulledAt.value
          : this.lastGroupsPulledAt,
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
          ..write('lastPulseRev: $lastPulseRev, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('lastGroupsPulledAt: $lastGroupsPulledAt, ')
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
    lastPulseRev,
    lastSyncedAt,
    lastGroupsPulledAt,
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
          other.lastPulseRev == this.lastPulseRev &&
          other.lastSyncedAt == this.lastSyncedAt &&
          other.lastGroupsPulledAt == this.lastGroupsPulledAt &&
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
  final Value<int> lastPulseRev;
  final Value<String?> lastSyncedAt;
  final Value<String?> lastGroupsPulledAt;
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
    this.lastPulseRev = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.lastGroupsPulledAt = const Value.absent(),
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
    this.lastPulseRev = const Value.absent(),
    this.lastSyncedAt = const Value.absent(),
    this.lastGroupsPulledAt = const Value.absent(),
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
    Expression<int>? lastPulseRev,
    Expression<String>? lastSyncedAt,
    Expression<String>? lastGroupsPulledAt,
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
      if (lastPulseRev != null) 'last_pulse_rev': lastPulseRev,
      if (lastSyncedAt != null) 'last_synced_at': lastSyncedAt,
      if (lastGroupsPulledAt != null)
        'last_groups_pulled_at': lastGroupsPulledAt,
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
    Value<int>? lastPulseRev,
    Value<String?>? lastSyncedAt,
    Value<String?>? lastGroupsPulledAt,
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
      lastPulseRev: lastPulseRev ?? this.lastPulseRev,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastGroupsPulledAt: lastGroupsPulledAt ?? this.lastGroupsPulledAt,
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
    if (lastPulseRev.present) {
      map['last_pulse_rev'] = Variable<int>(lastPulseRev.value);
    }
    if (lastSyncedAt.present) {
      map['last_synced_at'] = Variable<String>(lastSyncedAt.value);
    }
    if (lastGroupsPulledAt.present) {
      map['last_groups_pulled_at'] = Variable<String>(lastGroupsPulledAt.value);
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
          ..write('lastPulseRev: $lastPulseRev, ')
          ..write('lastSyncedAt: $lastSyncedAt, ')
          ..write('lastGroupsPulledAt: $lastGroupsPulledAt, ')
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
  static const VerificationMeta _habitKindMeta = const VerificationMeta(
    'habitKind',
  );
  @override
  late final GeneratedColumn<String> habitKind = GeneratedColumn<String>(
    'habit_kind',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('standard'),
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
    habitKind,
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
    if (data.containsKey('habit_kind')) {
      context.handle(
        _habitKindMeta,
        habitKind.isAcceptableOrUnknown(data['habit_kind']!, _habitKindMeta),
      );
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
      habitKind: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_kind'],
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

  /// Semantic kind (`standard` or `reflection`), fixed at creation; existing
  /// rows default to `standard` (v7).
  final String habitKind;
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
    required this.habitKind,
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
    map['habit_kind'] = Variable<String>(habitKind);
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
      habitKind: Value(habitKind),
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
      habitKind: serializer.fromJson<String>(json['habitKind']),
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
      'habitKind': serializer.toJson<String>(habitKind),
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
    String? habitKind,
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
    habitKind: habitKind ?? this.habitKind,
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
      habitKind: data.habitKind.present ? data.habitKind.value : this.habitKind,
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
          ..write('habitKind: $habitKind, ')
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
    habitKind,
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
          other.habitKind == this.habitKind &&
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
  final Value<String> habitKind;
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
    this.habitKind = const Value.absent(),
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
    this.habitKind = const Value.absent(),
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
    Expression<String>? habitKind,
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
      if (habitKind != null) 'habit_kind': habitKind,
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
    Value<String>? habitKind,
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
      habitKind: habitKind ?? this.habitKind,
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
    if (habitKind.present) {
      map['habit_kind'] = Variable<String>(habitKind.value);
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
          ..write('habitKind: $habitKind, ')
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
  /// `shield_usage`, `badge_unlock`, or `profile` for Slice 2 `sync_push`;
  /// `pulse_writing_upsert` and `pulse_writing_delete` are reserved for the
  /// dedicated `pulse_push` RPC pipeline (ADR 013) and skipped by Slice 2
  /// `OutboxStore`. Intentionally text so future entity contracts do not
  /// require a SQL enum.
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

class $PulseQuestionsTable extends PulseQuestions
    with TableInfo<$PulseQuestionsTable, PulseQuestionRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PulseQuestionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _promptMeta = const VerificationMeta('prompt');
  @override
  late final GeneratedColumn<String> prompt = GeneratedColumn<String>(
    'prompt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _familyMeta = const VerificationMeta('family');
  @override
  late final GeneratedColumn<String> family = GeneratedColumn<String>(
    'family',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _defaultTopicIdMeta = const VerificationMeta(
    'defaultTopicId',
  );
  @override
  late final GeneratedColumn<String> defaultTopicId = GeneratedColumn<String>(
    'default_topic_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _localeMeta = const VerificationMeta('locale');
  @override
  late final GeneratedColumn<String> locale = GeneratedColumn<String>(
    'locale',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('en'),
  );
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<int> active = GeneratedColumn<int>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sortOrderMeta = const VerificationMeta(
    'sortOrder',
  );
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
    'sort_order',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    prompt,
    family,
    defaultTopicId,
    locale,
    active,
    sortOrder,
    version,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pulse_questions';
  @override
  VerificationContext validateIntegrity(
    Insertable<PulseQuestionRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('prompt')) {
      context.handle(
        _promptMeta,
        prompt.isAcceptableOrUnknown(data['prompt']!, _promptMeta),
      );
    } else if (isInserting) {
      context.missing(_promptMeta);
    }
    if (data.containsKey('family')) {
      context.handle(
        _familyMeta,
        family.isAcceptableOrUnknown(data['family']!, _familyMeta),
      );
    } else if (isInserting) {
      context.missing(_familyMeta);
    }
    if (data.containsKey('default_topic_id')) {
      context.handle(
        _defaultTopicIdMeta,
        defaultTopicId.isAcceptableOrUnknown(
          data['default_topic_id']!,
          _defaultTopicIdMeta,
        ),
      );
    }
    if (data.containsKey('locale')) {
      context.handle(
        _localeMeta,
        locale.isAcceptableOrUnknown(data['locale']!, _localeMeta),
      );
    }
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    } else if (isInserting) {
      context.missing(_activeMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(
        _sortOrderMeta,
        sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta),
      );
    } else if (isInserting) {
      context.missing(_sortOrderMeta);
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_syncedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PulseQuestionRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PulseQuestionRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      prompt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}prompt'],
      )!,
      family: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}family'],
      )!,
      defaultTopicId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}default_topic_id'],
      ),
      locale: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}locale'],
      )!,
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}active'],
      )!,
      sortOrder: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sort_order'],
      )!,
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      )!,
    );
  }

  @override
  $PulseQuestionsTable createAlias(String alias) {
    return $PulseQuestionsTable(attachedDatabase, alias);
  }
}

class PulseQuestionRow extends DataClass
    implements Insertable<PulseQuestionRow> {
  final String id;
  final String prompt;
  final String family;
  final String? defaultTopicId;
  final String locale;

  /// Stored as SQLite INTEGER (0/1) matching the Drift v6 contract.
  final int active;
  final int sortOrder;
  final int version;
  final String syncedAt;
  const PulseQuestionRow({
    required this.id,
    required this.prompt,
    required this.family,
    this.defaultTopicId,
    required this.locale,
    required this.active,
    required this.sortOrder,
    required this.version,
    required this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['prompt'] = Variable<String>(prompt);
    map['family'] = Variable<String>(family);
    if (!nullToAbsent || defaultTopicId != null) {
      map['default_topic_id'] = Variable<String>(defaultTopicId);
    }
    map['locale'] = Variable<String>(locale);
    map['active'] = Variable<int>(active);
    map['sort_order'] = Variable<int>(sortOrder);
    map['version'] = Variable<int>(version);
    map['synced_at'] = Variable<String>(syncedAt);
    return map;
  }

  PulseQuestionsCompanion toCompanion(bool nullToAbsent) {
    return PulseQuestionsCompanion(
      id: Value(id),
      prompt: Value(prompt),
      family: Value(family),
      defaultTopicId: defaultTopicId == null && nullToAbsent
          ? const Value.absent()
          : Value(defaultTopicId),
      locale: Value(locale),
      active: Value(active),
      sortOrder: Value(sortOrder),
      version: Value(version),
      syncedAt: Value(syncedAt),
    );
  }

  factory PulseQuestionRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PulseQuestionRow(
      id: serializer.fromJson<String>(json['id']),
      prompt: serializer.fromJson<String>(json['prompt']),
      family: serializer.fromJson<String>(json['family']),
      defaultTopicId: serializer.fromJson<String?>(json['defaultTopicId']),
      locale: serializer.fromJson<String>(json['locale']),
      active: serializer.fromJson<int>(json['active']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      version: serializer.fromJson<int>(json['version']),
      syncedAt: serializer.fromJson<String>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'prompt': serializer.toJson<String>(prompt),
      'family': serializer.toJson<String>(family),
      'defaultTopicId': serializer.toJson<String?>(defaultTopicId),
      'locale': serializer.toJson<String>(locale),
      'active': serializer.toJson<int>(active),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'version': serializer.toJson<int>(version),
      'syncedAt': serializer.toJson<String>(syncedAt),
    };
  }

  PulseQuestionRow copyWith({
    String? id,
    String? prompt,
    String? family,
    Value<String?> defaultTopicId = const Value.absent(),
    String? locale,
    int? active,
    int? sortOrder,
    int? version,
    String? syncedAt,
  }) => PulseQuestionRow(
    id: id ?? this.id,
    prompt: prompt ?? this.prompt,
    family: family ?? this.family,
    defaultTopicId: defaultTopicId.present
        ? defaultTopicId.value
        : this.defaultTopicId,
    locale: locale ?? this.locale,
    active: active ?? this.active,
    sortOrder: sortOrder ?? this.sortOrder,
    version: version ?? this.version,
    syncedAt: syncedAt ?? this.syncedAt,
  );
  PulseQuestionRow copyWithCompanion(PulseQuestionsCompanion data) {
    return PulseQuestionRow(
      id: data.id.present ? data.id.value : this.id,
      prompt: data.prompt.present ? data.prompt.value : this.prompt,
      family: data.family.present ? data.family.value : this.family,
      defaultTopicId: data.defaultTopicId.present
          ? data.defaultTopicId.value
          : this.defaultTopicId,
      locale: data.locale.present ? data.locale.value : this.locale,
      active: data.active.present ? data.active.value : this.active,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      version: data.version.present ? data.version.value : this.version,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PulseQuestionRow(')
          ..write('id: $id, ')
          ..write('prompt: $prompt, ')
          ..write('family: $family, ')
          ..write('defaultTopicId: $defaultTopicId, ')
          ..write('locale: $locale, ')
          ..write('active: $active, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('version: $version, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    prompt,
    family,
    defaultTopicId,
    locale,
    active,
    sortOrder,
    version,
    syncedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseQuestionRow &&
          other.id == this.id &&
          other.prompt == this.prompt &&
          other.family == this.family &&
          other.defaultTopicId == this.defaultTopicId &&
          other.locale == this.locale &&
          other.active == this.active &&
          other.sortOrder == this.sortOrder &&
          other.version == this.version &&
          other.syncedAt == this.syncedAt);
}

class PulseQuestionsCompanion extends UpdateCompanion<PulseQuestionRow> {
  final Value<String> id;
  final Value<String> prompt;
  final Value<String> family;
  final Value<String?> defaultTopicId;
  final Value<String> locale;
  final Value<int> active;
  final Value<int> sortOrder;
  final Value<int> version;
  final Value<String> syncedAt;
  final Value<int> rowid;
  const PulseQuestionsCompanion({
    this.id = const Value.absent(),
    this.prompt = const Value.absent(),
    this.family = const Value.absent(),
    this.defaultTopicId = const Value.absent(),
    this.locale = const Value.absent(),
    this.active = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.version = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PulseQuestionsCompanion.insert({
    required String id,
    required String prompt,
    required String family,
    this.defaultTopicId = const Value.absent(),
    this.locale = const Value.absent(),
    required int active,
    required int sortOrder,
    required int version,
    required String syncedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       prompt = Value(prompt),
       family = Value(family),
       active = Value(active),
       sortOrder = Value(sortOrder),
       version = Value(version),
       syncedAt = Value(syncedAt);
  static Insertable<PulseQuestionRow> custom({
    Expression<String>? id,
    Expression<String>? prompt,
    Expression<String>? family,
    Expression<String>? defaultTopicId,
    Expression<String>? locale,
    Expression<int>? active,
    Expression<int>? sortOrder,
    Expression<int>? version,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (prompt != null) 'prompt': prompt,
      if (family != null) 'family': family,
      if (defaultTopicId != null) 'default_topic_id': defaultTopicId,
      if (locale != null) 'locale': locale,
      if (active != null) 'active': active,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (version != null) 'version': version,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PulseQuestionsCompanion copyWith({
    Value<String>? id,
    Value<String>? prompt,
    Value<String>? family,
    Value<String?>? defaultTopicId,
    Value<String>? locale,
    Value<int>? active,
    Value<int>? sortOrder,
    Value<int>? version,
    Value<String>? syncedAt,
    Value<int>? rowid,
  }) {
    return PulseQuestionsCompanion(
      id: id ?? this.id,
      prompt: prompt ?? this.prompt,
      family: family ?? this.family,
      defaultTopicId: defaultTopicId ?? this.defaultTopicId,
      locale: locale ?? this.locale,
      active: active ?? this.active,
      sortOrder: sortOrder ?? this.sortOrder,
      version: version ?? this.version,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (prompt.present) {
      map['prompt'] = Variable<String>(prompt.value);
    }
    if (family.present) {
      map['family'] = Variable<String>(family.value);
    }
    if (defaultTopicId.present) {
      map['default_topic_id'] = Variable<String>(defaultTopicId.value);
    }
    if (locale.present) {
      map['locale'] = Variable<String>(locale.value);
    }
    if (active.present) {
      map['active'] = Variable<int>(active.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PulseQuestionsCompanion(')
          ..write('id: $id, ')
          ..write('prompt: $prompt, ')
          ..write('family: $family, ')
          ..write('defaultTopicId: $defaultTopicId, ')
          ..write('locale: $locale, ')
          ..write('active: $active, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('version: $version, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PulseTopicsTable extends PulseTopics
    with TableInfo<$PulseTopicsTable, PulseTopicRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PulseTopicsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _labelMeta = const VerificationMeta('label');
  @override
  late final GeneratedColumn<String> label = GeneratedColumn<String>(
    'label',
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
  static const VerificationMeta _activeMeta = const VerificationMeta('active');
  @override
  late final GeneratedColumn<int> active = GeneratedColumn<int>(
    'active',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _aliasOfMeta = const VerificationMeta(
    'aliasOf',
  );
  @override
  late final GeneratedColumn<String> aliasOf = GeneratedColumn<String>(
    'alias_of',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _versionMeta = const VerificationMeta(
    'version',
  );
  @override
  late final GeneratedColumn<int> version = GeneratedColumn<int>(
    'version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    label,
    description,
    active,
    aliasOf,
    version,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pulse_topics';
  @override
  VerificationContext validateIntegrity(
    Insertable<PulseTopicRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('label')) {
      context.handle(
        _labelMeta,
        label.isAcceptableOrUnknown(data['label']!, _labelMeta),
      );
    } else if (isInserting) {
      context.missing(_labelMeta);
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
    if (data.containsKey('active')) {
      context.handle(
        _activeMeta,
        active.isAcceptableOrUnknown(data['active']!, _activeMeta),
      );
    } else if (isInserting) {
      context.missing(_activeMeta);
    }
    if (data.containsKey('alias_of')) {
      context.handle(
        _aliasOfMeta,
        aliasOf.isAcceptableOrUnknown(data['alias_of']!, _aliasOfMeta),
      );
    }
    if (data.containsKey('version')) {
      context.handle(
        _versionMeta,
        version.isAcceptableOrUnknown(data['version']!, _versionMeta),
      );
    } else if (isInserting) {
      context.missing(_versionMeta);
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_syncedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PulseTopicRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PulseTopicRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      label: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}label'],
      )!,
      description: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}description'],
      ),
      active: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}active'],
      )!,
      aliasOf: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}alias_of'],
      ),
      version: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}version'],
      )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      )!,
    );
  }

  @override
  $PulseTopicsTable createAlias(String alias) {
    return $PulseTopicsTable(attachedDatabase, alias);
  }
}

class PulseTopicRow extends DataClass implements Insertable<PulseTopicRow> {
  final String id;
  final String label;
  final String? description;

  /// Stored as SQLite INTEGER (0/1) matching the Drift v6 contract.
  final int active;

  /// Retired topics point to their canonical replacement topic ID.
  final String? aliasOf;
  final int version;
  final String syncedAt;
  const PulseTopicRow({
    required this.id,
    required this.label,
    this.description,
    required this.active,
    this.aliasOf,
    required this.version,
    required this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['label'] = Variable<String>(label);
    if (!nullToAbsent || description != null) {
      map['description'] = Variable<String>(description);
    }
    map['active'] = Variable<int>(active);
    if (!nullToAbsent || aliasOf != null) {
      map['alias_of'] = Variable<String>(aliasOf);
    }
    map['version'] = Variable<int>(version);
    map['synced_at'] = Variable<String>(syncedAt);
    return map;
  }

  PulseTopicsCompanion toCompanion(bool nullToAbsent) {
    return PulseTopicsCompanion(
      id: Value(id),
      label: Value(label),
      description: description == null && nullToAbsent
          ? const Value.absent()
          : Value(description),
      active: Value(active),
      aliasOf: aliasOf == null && nullToAbsent
          ? const Value.absent()
          : Value(aliasOf),
      version: Value(version),
      syncedAt: Value(syncedAt),
    );
  }

  factory PulseTopicRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PulseTopicRow(
      id: serializer.fromJson<String>(json['id']),
      label: serializer.fromJson<String>(json['label']),
      description: serializer.fromJson<String?>(json['description']),
      active: serializer.fromJson<int>(json['active']),
      aliasOf: serializer.fromJson<String?>(json['aliasOf']),
      version: serializer.fromJson<int>(json['version']),
      syncedAt: serializer.fromJson<String>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'label': serializer.toJson<String>(label),
      'description': serializer.toJson<String?>(description),
      'active': serializer.toJson<int>(active),
      'aliasOf': serializer.toJson<String?>(aliasOf),
      'version': serializer.toJson<int>(version),
      'syncedAt': serializer.toJson<String>(syncedAt),
    };
  }

  PulseTopicRow copyWith({
    String? id,
    String? label,
    Value<String?> description = const Value.absent(),
    int? active,
    Value<String?> aliasOf = const Value.absent(),
    int? version,
    String? syncedAt,
  }) => PulseTopicRow(
    id: id ?? this.id,
    label: label ?? this.label,
    description: description.present ? description.value : this.description,
    active: active ?? this.active,
    aliasOf: aliasOf.present ? aliasOf.value : this.aliasOf,
    version: version ?? this.version,
    syncedAt: syncedAt ?? this.syncedAt,
  );
  PulseTopicRow copyWithCompanion(PulseTopicsCompanion data) {
    return PulseTopicRow(
      id: data.id.present ? data.id.value : this.id,
      label: data.label.present ? data.label.value : this.label,
      description: data.description.present
          ? data.description.value
          : this.description,
      active: data.active.present ? data.active.value : this.active,
      aliasOf: data.aliasOf.present ? data.aliasOf.value : this.aliasOf,
      version: data.version.present ? data.version.value : this.version,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PulseTopicRow(')
          ..write('id: $id, ')
          ..write('label: $label, ')
          ..write('description: $description, ')
          ..write('active: $active, ')
          ..write('aliasOf: $aliasOf, ')
          ..write('version: $version, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, label, description, active, aliasOf, version, syncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseTopicRow &&
          other.id == this.id &&
          other.label == this.label &&
          other.description == this.description &&
          other.active == this.active &&
          other.aliasOf == this.aliasOf &&
          other.version == this.version &&
          other.syncedAt == this.syncedAt);
}

class PulseTopicsCompanion extends UpdateCompanion<PulseTopicRow> {
  final Value<String> id;
  final Value<String> label;
  final Value<String?> description;
  final Value<int> active;
  final Value<String?> aliasOf;
  final Value<int> version;
  final Value<String> syncedAt;
  final Value<int> rowid;
  const PulseTopicsCompanion({
    this.id = const Value.absent(),
    this.label = const Value.absent(),
    this.description = const Value.absent(),
    this.active = const Value.absent(),
    this.aliasOf = const Value.absent(),
    this.version = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PulseTopicsCompanion.insert({
    required String id,
    required String label,
    this.description = const Value.absent(),
    required int active,
    this.aliasOf = const Value.absent(),
    required int version,
    required String syncedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       label = Value(label),
       active = Value(active),
       version = Value(version),
       syncedAt = Value(syncedAt);
  static Insertable<PulseTopicRow> custom({
    Expression<String>? id,
    Expression<String>? label,
    Expression<String>? description,
    Expression<int>? active,
    Expression<String>? aliasOf,
    Expression<int>? version,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (label != null) 'label': label,
      if (description != null) 'description': description,
      if (active != null) 'active': active,
      if (aliasOf != null) 'alias_of': aliasOf,
      if (version != null) 'version': version,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PulseTopicsCompanion copyWith({
    Value<String>? id,
    Value<String>? label,
    Value<String?>? description,
    Value<int>? active,
    Value<String?>? aliasOf,
    Value<int>? version,
    Value<String>? syncedAt,
    Value<int>? rowid,
  }) {
    return PulseTopicsCompanion(
      id: id ?? this.id,
      label: label ?? this.label,
      description: description ?? this.description,
      active: active ?? this.active,
      aliasOf: aliasOf ?? this.aliasOf,
      version: version ?? this.version,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (label.present) {
      map['label'] = Variable<String>(label.value);
    }
    if (description.present) {
      map['description'] = Variable<String>(description.value);
    }
    if (active.present) {
      map['active'] = Variable<int>(active.value);
    }
    if (aliasOf.present) {
      map['alias_of'] = Variable<String>(aliasOf.value);
    }
    if (version.present) {
      map['version'] = Variable<int>(version.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PulseTopicsCompanion(')
          ..write('id: $id, ')
          ..write('label: $label, ')
          ..write('description: $description, ')
          ..write('active: $active, ')
          ..write('aliasOf: $aliasOf, ')
          ..write('version: $version, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PulseWritingsTable extends PulseWritings
    with TableInfo<$PulseWritingsTable, PulseWritingRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PulseWritingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authorIdMeta = const VerificationMeta(
    'authorId',
  );
  @override
  late final GeneratedColumn<String> authorId = GeneratedColumn<String>(
    'author_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionIdMeta = const VerificationMeta(
    'questionId',
  );
  @override
  late final GeneratedColumn<String> questionId = GeneratedColumn<String>(
    'question_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _bodyCiphertextMeta = const VerificationMeta(
    'bodyCiphertext',
  );
  @override
  late final GeneratedColumn<String> bodyCiphertext = GeneratedColumn<String>(
    'body_ciphertext',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyNonceMeta = const VerificationMeta(
    'bodyNonce',
  );
  @override
  late final GeneratedColumn<String> bodyNonce = GeneratedColumn<String>(
    'body_nonce',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cipherVersionMeta = const VerificationMeta(
    'cipherVersion',
  );
  @override
  late final GeneratedColumn<int> cipherVersion = GeneratedColumn<int>(
    'cipher_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _topicIdsJsonMeta = const VerificationMeta(
    'topicIdsJson',
  );
  @override
  late final GeneratedColumn<String> topicIdsJson = GeneratedColumn<String>(
    'topic_ids_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _weekKeyMeta = const VerificationMeta(
    'weekKey',
  );
  @override
  late final GeneratedColumn<String> weekKey = GeneratedColumn<String>(
    'week_key',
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
  static const VerificationMeta _syncStateMeta = const VerificationMeta(
    'syncState',
  );
  @override
  late final GeneratedColumn<String> syncState = GeneratedColumn<String>(
    'sync_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _classifiedRevisionMeta =
      const VerificationMeta('classifiedRevision');
  @override
  late final GeneratedColumn<int> classifiedRevision = GeneratedColumn<int>(
    'classified_revision',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    authorId,
    questionId,
    bodyCiphertext,
    bodyNonce,
    cipherVersion,
    topicIdsJson,
    weekKey,
    createdAt,
    updatedAt,
    deletedAt,
    syncState,
    revision,
    classifiedRevision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pulse_writings';
  @override
  VerificationContext validateIntegrity(
    Insertable<PulseWritingRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('author_id')) {
      context.handle(
        _authorIdMeta,
        authorId.isAcceptableOrUnknown(data['author_id']!, _authorIdMeta),
      );
    } else if (isInserting) {
      context.missing(_authorIdMeta);
    }
    if (data.containsKey('question_id')) {
      context.handle(
        _questionIdMeta,
        questionId.isAcceptableOrUnknown(data['question_id']!, _questionIdMeta),
      );
    }
    if (data.containsKey('body_ciphertext')) {
      context.handle(
        _bodyCiphertextMeta,
        bodyCiphertext.isAcceptableOrUnknown(
          data['body_ciphertext']!,
          _bodyCiphertextMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_bodyCiphertextMeta);
    }
    if (data.containsKey('body_nonce')) {
      context.handle(
        _bodyNonceMeta,
        bodyNonce.isAcceptableOrUnknown(data['body_nonce']!, _bodyNonceMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyNonceMeta);
    }
    if (data.containsKey('cipher_version')) {
      context.handle(
        _cipherVersionMeta,
        cipherVersion.isAcceptableOrUnknown(
          data['cipher_version']!,
          _cipherVersionMeta,
        ),
      );
    }
    if (data.containsKey('topic_ids_json')) {
      context.handle(
        _topicIdsJsonMeta,
        topicIdsJson.isAcceptableOrUnknown(
          data['topic_ids_json']!,
          _topicIdsJsonMeta,
        ),
      );
    }
    if (data.containsKey('week_key')) {
      context.handle(
        _weekKeyMeta,
        weekKey.isAcceptableOrUnknown(data['week_key']!, _weekKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_weekKeyMeta);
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
    if (data.containsKey('sync_state')) {
      context.handle(
        _syncStateMeta,
        syncState.isAcceptableOrUnknown(data['sync_state']!, _syncStateMeta),
      );
    } else if (isInserting) {
      context.missing(_syncStateMeta);
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    if (data.containsKey('classified_revision')) {
      context.handle(
        _classifiedRevisionMeta,
        classifiedRevision.isAcceptableOrUnknown(
          data['classified_revision']!,
          _classifiedRevisionMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PulseWritingRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PulseWritingRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      authorId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author_id'],
      )!,
      questionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}question_id'],
      ),
      bodyCiphertext: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_ciphertext'],
      )!,
      bodyNonce: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_nonce'],
      )!,
      cipherVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cipher_version'],
      )!,
      topicIdsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}topic_ids_json'],
      ),
      weekKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}week_key'],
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
      syncState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sync_state'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
      classifiedRevision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}classified_revision'],
      ),
    );
  }

  @override
  $PulseWritingsTable createAlias(String alias) {
    return $PulseWritingsTable(attachedDatabase, alias);
  }
}

class PulseWritingRow extends DataClass implements Insertable<PulseWritingRow> {
  final String id;
  final String authorId;
  final String? questionId;
  final String bodyCiphertext;
  final String bodyNonce;
  final int cipherVersion;
  final String? topicIdsJson;

  /// Immutable local calendar Monday `YYYY-MM-DD` computed once at creation.
  final String weekKey;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  final String syncState;

  /// Server-assigned revision from `pulse_push` (`0` = never pushed).
  final int revision;

  /// Last revision with a terminal classification outcome.
  final int? classifiedRevision;
  const PulseWritingRow({
    required this.id,
    required this.authorId,
    this.questionId,
    required this.bodyCiphertext,
    required this.bodyNonce,
    required this.cipherVersion,
    this.topicIdsJson,
    required this.weekKey,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.syncState,
    required this.revision,
    this.classifiedRevision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['author_id'] = Variable<String>(authorId);
    if (!nullToAbsent || questionId != null) {
      map['question_id'] = Variable<String>(questionId);
    }
    map['body_ciphertext'] = Variable<String>(bodyCiphertext);
    map['body_nonce'] = Variable<String>(bodyNonce);
    map['cipher_version'] = Variable<int>(cipherVersion);
    if (!nullToAbsent || topicIdsJson != null) {
      map['topic_ids_json'] = Variable<String>(topicIdsJson);
    }
    map['week_key'] = Variable<String>(weekKey);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    map['sync_state'] = Variable<String>(syncState);
    map['revision'] = Variable<int>(revision);
    if (!nullToAbsent || classifiedRevision != null) {
      map['classified_revision'] = Variable<int>(classifiedRevision);
    }
    return map;
  }

  PulseWritingsCompanion toCompanion(bool nullToAbsent) {
    return PulseWritingsCompanion(
      id: Value(id),
      authorId: Value(authorId),
      questionId: questionId == null && nullToAbsent
          ? const Value.absent()
          : Value(questionId),
      bodyCiphertext: Value(bodyCiphertext),
      bodyNonce: Value(bodyNonce),
      cipherVersion: Value(cipherVersion),
      topicIdsJson: topicIdsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(topicIdsJson),
      weekKey: Value(weekKey),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      syncState: Value(syncState),
      revision: Value(revision),
      classifiedRevision: classifiedRevision == null && nullToAbsent
          ? const Value.absent()
          : Value(classifiedRevision),
    );
  }

  factory PulseWritingRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PulseWritingRow(
      id: serializer.fromJson<String>(json['id']),
      authorId: serializer.fromJson<String>(json['authorId']),
      questionId: serializer.fromJson<String?>(json['questionId']),
      bodyCiphertext: serializer.fromJson<String>(json['bodyCiphertext']),
      bodyNonce: serializer.fromJson<String>(json['bodyNonce']),
      cipherVersion: serializer.fromJson<int>(json['cipherVersion']),
      topicIdsJson: serializer.fromJson<String?>(json['topicIdsJson']),
      weekKey: serializer.fromJson<String>(json['weekKey']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
      syncState: serializer.fromJson<String>(json['syncState']),
      revision: serializer.fromJson<int>(json['revision']),
      classifiedRevision: serializer.fromJson<int?>(json['classifiedRevision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'authorId': serializer.toJson<String>(authorId),
      'questionId': serializer.toJson<String?>(questionId),
      'bodyCiphertext': serializer.toJson<String>(bodyCiphertext),
      'bodyNonce': serializer.toJson<String>(bodyNonce),
      'cipherVersion': serializer.toJson<int>(cipherVersion),
      'topicIdsJson': serializer.toJson<String?>(topicIdsJson),
      'weekKey': serializer.toJson<String>(weekKey),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
      'syncState': serializer.toJson<String>(syncState),
      'revision': serializer.toJson<int>(revision),
      'classifiedRevision': serializer.toJson<int?>(classifiedRevision),
    };
  }

  PulseWritingRow copyWith({
    String? id,
    String? authorId,
    Value<String?> questionId = const Value.absent(),
    String? bodyCiphertext,
    String? bodyNonce,
    int? cipherVersion,
    Value<String?> topicIdsJson = const Value.absent(),
    String? weekKey,
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
    String? syncState,
    int? revision,
    Value<int?> classifiedRevision = const Value.absent(),
  }) => PulseWritingRow(
    id: id ?? this.id,
    authorId: authorId ?? this.authorId,
    questionId: questionId.present ? questionId.value : this.questionId,
    bodyCiphertext: bodyCiphertext ?? this.bodyCiphertext,
    bodyNonce: bodyNonce ?? this.bodyNonce,
    cipherVersion: cipherVersion ?? this.cipherVersion,
    topicIdsJson: topicIdsJson.present ? topicIdsJson.value : this.topicIdsJson,
    weekKey: weekKey ?? this.weekKey,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    syncState: syncState ?? this.syncState,
    revision: revision ?? this.revision,
    classifiedRevision: classifiedRevision.present
        ? classifiedRevision.value
        : this.classifiedRevision,
  );
  PulseWritingRow copyWithCompanion(PulseWritingsCompanion data) {
    return PulseWritingRow(
      id: data.id.present ? data.id.value : this.id,
      authorId: data.authorId.present ? data.authorId.value : this.authorId,
      questionId: data.questionId.present
          ? data.questionId.value
          : this.questionId,
      bodyCiphertext: data.bodyCiphertext.present
          ? data.bodyCiphertext.value
          : this.bodyCiphertext,
      bodyNonce: data.bodyNonce.present ? data.bodyNonce.value : this.bodyNonce,
      cipherVersion: data.cipherVersion.present
          ? data.cipherVersion.value
          : this.cipherVersion,
      topicIdsJson: data.topicIdsJson.present
          ? data.topicIdsJson.value
          : this.topicIdsJson,
      weekKey: data.weekKey.present ? data.weekKey.value : this.weekKey,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      syncState: data.syncState.present ? data.syncState.value : this.syncState,
      revision: data.revision.present ? data.revision.value : this.revision,
      classifiedRevision: data.classifiedRevision.present
          ? data.classifiedRevision.value
          : this.classifiedRevision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PulseWritingRow(')
          ..write('id: $id, ')
          ..write('authorId: $authorId, ')
          ..write('questionId: $questionId, ')
          ..write('bodyCiphertext: $bodyCiphertext, ')
          ..write('bodyNonce: $bodyNonce, ')
          ..write('cipherVersion: $cipherVersion, ')
          ..write('topicIdsJson: $topicIdsJson, ')
          ..write('weekKey: $weekKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncState: $syncState, ')
          ..write('revision: $revision, ')
          ..write('classifiedRevision: $classifiedRevision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    authorId,
    questionId,
    bodyCiphertext,
    bodyNonce,
    cipherVersion,
    topicIdsJson,
    weekKey,
    createdAt,
    updatedAt,
    deletedAt,
    syncState,
    revision,
    classifiedRevision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseWritingRow &&
          other.id == this.id &&
          other.authorId == this.authorId &&
          other.questionId == this.questionId &&
          other.bodyCiphertext == this.bodyCiphertext &&
          other.bodyNonce == this.bodyNonce &&
          other.cipherVersion == this.cipherVersion &&
          other.topicIdsJson == this.topicIdsJson &&
          other.weekKey == this.weekKey &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.syncState == this.syncState &&
          other.revision == this.revision &&
          other.classifiedRevision == this.classifiedRevision);
}

class PulseWritingsCompanion extends UpdateCompanion<PulseWritingRow> {
  final Value<String> id;
  final Value<String> authorId;
  final Value<String?> questionId;
  final Value<String> bodyCiphertext;
  final Value<String> bodyNonce;
  final Value<int> cipherVersion;
  final Value<String?> topicIdsJson;
  final Value<String> weekKey;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<String> syncState;
  final Value<int> revision;
  final Value<int?> classifiedRevision;
  final Value<int> rowid;
  const PulseWritingsCompanion({
    this.id = const Value.absent(),
    this.authorId = const Value.absent(),
    this.questionId = const Value.absent(),
    this.bodyCiphertext = const Value.absent(),
    this.bodyNonce = const Value.absent(),
    this.cipherVersion = const Value.absent(),
    this.topicIdsJson = const Value.absent(),
    this.weekKey = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.syncState = const Value.absent(),
    this.revision = const Value.absent(),
    this.classifiedRevision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PulseWritingsCompanion.insert({
    required String id,
    required String authorId,
    this.questionId = const Value.absent(),
    required String bodyCiphertext,
    required String bodyNonce,
    this.cipherVersion = const Value.absent(),
    this.topicIdsJson = const Value.absent(),
    required String weekKey,
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    required String syncState,
    this.revision = const Value.absent(),
    this.classifiedRevision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       authorId = Value(authorId),
       bodyCiphertext = Value(bodyCiphertext),
       bodyNonce = Value(bodyNonce),
       weekKey = Value(weekKey),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       syncState = Value(syncState);
  static Insertable<PulseWritingRow> custom({
    Expression<String>? id,
    Expression<String>? authorId,
    Expression<String>? questionId,
    Expression<String>? bodyCiphertext,
    Expression<String>? bodyNonce,
    Expression<int>? cipherVersion,
    Expression<String>? topicIdsJson,
    Expression<String>? weekKey,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<String>? syncState,
    Expression<int>? revision,
    Expression<int>? classifiedRevision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (authorId != null) 'author_id': authorId,
      if (questionId != null) 'question_id': questionId,
      if (bodyCiphertext != null) 'body_ciphertext': bodyCiphertext,
      if (bodyNonce != null) 'body_nonce': bodyNonce,
      if (cipherVersion != null) 'cipher_version': cipherVersion,
      if (topicIdsJson != null) 'topic_ids_json': topicIdsJson,
      if (weekKey != null) 'week_key': weekKey,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (syncState != null) 'sync_state': syncState,
      if (revision != null) 'revision': revision,
      if (classifiedRevision != null) 'classified_revision': classifiedRevision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PulseWritingsCompanion copyWith({
    Value<String>? id,
    Value<String>? authorId,
    Value<String?>? questionId,
    Value<String>? bodyCiphertext,
    Value<String>? bodyNonce,
    Value<int>? cipherVersion,
    Value<String?>? topicIdsJson,
    Value<String>? weekKey,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<String>? syncState,
    Value<int>? revision,
    Value<int?>? classifiedRevision,
    Value<int>? rowid,
  }) {
    return PulseWritingsCompanion(
      id: id ?? this.id,
      authorId: authorId ?? this.authorId,
      questionId: questionId ?? this.questionId,
      bodyCiphertext: bodyCiphertext ?? this.bodyCiphertext,
      bodyNonce: bodyNonce ?? this.bodyNonce,
      cipherVersion: cipherVersion ?? this.cipherVersion,
      topicIdsJson: topicIdsJson ?? this.topicIdsJson,
      weekKey: weekKey ?? this.weekKey,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      syncState: syncState ?? this.syncState,
      revision: revision ?? this.revision,
      classifiedRevision: classifiedRevision ?? this.classifiedRevision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (authorId.present) {
      map['author_id'] = Variable<String>(authorId.value);
    }
    if (questionId.present) {
      map['question_id'] = Variable<String>(questionId.value);
    }
    if (bodyCiphertext.present) {
      map['body_ciphertext'] = Variable<String>(bodyCiphertext.value);
    }
    if (bodyNonce.present) {
      map['body_nonce'] = Variable<String>(bodyNonce.value);
    }
    if (cipherVersion.present) {
      map['cipher_version'] = Variable<int>(cipherVersion.value);
    }
    if (topicIdsJson.present) {
      map['topic_ids_json'] = Variable<String>(topicIdsJson.value);
    }
    if (weekKey.present) {
      map['week_key'] = Variable<String>(weekKey.value);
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
    if (syncState.present) {
      map['sync_state'] = Variable<String>(syncState.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (classifiedRevision.present) {
      map['classified_revision'] = Variable<int>(classifiedRevision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PulseWritingsCompanion(')
          ..write('id: $id, ')
          ..write('authorId: $authorId, ')
          ..write('questionId: $questionId, ')
          ..write('bodyCiphertext: $bodyCiphertext, ')
          ..write('bodyNonce: $bodyNonce, ')
          ..write('cipherVersion: $cipherVersion, ')
          ..write('topicIdsJson: $topicIdsJson, ')
          ..write('weekKey: $weekKey, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('syncState: $syncState, ')
          ..write('revision: $revision, ')
          ..write('classifiedRevision: $classifiedRevision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PulseDraftsTable extends PulseDrafts
    with TableInfo<$PulseDraftsTable, PulseDraftRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PulseDraftsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyCiphertextMeta = const VerificationMeta(
    'bodyCiphertext',
  );
  @override
  late final GeneratedColumn<String> bodyCiphertext = GeneratedColumn<String>(
    'body_ciphertext',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bodyNonceMeta = const VerificationMeta(
    'bodyNonce',
  );
  @override
  late final GeneratedColumn<String> bodyNonce = GeneratedColumn<String>(
    'body_nonce',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cipherVersionMeta = const VerificationMeta(
    'cipherVersion',
  );
  @override
  late final GeneratedColumn<int> cipherVersion = GeneratedColumn<int>(
    'cipher_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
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
    bodyCiphertext,
    bodyNonce,
    cipherVersion,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pulse_drafts';
  @override
  VerificationContext validateIntegrity(
    Insertable<PulseDraftRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('body_ciphertext')) {
      context.handle(
        _bodyCiphertextMeta,
        bodyCiphertext.isAcceptableOrUnknown(
          data['body_ciphertext']!,
          _bodyCiphertextMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_bodyCiphertextMeta);
    }
    if (data.containsKey('body_nonce')) {
      context.handle(
        _bodyNonceMeta,
        bodyNonce.isAcceptableOrUnknown(data['body_nonce']!, _bodyNonceMeta),
      );
    } else if (isInserting) {
      context.missing(_bodyNonceMeta);
    }
    if (data.containsKey('cipher_version')) {
      context.handle(
        _cipherVersionMeta,
        cipherVersion.isAcceptableOrUnknown(
          data['cipher_version']!,
          _cipherVersionMeta,
        ),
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
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PulseDraftRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PulseDraftRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      bodyCiphertext: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_ciphertext'],
      )!,
      bodyNonce: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}body_nonce'],
      )!,
      cipherVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cipher_version'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $PulseDraftsTable createAlias(String alias) {
    return $PulseDraftsTable(attachedDatabase, alias);
  }
}

class PulseDraftRow extends DataClass implements Insertable<PulseDraftRow> {
  final String id;
  final String bodyCiphertext;
  final String bodyNonce;
  final int cipherVersion;
  final String updatedAt;
  const PulseDraftRow({
    required this.id,
    required this.bodyCiphertext,
    required this.bodyNonce,
    required this.cipherVersion,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['body_ciphertext'] = Variable<String>(bodyCiphertext);
    map['body_nonce'] = Variable<String>(bodyNonce);
    map['cipher_version'] = Variable<int>(cipherVersion);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  PulseDraftsCompanion toCompanion(bool nullToAbsent) {
    return PulseDraftsCompanion(
      id: Value(id),
      bodyCiphertext: Value(bodyCiphertext),
      bodyNonce: Value(bodyNonce),
      cipherVersion: Value(cipherVersion),
      updatedAt: Value(updatedAt),
    );
  }

  factory PulseDraftRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PulseDraftRow(
      id: serializer.fromJson<String>(json['id']),
      bodyCiphertext: serializer.fromJson<String>(json['bodyCiphertext']),
      bodyNonce: serializer.fromJson<String>(json['bodyNonce']),
      cipherVersion: serializer.fromJson<int>(json['cipherVersion']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'bodyCiphertext': serializer.toJson<String>(bodyCiphertext),
      'bodyNonce': serializer.toJson<String>(bodyNonce),
      'cipherVersion': serializer.toJson<int>(cipherVersion),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  PulseDraftRow copyWith({
    String? id,
    String? bodyCiphertext,
    String? bodyNonce,
    int? cipherVersion,
    String? updatedAt,
  }) => PulseDraftRow(
    id: id ?? this.id,
    bodyCiphertext: bodyCiphertext ?? this.bodyCiphertext,
    bodyNonce: bodyNonce ?? this.bodyNonce,
    cipherVersion: cipherVersion ?? this.cipherVersion,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  PulseDraftRow copyWithCompanion(PulseDraftsCompanion data) {
    return PulseDraftRow(
      id: data.id.present ? data.id.value : this.id,
      bodyCiphertext: data.bodyCiphertext.present
          ? data.bodyCiphertext.value
          : this.bodyCiphertext,
      bodyNonce: data.bodyNonce.present ? data.bodyNonce.value : this.bodyNonce,
      cipherVersion: data.cipherVersion.present
          ? data.cipherVersion.value
          : this.cipherVersion,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PulseDraftRow(')
          ..write('id: $id, ')
          ..write('bodyCiphertext: $bodyCiphertext, ')
          ..write('bodyNonce: $bodyNonce, ')
          ..write('cipherVersion: $cipherVersion, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, bodyCiphertext, bodyNonce, cipherVersion, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseDraftRow &&
          other.id == this.id &&
          other.bodyCiphertext == this.bodyCiphertext &&
          other.bodyNonce == this.bodyNonce &&
          other.cipherVersion == this.cipherVersion &&
          other.updatedAt == this.updatedAt);
}

class PulseDraftsCompanion extends UpdateCompanion<PulseDraftRow> {
  final Value<String> id;
  final Value<String> bodyCiphertext;
  final Value<String> bodyNonce;
  final Value<int> cipherVersion;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const PulseDraftsCompanion({
    this.id = const Value.absent(),
    this.bodyCiphertext = const Value.absent(),
    this.bodyNonce = const Value.absent(),
    this.cipherVersion = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PulseDraftsCompanion.insert({
    required String id,
    required String bodyCiphertext,
    required String bodyNonce,
    this.cipherVersion = const Value.absent(),
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       bodyCiphertext = Value(bodyCiphertext),
       bodyNonce = Value(bodyNonce),
       updatedAt = Value(updatedAt);
  static Insertable<PulseDraftRow> custom({
    Expression<String>? id,
    Expression<String>? bodyCiphertext,
    Expression<String>? bodyNonce,
    Expression<int>? cipherVersion,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bodyCiphertext != null) 'body_ciphertext': bodyCiphertext,
      if (bodyNonce != null) 'body_nonce': bodyNonce,
      if (cipherVersion != null) 'cipher_version': cipherVersion,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PulseDraftsCompanion copyWith({
    Value<String>? id,
    Value<String>? bodyCiphertext,
    Value<String>? bodyNonce,
    Value<int>? cipherVersion,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return PulseDraftsCompanion(
      id: id ?? this.id,
      bodyCiphertext: bodyCiphertext ?? this.bodyCiphertext,
      bodyNonce: bodyNonce ?? this.bodyNonce,
      cipherVersion: cipherVersion ?? this.cipherVersion,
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
    if (bodyCiphertext.present) {
      map['body_ciphertext'] = Variable<String>(bodyCiphertext.value);
    }
    if (bodyNonce.present) {
      map['body_nonce'] = Variable<String>(bodyNonce.value);
    }
    if (cipherVersion.present) {
      map['cipher_version'] = Variable<int>(cipherVersion.value);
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
    return (StringBuffer('PulseDraftsCompanion(')
          ..write('id: $id, ')
          ..write('bodyCiphertext: $bodyCiphertext, ')
          ..write('bodyNonce: $bodyNonce, ')
          ..write('cipherVersion: $cipherVersion, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PulseKeyEnvelopeMetaTable extends PulseKeyEnvelopeMeta
    with TableInfo<$PulseKeyEnvelopeMetaTable, PulseKeyEnvelopeMetaRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PulseKeyEnvelopeMetaTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _envelopeVersionMeta = const VerificationMeta(
    'envelopeVersion',
  );
  @override
  late final GeneratedColumn<int> envelopeVersion = GeneratedColumn<int>(
    'envelope_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _hasRecoveryEnvelopeMeta =
      const VerificationMeta('hasRecoveryEnvelope');
  @override
  late final GeneratedColumn<int> hasRecoveryEnvelope = GeneratedColumn<int>(
    'has_recovery_envelope',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    envelopeVersion,
    hasRecoveryEnvelope,
    syncedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pulse_key_envelope_meta';
  @override
  VerificationContext validateIntegrity(
    Insertable<PulseKeyEnvelopeMetaRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('envelope_version')) {
      context.handle(
        _envelopeVersionMeta,
        envelopeVersion.isAcceptableOrUnknown(
          data['envelope_version']!,
          _envelopeVersionMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_envelopeVersionMeta);
    }
    if (data.containsKey('has_recovery_envelope')) {
      context.handle(
        _hasRecoveryEnvelopeMeta,
        hasRecoveryEnvelope.isAcceptableOrUnknown(
          data['has_recovery_envelope']!,
          _hasRecoveryEnvelopeMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_hasRecoveryEnvelopeMeta);
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  PulseKeyEnvelopeMetaRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PulseKeyEnvelopeMetaRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      envelopeVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}envelope_version'],
      )!,
      hasRecoveryEnvelope: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}has_recovery_envelope'],
      )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $PulseKeyEnvelopeMetaTable createAlias(String alias) {
    return $PulseKeyEnvelopeMetaTable(attachedDatabase, alias);
  }
}

class PulseKeyEnvelopeMetaRow extends DataClass
    implements Insertable<PulseKeyEnvelopeMetaRow> {
  final String id;
  final int envelopeVersion;

  /// Stored as SQLite INTEGER (0/1) matching the Drift v6 contract.
  final int hasRecoveryEnvelope;
  final String? syncedAt;
  const PulseKeyEnvelopeMetaRow({
    required this.id,
    required this.envelopeVersion,
    required this.hasRecoveryEnvelope,
    this.syncedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['envelope_version'] = Variable<int>(envelopeVersion);
    map['has_recovery_envelope'] = Variable<int>(hasRecoveryEnvelope);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    return map;
  }

  PulseKeyEnvelopeMetaCompanion toCompanion(bool nullToAbsent) {
    return PulseKeyEnvelopeMetaCompanion(
      id: Value(id),
      envelopeVersion: Value(envelopeVersion),
      hasRecoveryEnvelope: Value(hasRecoveryEnvelope),
      syncedAt: syncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(syncedAt),
    );
  }

  factory PulseKeyEnvelopeMetaRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PulseKeyEnvelopeMetaRow(
      id: serializer.fromJson<String>(json['id']),
      envelopeVersion: serializer.fromJson<int>(json['envelopeVersion']),
      hasRecoveryEnvelope: serializer.fromJson<int>(
        json['hasRecoveryEnvelope'],
      ),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'envelopeVersion': serializer.toJson<int>(envelopeVersion),
      'hasRecoveryEnvelope': serializer.toJson<int>(hasRecoveryEnvelope),
      'syncedAt': serializer.toJson<String?>(syncedAt),
    };
  }

  PulseKeyEnvelopeMetaRow copyWith({
    String? id,
    int? envelopeVersion,
    int? hasRecoveryEnvelope,
    Value<String?> syncedAt = const Value.absent(),
  }) => PulseKeyEnvelopeMetaRow(
    id: id ?? this.id,
    envelopeVersion: envelopeVersion ?? this.envelopeVersion,
    hasRecoveryEnvelope: hasRecoveryEnvelope ?? this.hasRecoveryEnvelope,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  PulseKeyEnvelopeMetaRow copyWithCompanion(
    PulseKeyEnvelopeMetaCompanion data,
  ) {
    return PulseKeyEnvelopeMetaRow(
      id: data.id.present ? data.id.value : this.id,
      envelopeVersion: data.envelopeVersion.present
          ? data.envelopeVersion.value
          : this.envelopeVersion,
      hasRecoveryEnvelope: data.hasRecoveryEnvelope.present
          ? data.hasRecoveryEnvelope.value
          : this.hasRecoveryEnvelope,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PulseKeyEnvelopeMetaRow(')
          ..write('id: $id, ')
          ..write('envelopeVersion: $envelopeVersion, ')
          ..write('hasRecoveryEnvelope: $hasRecoveryEnvelope, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, envelopeVersion, hasRecoveryEnvelope, syncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseKeyEnvelopeMetaRow &&
          other.id == this.id &&
          other.envelopeVersion == this.envelopeVersion &&
          other.hasRecoveryEnvelope == this.hasRecoveryEnvelope &&
          other.syncedAt == this.syncedAt);
}

class PulseKeyEnvelopeMetaCompanion
    extends UpdateCompanion<PulseKeyEnvelopeMetaRow> {
  final Value<String> id;
  final Value<int> envelopeVersion;
  final Value<int> hasRecoveryEnvelope;
  final Value<String?> syncedAt;
  final Value<int> rowid;
  const PulseKeyEnvelopeMetaCompanion({
    this.id = const Value.absent(),
    this.envelopeVersion = const Value.absent(),
    this.hasRecoveryEnvelope = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PulseKeyEnvelopeMetaCompanion.insert({
    this.id = const Value.absent(),
    required int envelopeVersion,
    required int hasRecoveryEnvelope,
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : envelopeVersion = Value(envelopeVersion),
       hasRecoveryEnvelope = Value(hasRecoveryEnvelope);
  static Insertable<PulseKeyEnvelopeMetaRow> custom({
    Expression<String>? id,
    Expression<int>? envelopeVersion,
    Expression<int>? hasRecoveryEnvelope,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (envelopeVersion != null) 'envelope_version': envelopeVersion,
      if (hasRecoveryEnvelope != null)
        'has_recovery_envelope': hasRecoveryEnvelope,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PulseKeyEnvelopeMetaCompanion copyWith({
    Value<String>? id,
    Value<int>? envelopeVersion,
    Value<int>? hasRecoveryEnvelope,
    Value<String?>? syncedAt,
    Value<int>? rowid,
  }) {
    return PulseKeyEnvelopeMetaCompanion(
      id: id ?? this.id,
      envelopeVersion: envelopeVersion ?? this.envelopeVersion,
      hasRecoveryEnvelope: hasRecoveryEnvelope ?? this.hasRecoveryEnvelope,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (envelopeVersion.present) {
      map['envelope_version'] = Variable<int>(envelopeVersion.value);
    }
    if (hasRecoveryEnvelope.present) {
      map['has_recovery_envelope'] = Variable<int>(hasRecoveryEnvelope.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PulseKeyEnvelopeMetaCompanion(')
          ..write('id: $id, ')
          ..write('envelopeVersion: $envelopeVersion, ')
          ..write('hasRecoveryEnvelope: $hasRecoveryEnvelope, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReflectionActivityDaysTable extends ReflectionActivityDays
    with TableInfo<$ReflectionActivityDaysTable, ReflectionActivityDayRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReflectionActivityDaysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _activityDateMeta = const VerificationMeta(
    'activityDate',
  );
  @override
  late final GeneratedColumn<String> activityDate = GeneratedColumn<String>(
    'activity_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _syncedAtMeta = const VerificationMeta(
    'syncedAt',
  );
  @override
  late final GeneratedColumn<String> syncedAt = GeneratedColumn<String>(
    'synced_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [activityDate, syncedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reflection_activity_days';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReflectionActivityDayRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('activity_date')) {
      context.handle(
        _activityDateMeta,
        activityDate.isAcceptableOrUnknown(
          data['activity_date']!,
          _activityDateMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_activityDateMeta);
    }
    if (data.containsKey('synced_at')) {
      context.handle(
        _syncedAtMeta,
        syncedAt.isAcceptableOrUnknown(data['synced_at']!, _syncedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {activityDate};
  @override
  ReflectionActivityDayRow map(
    Map<String, dynamic> data, {
    String? tablePrefix,
  }) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReflectionActivityDayRow(
      activityDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}activity_date'],
      )!,
      syncedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}synced_at'],
      ),
    );
  }

  @override
  $ReflectionActivityDaysTable createAlias(String alias) {
    return $ReflectionActivityDaysTable(attachedDatabase, alias);
  }
}

class ReflectionActivityDayRow extends DataClass
    implements Insertable<ReflectionActivityDayRow> {
  /// Local calendar date `YYYY-MM-DD` with at least one create/extend.
  final String activityDate;

  /// UTC ISO-8601 timestamp when this date was last synced, or `null`.
  final String? syncedAt;
  const ReflectionActivityDayRow({required this.activityDate, this.syncedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['activity_date'] = Variable<String>(activityDate);
    if (!nullToAbsent || syncedAt != null) {
      map['synced_at'] = Variable<String>(syncedAt);
    }
    return map;
  }

  ReflectionActivityDaysCompanion toCompanion(bool nullToAbsent) {
    return ReflectionActivityDaysCompanion(
      activityDate: Value(activityDate),
      syncedAt: syncedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(syncedAt),
    );
  }

  factory ReflectionActivityDayRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReflectionActivityDayRow(
      activityDate: serializer.fromJson<String>(json['activityDate']),
      syncedAt: serializer.fromJson<String?>(json['syncedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'activityDate': serializer.toJson<String>(activityDate),
      'syncedAt': serializer.toJson<String?>(syncedAt),
    };
  }

  ReflectionActivityDayRow copyWith({
    String? activityDate,
    Value<String?> syncedAt = const Value.absent(),
  }) => ReflectionActivityDayRow(
    activityDate: activityDate ?? this.activityDate,
    syncedAt: syncedAt.present ? syncedAt.value : this.syncedAt,
  );
  ReflectionActivityDayRow copyWithCompanion(
    ReflectionActivityDaysCompanion data,
  ) {
    return ReflectionActivityDayRow(
      activityDate: data.activityDate.present
          ? data.activityDate.value
          : this.activityDate,
      syncedAt: data.syncedAt.present ? data.syncedAt.value : this.syncedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReflectionActivityDayRow(')
          ..write('activityDate: $activityDate, ')
          ..write('syncedAt: $syncedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(activityDate, syncedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReflectionActivityDayRow &&
          other.activityDate == this.activityDate &&
          other.syncedAt == this.syncedAt);
}

class ReflectionActivityDaysCompanion
    extends UpdateCompanion<ReflectionActivityDayRow> {
  final Value<String> activityDate;
  final Value<String?> syncedAt;
  final Value<int> rowid;
  const ReflectionActivityDaysCompanion({
    this.activityDate = const Value.absent(),
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReflectionActivityDaysCompanion.insert({
    required String activityDate,
    this.syncedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : activityDate = Value(activityDate);
  static Insertable<ReflectionActivityDayRow> custom({
    Expression<String>? activityDate,
    Expression<String>? syncedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (activityDate != null) 'activity_date': activityDate,
      if (syncedAt != null) 'synced_at': syncedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReflectionActivityDaysCompanion copyWith({
    Value<String>? activityDate,
    Value<String?>? syncedAt,
    Value<int>? rowid,
  }) {
    return ReflectionActivityDaysCompanion(
      activityDate: activityDate ?? this.activityDate,
      syncedAt: syncedAt ?? this.syncedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (activityDate.present) {
      map['activity_date'] = Variable<String>(activityDate.value);
    }
    if (syncedAt.present) {
      map['synced_at'] = Variable<String>(syncedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReflectionActivityDaysCompanion(')
          ..write('activityDate: $activityDate, ')
          ..write('syncedAt: $syncedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitGroupsTable extends HabitGroups
    with TableInfo<$HabitGroupsTable, HabitGroupRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitGroupsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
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
  static const VerificationMeta _sharedHabitTitleMeta = const VerificationMeta(
    'sharedHabitTitle',
  );
  @override
  late final GeneratedColumn<String> sharedHabitTitle = GeneratedColumn<String>(
    'shared_habit_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _frequencyMeta = const VerificationMeta(
    'frequency',
  );
  @override
  late final GeneratedColumn<String> frequency = GeneratedColumn<String>(
    'frequency',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _weeklyTargetMeta = const VerificationMeta(
    'weeklyTarget',
  );
  @override
  late final GeneratedColumn<int> weeklyTarget = GeneratedColumn<int>(
    'weekly_target',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _maxMembersMeta = const VerificationMeta(
    'maxMembers',
  );
  @override
  late final GeneratedColumn<int> maxMembers = GeneratedColumn<int>(
    'max_members',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(8),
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
    name,
    sharedHabitTitle,
    frequency,
    weeklyTarget,
    maxMembers,
    createdAt,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_groups';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitGroupRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('shared_habit_title')) {
      context.handle(
        _sharedHabitTitleMeta,
        sharedHabitTitle.isAcceptableOrUnknown(
          data['shared_habit_title']!,
          _sharedHabitTitleMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_sharedHabitTitleMeta);
    }
    if (data.containsKey('frequency')) {
      context.handle(
        _frequencyMeta,
        frequency.isAcceptableOrUnknown(data['frequency']!, _frequencyMeta),
      );
    } else if (isInserting) {
      context.missing(_frequencyMeta);
    }
    if (data.containsKey('weekly_target')) {
      context.handle(
        _weeklyTargetMeta,
        weeklyTarget.isAcceptableOrUnknown(
          data['weekly_target']!,
          _weeklyTargetMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_weeklyTargetMeta);
    }
    if (data.containsKey('max_members')) {
      context.handle(
        _maxMembersMeta,
        maxMembers.isAcceptableOrUnknown(data['max_members']!, _maxMembersMeta),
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
  HabitGroupRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitGroupRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      sharedHabitTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}shared_habit_title'],
      )!,
      frequency: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}frequency'],
      )!,
      weeklyTarget: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}weekly_target'],
      )!,
      maxMembers: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_members'],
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
  $HabitGroupsTable createAlias(String alias) {
    return $HabitGroupsTable(attachedDatabase, alias);
  }
}

class HabitGroupRow extends DataClass implements Insertable<HabitGroupRow> {
  final String id;
  final String name;
  final String sharedHabitTitle;
  final String frequency;
  final int weeklyTarget;
  final int maxMembers;
  final String createdAt;
  final String updatedAt;
  final String? deletedAt;
  const HabitGroupRow({
    required this.id,
    required this.name,
    required this.sharedHabitTitle,
    required this.frequency,
    required this.weeklyTarget,
    required this.maxMembers,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['name'] = Variable<String>(name);
    map['shared_habit_title'] = Variable<String>(sharedHabitTitle);
    map['frequency'] = Variable<String>(frequency);
    map['weekly_target'] = Variable<int>(weeklyTarget);
    map['max_members'] = Variable<int>(maxMembers);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    return map;
  }

  HabitGroupsCompanion toCompanion(bool nullToAbsent) {
    return HabitGroupsCompanion(
      id: Value(id),
      name: Value(name),
      sharedHabitTitle: Value(sharedHabitTitle),
      frequency: Value(frequency),
      weeklyTarget: Value(weeklyTarget),
      maxMembers: Value(maxMembers),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory HabitGroupRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitGroupRow(
      id: serializer.fromJson<String>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sharedHabitTitle: serializer.fromJson<String>(json['sharedHabitTitle']),
      frequency: serializer.fromJson<String>(json['frequency']),
      weeklyTarget: serializer.fromJson<int>(json['weeklyTarget']),
      maxMembers: serializer.fromJson<int>(json['maxMembers']),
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
      'name': serializer.toJson<String>(name),
      'sharedHabitTitle': serializer.toJson<String>(sharedHabitTitle),
      'frequency': serializer.toJson<String>(frequency),
      'weeklyTarget': serializer.toJson<int>(weeklyTarget),
      'maxMembers': serializer.toJson<int>(maxMembers),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
    };
  }

  HabitGroupRow copyWith({
    String? id,
    String? name,
    String? sharedHabitTitle,
    String? frequency,
    int? weeklyTarget,
    int? maxMembers,
    String? createdAt,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
  }) => HabitGroupRow(
    id: id ?? this.id,
    name: name ?? this.name,
    sharedHabitTitle: sharedHabitTitle ?? this.sharedHabitTitle,
    frequency: frequency ?? this.frequency,
    weeklyTarget: weeklyTarget ?? this.weeklyTarget,
    maxMembers: maxMembers ?? this.maxMembers,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  HabitGroupRow copyWithCompanion(HabitGroupsCompanion data) {
    return HabitGroupRow(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sharedHabitTitle: data.sharedHabitTitle.present
          ? data.sharedHabitTitle.value
          : this.sharedHabitTitle,
      frequency: data.frequency.present ? data.frequency.value : this.frequency,
      weeklyTarget: data.weeklyTarget.present
          ? data.weeklyTarget.value
          : this.weeklyTarget,
      maxMembers: data.maxMembers.present
          ? data.maxMembers.value
          : this.maxMembers,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitGroupRow(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sharedHabitTitle: $sharedHabitTitle, ')
          ..write('frequency: $frequency, ')
          ..write('weeklyTarget: $weeklyTarget, ')
          ..write('maxMembers: $maxMembers, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    sharedHabitTitle,
    frequency,
    weeklyTarget,
    maxMembers,
    createdAt,
    updatedAt,
    deletedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitGroupRow &&
          other.id == this.id &&
          other.name == this.name &&
          other.sharedHabitTitle == this.sharedHabitTitle &&
          other.frequency == this.frequency &&
          other.weeklyTarget == this.weeklyTarget &&
          other.maxMembers == this.maxMembers &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class HabitGroupsCompanion extends UpdateCompanion<HabitGroupRow> {
  final Value<String> id;
  final Value<String> name;
  final Value<String> sharedHabitTitle;
  final Value<String> frequency;
  final Value<int> weeklyTarget;
  final Value<int> maxMembers;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<int> rowid;
  const HabitGroupsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sharedHabitTitle = const Value.absent(),
    this.frequency = const Value.absent(),
    this.weeklyTarget = const Value.absent(),
    this.maxMembers = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitGroupsCompanion.insert({
    required String id,
    required String name,
    required String sharedHabitTitle,
    required String frequency,
    required int weeklyTarget,
    this.maxMembers = const Value.absent(),
    required String createdAt,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       name = Value(name),
       sharedHabitTitle = Value(sharedHabitTitle),
       frequency = Value(frequency),
       weeklyTarget = Value(weeklyTarget),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<HabitGroupRow> custom({
    Expression<String>? id,
    Expression<String>? name,
    Expression<String>? sharedHabitTitle,
    Expression<String>? frequency,
    Expression<int>? weeklyTarget,
    Expression<int>? maxMembers,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sharedHabitTitle != null) 'shared_habit_title': sharedHabitTitle,
      if (frequency != null) 'frequency': frequency,
      if (weeklyTarget != null) 'weekly_target': weeklyTarget,
      if (maxMembers != null) 'max_members': maxMembers,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitGroupsCompanion copyWith({
    Value<String>? id,
    Value<String>? name,
    Value<String>? sharedHabitTitle,
    Value<String>? frequency,
    Value<int>? weeklyTarget,
    Value<int>? maxMembers,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<int>? rowid,
  }) {
    return HabitGroupsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sharedHabitTitle: sharedHabitTitle ?? this.sharedHabitTitle,
      frequency: frequency ?? this.frequency,
      weeklyTarget: weeklyTarget ?? this.weeklyTarget,
      maxMembers: maxMembers ?? this.maxMembers,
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
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sharedHabitTitle.present) {
      map['shared_habit_title'] = Variable<String>(sharedHabitTitle.value);
    }
    if (frequency.present) {
      map['frequency'] = Variable<String>(frequency.value);
    }
    if (weeklyTarget.present) {
      map['weekly_target'] = Variable<int>(weeklyTarget.value);
    }
    if (maxMembers.present) {
      map['max_members'] = Variable<int>(maxMembers.value);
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
    return (StringBuffer('HabitGroupsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sharedHabitTitle: $sharedHabitTitle, ')
          ..write('frequency: $frequency, ')
          ..write('weeklyTarget: $weeklyTarget, ')
          ..write('maxMembers: $maxMembers, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitGroupMembersTable extends HabitGroupMembers
    with TableInfo<$HabitGroupMembersTable, HabitGroupMemberRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitGroupMembersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habit_groups (id) ON DELETE CASCADE',
    ),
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
  static const VerificationMeta _roleMeta = const VerificationMeta('role');
  @override
  late final GeneratedColumn<String> role = GeneratedColumn<String>(
    'role',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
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
  static const VerificationMeta _joinedDateMeta = const VerificationMeta(
    'joinedDate',
  );
  @override
  late final GeneratedColumn<String> joinedDate = GeneratedColumn<String>(
    'joined_date',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _leftAtMeta = const VerificationMeta('leftAt');
  @override
  late final GeneratedColumn<String> leftAt = GeneratedColumn<String>(
    'left_at',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _leftDateMeta = const VerificationMeta(
    'leftDate',
  );
  @override
  late final GeneratedColumn<String> leftDate = GeneratedColumn<String>(
    'left_date',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    groupId,
    userId,
    displayHandle,
    role,
    joinedAt,
    joinedDate,
    leftAt,
    leftDate,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_group_members';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitGroupMemberRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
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
    if (data.containsKey('role')) {
      context.handle(
        _roleMeta,
        role.isAcceptableOrUnknown(data['role']!, _roleMeta),
      );
    } else if (isInserting) {
      context.missing(_roleMeta);
    }
    if (data.containsKey('joined_at')) {
      context.handle(
        _joinedAtMeta,
        joinedAt.isAcceptableOrUnknown(data['joined_at']!, _joinedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_joinedAtMeta);
    }
    if (data.containsKey('joined_date')) {
      context.handle(
        _joinedDateMeta,
        joinedDate.isAcceptableOrUnknown(data['joined_date']!, _joinedDateMeta),
      );
    } else if (isInserting) {
      context.missing(_joinedDateMeta);
    }
    if (data.containsKey('left_at')) {
      context.handle(
        _leftAtMeta,
        leftAt.isAcceptableOrUnknown(data['left_at']!, _leftAtMeta),
      );
    }
    if (data.containsKey('left_date')) {
      context.handle(
        _leftDateMeta,
        leftDate.isAcceptableOrUnknown(data['left_date']!, _leftDateMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  HabitGroupMemberRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitGroupMemberRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      displayHandle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}display_handle'],
      )!,
      role: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}role'],
      )!,
      joinedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}joined_at'],
      )!,
      joinedDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}joined_date'],
      )!,
      leftAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}left_at'],
      ),
      leftDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}left_date'],
      ),
    );
  }

  @override
  $HabitGroupMembersTable createAlias(String alias) {
    return $HabitGroupMembersTable(attachedDatabase, alias);
  }
}

class HabitGroupMemberRow extends DataClass
    implements Insertable<HabitGroupMemberRow> {
  final String id;
  final String groupId;
  final String userId;
  final String displayHandle;
  final String role;
  final String joinedAt;
  final String joinedDate;
  final String? leftAt;
  final String? leftDate;
  const HabitGroupMemberRow({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.displayHandle,
    required this.role,
    required this.joinedAt,
    required this.joinedDate,
    this.leftAt,
    this.leftDate,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['group_id'] = Variable<String>(groupId);
    map['user_id'] = Variable<String>(userId);
    map['display_handle'] = Variable<String>(displayHandle);
    map['role'] = Variable<String>(role);
    map['joined_at'] = Variable<String>(joinedAt);
    map['joined_date'] = Variable<String>(joinedDate);
    if (!nullToAbsent || leftAt != null) {
      map['left_at'] = Variable<String>(leftAt);
    }
    if (!nullToAbsent || leftDate != null) {
      map['left_date'] = Variable<String>(leftDate);
    }
    return map;
  }

  HabitGroupMembersCompanion toCompanion(bool nullToAbsent) {
    return HabitGroupMembersCompanion(
      id: Value(id),
      groupId: Value(groupId),
      userId: Value(userId),
      displayHandle: Value(displayHandle),
      role: Value(role),
      joinedAt: Value(joinedAt),
      joinedDate: Value(joinedDate),
      leftAt: leftAt == null && nullToAbsent
          ? const Value.absent()
          : Value(leftAt),
      leftDate: leftDate == null && nullToAbsent
          ? const Value.absent()
          : Value(leftDate),
    );
  }

  factory HabitGroupMemberRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitGroupMemberRow(
      id: serializer.fromJson<String>(json['id']),
      groupId: serializer.fromJson<String>(json['groupId']),
      userId: serializer.fromJson<String>(json['userId']),
      displayHandle: serializer.fromJson<String>(json['displayHandle']),
      role: serializer.fromJson<String>(json['role']),
      joinedAt: serializer.fromJson<String>(json['joinedAt']),
      joinedDate: serializer.fromJson<String>(json['joinedDate']),
      leftAt: serializer.fromJson<String?>(json['leftAt']),
      leftDate: serializer.fromJson<String?>(json['leftDate']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'groupId': serializer.toJson<String>(groupId),
      'userId': serializer.toJson<String>(userId),
      'displayHandle': serializer.toJson<String>(displayHandle),
      'role': serializer.toJson<String>(role),
      'joinedAt': serializer.toJson<String>(joinedAt),
      'joinedDate': serializer.toJson<String>(joinedDate),
      'leftAt': serializer.toJson<String?>(leftAt),
      'leftDate': serializer.toJson<String?>(leftDate),
    };
  }

  HabitGroupMemberRow copyWith({
    String? id,
    String? groupId,
    String? userId,
    String? displayHandle,
    String? role,
    String? joinedAt,
    String? joinedDate,
    Value<String?> leftAt = const Value.absent(),
    Value<String?> leftDate = const Value.absent(),
  }) => HabitGroupMemberRow(
    id: id ?? this.id,
    groupId: groupId ?? this.groupId,
    userId: userId ?? this.userId,
    displayHandle: displayHandle ?? this.displayHandle,
    role: role ?? this.role,
    joinedAt: joinedAt ?? this.joinedAt,
    joinedDate: joinedDate ?? this.joinedDate,
    leftAt: leftAt.present ? leftAt.value : this.leftAt,
    leftDate: leftDate.present ? leftDate.value : this.leftDate,
  );
  HabitGroupMemberRow copyWithCompanion(HabitGroupMembersCompanion data) {
    return HabitGroupMemberRow(
      id: data.id.present ? data.id.value : this.id,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      userId: data.userId.present ? data.userId.value : this.userId,
      displayHandle: data.displayHandle.present
          ? data.displayHandle.value
          : this.displayHandle,
      role: data.role.present ? data.role.value : this.role,
      joinedAt: data.joinedAt.present ? data.joinedAt.value : this.joinedAt,
      joinedDate: data.joinedDate.present
          ? data.joinedDate.value
          : this.joinedDate,
      leftAt: data.leftAt.present ? data.leftAt.value : this.leftAt,
      leftDate: data.leftDate.present ? data.leftDate.value : this.leftDate,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitGroupMemberRow(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('displayHandle: $displayHandle, ')
          ..write('role: $role, ')
          ..write('joinedAt: $joinedAt, ')
          ..write('joinedDate: $joinedDate, ')
          ..write('leftAt: $leftAt, ')
          ..write('leftDate: $leftDate')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    userId,
    displayHandle,
    role,
    joinedAt,
    joinedDate,
    leftAt,
    leftDate,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitGroupMemberRow &&
          other.id == this.id &&
          other.groupId == this.groupId &&
          other.userId == this.userId &&
          other.displayHandle == this.displayHandle &&
          other.role == this.role &&
          other.joinedAt == this.joinedAt &&
          other.joinedDate == this.joinedDate &&
          other.leftAt == this.leftAt &&
          other.leftDate == this.leftDate);
}

class HabitGroupMembersCompanion extends UpdateCompanion<HabitGroupMemberRow> {
  final Value<String> id;
  final Value<String> groupId;
  final Value<String> userId;
  final Value<String> displayHandle;
  final Value<String> role;
  final Value<String> joinedAt;
  final Value<String> joinedDate;
  final Value<String?> leftAt;
  final Value<String?> leftDate;
  final Value<int> rowid;
  const HabitGroupMembersCompanion({
    this.id = const Value.absent(),
    this.groupId = const Value.absent(),
    this.userId = const Value.absent(),
    this.displayHandle = const Value.absent(),
    this.role = const Value.absent(),
    this.joinedAt = const Value.absent(),
    this.joinedDate = const Value.absent(),
    this.leftAt = const Value.absent(),
    this.leftDate = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitGroupMembersCompanion.insert({
    required String id,
    required String groupId,
    required String userId,
    required String displayHandle,
    required String role,
    required String joinedAt,
    required String joinedDate,
    this.leftAt = const Value.absent(),
    this.leftDate = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       groupId = Value(groupId),
       userId = Value(userId),
       displayHandle = Value(displayHandle),
       role = Value(role),
       joinedAt = Value(joinedAt),
       joinedDate = Value(joinedDate);
  static Insertable<HabitGroupMemberRow> custom({
    Expression<String>? id,
    Expression<String>? groupId,
    Expression<String>? userId,
    Expression<String>? displayHandle,
    Expression<String>? role,
    Expression<String>? joinedAt,
    Expression<String>? joinedDate,
    Expression<String>? leftAt,
    Expression<String>? leftDate,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (groupId != null) 'group_id': groupId,
      if (userId != null) 'user_id': userId,
      if (displayHandle != null) 'display_handle': displayHandle,
      if (role != null) 'role': role,
      if (joinedAt != null) 'joined_at': joinedAt,
      if (joinedDate != null) 'joined_date': joinedDate,
      if (leftAt != null) 'left_at': leftAt,
      if (leftDate != null) 'left_date': leftDate,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitGroupMembersCompanion copyWith({
    Value<String>? id,
    Value<String>? groupId,
    Value<String>? userId,
    Value<String>? displayHandle,
    Value<String>? role,
    Value<String>? joinedAt,
    Value<String>? joinedDate,
    Value<String?>? leftAt,
    Value<String?>? leftDate,
    Value<int>? rowid,
  }) {
    return HabitGroupMembersCompanion(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      userId: userId ?? this.userId,
      displayHandle: displayHandle ?? this.displayHandle,
      role: role ?? this.role,
      joinedAt: joinedAt ?? this.joinedAt,
      joinedDate: joinedDate ?? this.joinedDate,
      leftAt: leftAt ?? this.leftAt,
      leftDate: leftDate ?? this.leftDate,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (displayHandle.present) {
      map['display_handle'] = Variable<String>(displayHandle.value);
    }
    if (role.present) {
      map['role'] = Variable<String>(role.value);
    }
    if (joinedAt.present) {
      map['joined_at'] = Variable<String>(joinedAt.value);
    }
    if (joinedDate.present) {
      map['joined_date'] = Variable<String>(joinedDate.value);
    }
    if (leftAt.present) {
      map['left_at'] = Variable<String>(leftAt.value);
    }
    if (leftDate.present) {
      map['left_date'] = Variable<String>(leftDate.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HabitGroupMembersCompanion(')
          ..write('id: $id, ')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('displayHandle: $displayHandle, ')
          ..write('role: $role, ')
          ..write('joinedAt: $joinedAt, ')
          ..write('joinedDate: $joinedDate, ')
          ..write('leftAt: $leftAt, ')
          ..write('leftDate: $leftDate, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitGroupLinksTable extends HabitGroupLinks
    with TableInfo<$HabitGroupLinksTable, HabitGroupLinkRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitGroupLinksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habit_groups (id) ON DELETE CASCADE',
    ),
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
    groupId,
    userId,
    habitId,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_group_links';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitGroupLinkRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('habit_id')) {
      context.handle(
        _habitIdMeta,
        habitId.isAcceptableOrUnknown(data['habit_id']!, _habitIdMeta),
      );
    } else if (isInserting) {
      context.missing(_habitIdMeta);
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
  Set<GeneratedColumn> get $primaryKey => {groupId, userId};
  @override
  HabitGroupLinkRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitGroupLinkRow(
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      habitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}habit_id'],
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
  $HabitGroupLinksTable createAlias(String alias) {
    return $HabitGroupLinksTable(attachedDatabase, alias);
  }
}

class HabitGroupLinkRow extends DataClass
    implements Insertable<HabitGroupLinkRow> {
  final String groupId;
  final String userId;
  final String habitId;
  final String createdAt;
  final String updatedAt;
  const HabitGroupLinkRow({
    required this.groupId,
    required this.userId,
    required this.habitId,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['group_id'] = Variable<String>(groupId);
    map['user_id'] = Variable<String>(userId);
    map['habit_id'] = Variable<String>(habitId);
    map['created_at'] = Variable<String>(createdAt);
    map['updated_at'] = Variable<String>(updatedAt);
    return map;
  }

  HabitGroupLinksCompanion toCompanion(bool nullToAbsent) {
    return HabitGroupLinksCompanion(
      groupId: Value(groupId),
      userId: Value(userId),
      habitId: Value(habitId),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory HabitGroupLinkRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitGroupLinkRow(
      groupId: serializer.fromJson<String>(json['groupId']),
      userId: serializer.fromJson<String>(json['userId']),
      habitId: serializer.fromJson<String>(json['habitId']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'groupId': serializer.toJson<String>(groupId),
      'userId': serializer.toJson<String>(userId),
      'habitId': serializer.toJson<String>(habitId),
      'createdAt': serializer.toJson<String>(createdAt),
      'updatedAt': serializer.toJson<String>(updatedAt),
    };
  }

  HabitGroupLinkRow copyWith({
    String? groupId,
    String? userId,
    String? habitId,
    String? createdAt,
    String? updatedAt,
  }) => HabitGroupLinkRow(
    groupId: groupId ?? this.groupId,
    userId: userId ?? this.userId,
    habitId: habitId ?? this.habitId,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  HabitGroupLinkRow copyWithCompanion(HabitGroupLinksCompanion data) {
    return HabitGroupLinkRow(
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      userId: data.userId.present ? data.userId.value : this.userId,
      habitId: data.habitId.present ? data.habitId.value : this.habitId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitGroupLinkRow(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('habitId: $habitId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(groupId, userId, habitId, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitGroupLinkRow &&
          other.groupId == this.groupId &&
          other.userId == this.userId &&
          other.habitId == this.habitId &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class HabitGroupLinksCompanion extends UpdateCompanion<HabitGroupLinkRow> {
  final Value<String> groupId;
  final Value<String> userId;
  final Value<String> habitId;
  final Value<String> createdAt;
  final Value<String> updatedAt;
  final Value<int> rowid;
  const HabitGroupLinksCompanion({
    this.groupId = const Value.absent(),
    this.userId = const Value.absent(),
    this.habitId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitGroupLinksCompanion.insert({
    required String groupId,
    required String userId,
    required String habitId,
    required String createdAt,
    required String updatedAt,
    this.rowid = const Value.absent(),
  }) : groupId = Value(groupId),
       userId = Value(userId),
       habitId = Value(habitId),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<HabitGroupLinkRow> custom({
    Expression<String>? groupId,
    Expression<String>? userId,
    Expression<String>? habitId,
    Expression<String>? createdAt,
    Expression<String>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (groupId != null) 'group_id': groupId,
      if (userId != null) 'user_id': userId,
      if (habitId != null) 'habit_id': habitId,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitGroupLinksCompanion copyWith({
    Value<String>? groupId,
    Value<String>? userId,
    Value<String>? habitId,
    Value<String>? createdAt,
    Value<String>? updatedAt,
    Value<int>? rowid,
  }) {
    return HabitGroupLinksCompanion(
      groupId: groupId ?? this.groupId,
      userId: userId ?? this.userId,
      habitId: habitId ?? this.habitId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (habitId.present) {
      map['habit_id'] = Variable<String>(habitId.value);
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
    return (StringBuffer('HabitGroupLinksCompanion(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('habitId: $habitId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitGroupCheckinsTable extends HabitGroupCheckins
    with TableInfo<$HabitGroupCheckinsTable, HabitGroupCheckInRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitGroupCheckinsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habit_groups (id) ON DELETE CASCADE',
    ),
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
    groupId,
    userId,
    localDate,
    updatedAt,
    deletedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_group_checkins';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitGroupCheckInRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('user_id')) {
      context.handle(
        _userIdMeta,
        userId.isAcceptableOrUnknown(data['user_id']!, _userIdMeta),
      );
    } else if (isInserting) {
      context.missing(_userIdMeta);
    }
    if (data.containsKey('local_date')) {
      context.handle(
        _localDateMeta,
        localDate.isAcceptableOrUnknown(data['local_date']!, _localDateMeta),
      );
    } else if (isInserting) {
      context.missing(_localDateMeta);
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
  Set<GeneratedColumn> get $primaryKey => {groupId, userId, localDate};
  @override
  HabitGroupCheckInRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitGroupCheckInRow(
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      )!,
      userId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_id'],
      )!,
      localDate: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}local_date'],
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
  $HabitGroupCheckinsTable createAlias(String alias) {
    return $HabitGroupCheckinsTable(attachedDatabase, alias);
  }
}

class HabitGroupCheckInRow extends DataClass
    implements Insertable<HabitGroupCheckInRow> {
  final String groupId;
  final String userId;
  final String localDate;
  final String updatedAt;
  final String? deletedAt;
  const HabitGroupCheckInRow({
    required this.groupId,
    required this.userId,
    required this.localDate,
    required this.updatedAt,
    this.deletedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['group_id'] = Variable<String>(groupId);
    map['user_id'] = Variable<String>(userId);
    map['local_date'] = Variable<String>(localDate);
    map['updated_at'] = Variable<String>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<String>(deletedAt);
    }
    return map;
  }

  HabitGroupCheckinsCompanion toCompanion(bool nullToAbsent) {
    return HabitGroupCheckinsCompanion(
      groupId: Value(groupId),
      userId: Value(userId),
      localDate: Value(localDate),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
    );
  }

  factory HabitGroupCheckInRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitGroupCheckInRow(
      groupId: serializer.fromJson<String>(json['groupId']),
      userId: serializer.fromJson<String>(json['userId']),
      localDate: serializer.fromJson<String>(json['localDate']),
      updatedAt: serializer.fromJson<String>(json['updatedAt']),
      deletedAt: serializer.fromJson<String?>(json['deletedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'groupId': serializer.toJson<String>(groupId),
      'userId': serializer.toJson<String>(userId),
      'localDate': serializer.toJson<String>(localDate),
      'updatedAt': serializer.toJson<String>(updatedAt),
      'deletedAt': serializer.toJson<String?>(deletedAt),
    };
  }

  HabitGroupCheckInRow copyWith({
    String? groupId,
    String? userId,
    String? localDate,
    String? updatedAt,
    Value<String?> deletedAt = const Value.absent(),
  }) => HabitGroupCheckInRow(
    groupId: groupId ?? this.groupId,
    userId: userId ?? this.userId,
    localDate: localDate ?? this.localDate,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
  );
  HabitGroupCheckInRow copyWithCompanion(HabitGroupCheckinsCompanion data) {
    return HabitGroupCheckInRow(
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      userId: data.userId.present ? data.userId.value : this.userId,
      localDate: data.localDate.present ? data.localDate.value : this.localDate,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitGroupCheckInRow(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('localDate: $localDate, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(groupId, userId, localDate, updatedAt, deletedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitGroupCheckInRow &&
          other.groupId == this.groupId &&
          other.userId == this.userId &&
          other.localDate == this.localDate &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt);
}

class HabitGroupCheckinsCompanion
    extends UpdateCompanion<HabitGroupCheckInRow> {
  final Value<String> groupId;
  final Value<String> userId;
  final Value<String> localDate;
  final Value<String> updatedAt;
  final Value<String?> deletedAt;
  final Value<int> rowid;
  const HabitGroupCheckinsCompanion({
    this.groupId = const Value.absent(),
    this.userId = const Value.absent(),
    this.localDate = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitGroupCheckinsCompanion.insert({
    required String groupId,
    required String userId,
    required String localDate,
    required String updatedAt,
    this.deletedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : groupId = Value(groupId),
       userId = Value(userId),
       localDate = Value(localDate),
       updatedAt = Value(updatedAt);
  static Insertable<HabitGroupCheckInRow> custom({
    Expression<String>? groupId,
    Expression<String>? userId,
    Expression<String>? localDate,
    Expression<String>? updatedAt,
    Expression<String>? deletedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (groupId != null) 'group_id': groupId,
      if (userId != null) 'user_id': userId,
      if (localDate != null) 'local_date': localDate,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitGroupCheckinsCompanion copyWith({
    Value<String>? groupId,
    Value<String>? userId,
    Value<String>? localDate,
    Value<String>? updatedAt,
    Value<String?>? deletedAt,
    Value<int>? rowid,
  }) {
    return HabitGroupCheckinsCompanion(
      groupId: groupId ?? this.groupId,
      userId: userId ?? this.userId,
      localDate: localDate ?? this.localDate,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (userId.present) {
      map['user_id'] = Variable<String>(userId.value);
    }
    if (localDate.present) {
      map['local_date'] = Variable<String>(localDate.value);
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
    return (StringBuffer('HabitGroupCheckinsCompanion(')
          ..write('groupId: $groupId, ')
          ..write('userId: $userId, ')
          ..write('localDate: $localDate, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HabitGroupInvitesTable extends HabitGroupInvites
    with TableInfo<$HabitGroupInvitesTable, HabitGroupInviteRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HabitGroupInvitesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _groupIdMeta = const VerificationMeta(
    'groupId',
  );
  @override
  late final GeneratedColumn<String> groupId = GeneratedColumn<String>(
    'group_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES habit_groups (id) ON DELETE CASCADE',
    ),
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
  static const VerificationMeta _expiresAtMeta = const VerificationMeta(
    'expiresAt',
  );
  @override
  late final GeneratedColumn<String> expiresAt = GeneratedColumn<String>(
    'expires_at',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _revokedAtMeta = const VerificationMeta(
    'revokedAt',
  );
  @override
  late final GeneratedColumn<String> revokedAt = GeneratedColumn<String>(
    'revoked_at',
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
    code,
    groupId,
    createdBy,
    expiresAt,
    revokedAt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'habit_group_invites';
  @override
  VerificationContext validateIntegrity(
    Insertable<HabitGroupInviteRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('group_id')) {
      context.handle(
        _groupIdMeta,
        groupId.isAcceptableOrUnknown(data['group_id']!, _groupIdMeta),
      );
    } else if (isInserting) {
      context.missing(_groupIdMeta);
    }
    if (data.containsKey('created_by')) {
      context.handle(
        _createdByMeta,
        createdBy.isAcceptableOrUnknown(data['created_by']!, _createdByMeta),
      );
    } else if (isInserting) {
      context.missing(_createdByMeta);
    }
    if (data.containsKey('expires_at')) {
      context.handle(
        _expiresAtMeta,
        expiresAt.isAcceptableOrUnknown(data['expires_at']!, _expiresAtMeta),
      );
    } else if (isInserting) {
      context.missing(_expiresAtMeta);
    }
    if (data.containsKey('revoked_at')) {
      context.handle(
        _revokedAtMeta,
        revokedAt.isAcceptableOrUnknown(data['revoked_at']!, _revokedAtMeta),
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
  Set<GeneratedColumn> get $primaryKey => {code};
  @override
  HabitGroupInviteRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return HabitGroupInviteRow(
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      groupId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}group_id'],
      )!,
      createdBy: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_by'],
      )!,
      expiresAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}expires_at'],
      )!,
      revokedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}revoked_at'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $HabitGroupInvitesTable createAlias(String alias) {
    return $HabitGroupInvitesTable(attachedDatabase, alias);
  }
}

class HabitGroupInviteRow extends DataClass
    implements Insertable<HabitGroupInviteRow> {
  final String code;
  final String groupId;
  final String createdBy;
  final String expiresAt;
  final String? revokedAt;
  final String createdAt;
  const HabitGroupInviteRow({
    required this.code,
    required this.groupId,
    required this.createdBy,
    required this.expiresAt,
    this.revokedAt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['code'] = Variable<String>(code);
    map['group_id'] = Variable<String>(groupId);
    map['created_by'] = Variable<String>(createdBy);
    map['expires_at'] = Variable<String>(expiresAt);
    if (!nullToAbsent || revokedAt != null) {
      map['revoked_at'] = Variable<String>(revokedAt);
    }
    map['created_at'] = Variable<String>(createdAt);
    return map;
  }

  HabitGroupInvitesCompanion toCompanion(bool nullToAbsent) {
    return HabitGroupInvitesCompanion(
      code: Value(code),
      groupId: Value(groupId),
      createdBy: Value(createdBy),
      expiresAt: Value(expiresAt),
      revokedAt: revokedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(revokedAt),
      createdAt: Value(createdAt),
    );
  }

  factory HabitGroupInviteRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return HabitGroupInviteRow(
      code: serializer.fromJson<String>(json['code']),
      groupId: serializer.fromJson<String>(json['groupId']),
      createdBy: serializer.fromJson<String>(json['createdBy']),
      expiresAt: serializer.fromJson<String>(json['expiresAt']),
      revokedAt: serializer.fromJson<String?>(json['revokedAt']),
      createdAt: serializer.fromJson<String>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'code': serializer.toJson<String>(code),
      'groupId': serializer.toJson<String>(groupId),
      'createdBy': serializer.toJson<String>(createdBy),
      'expiresAt': serializer.toJson<String>(expiresAt),
      'revokedAt': serializer.toJson<String?>(revokedAt),
      'createdAt': serializer.toJson<String>(createdAt),
    };
  }

  HabitGroupInviteRow copyWith({
    String? code,
    String? groupId,
    String? createdBy,
    String? expiresAt,
    Value<String?> revokedAt = const Value.absent(),
    String? createdAt,
  }) => HabitGroupInviteRow(
    code: code ?? this.code,
    groupId: groupId ?? this.groupId,
    createdBy: createdBy ?? this.createdBy,
    expiresAt: expiresAt ?? this.expiresAt,
    revokedAt: revokedAt.present ? revokedAt.value : this.revokedAt,
    createdAt: createdAt ?? this.createdAt,
  );
  HabitGroupInviteRow copyWithCompanion(HabitGroupInvitesCompanion data) {
    return HabitGroupInviteRow(
      code: data.code.present ? data.code.value : this.code,
      groupId: data.groupId.present ? data.groupId.value : this.groupId,
      createdBy: data.createdBy.present ? data.createdBy.value : this.createdBy,
      expiresAt: data.expiresAt.present ? data.expiresAt.value : this.expiresAt,
      revokedAt: data.revokedAt.present ? data.revokedAt.value : this.revokedAt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('HabitGroupInviteRow(')
          ..write('code: $code, ')
          ..write('groupId: $groupId, ')
          ..write('createdBy: $createdBy, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('revokedAt: $revokedAt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(code, groupId, createdBy, expiresAt, revokedAt, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitGroupInviteRow &&
          other.code == this.code &&
          other.groupId == this.groupId &&
          other.createdBy == this.createdBy &&
          other.expiresAt == this.expiresAt &&
          other.revokedAt == this.revokedAt &&
          other.createdAt == this.createdAt);
}

class HabitGroupInvitesCompanion extends UpdateCompanion<HabitGroupInviteRow> {
  final Value<String> code;
  final Value<String> groupId;
  final Value<String> createdBy;
  final Value<String> expiresAt;
  final Value<String?> revokedAt;
  final Value<String> createdAt;
  final Value<int> rowid;
  const HabitGroupInvitesCompanion({
    this.code = const Value.absent(),
    this.groupId = const Value.absent(),
    this.createdBy = const Value.absent(),
    this.expiresAt = const Value.absent(),
    this.revokedAt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HabitGroupInvitesCompanion.insert({
    required String code,
    required String groupId,
    required String createdBy,
    required String expiresAt,
    this.revokedAt = const Value.absent(),
    required String createdAt,
    this.rowid = const Value.absent(),
  }) : code = Value(code),
       groupId = Value(groupId),
       createdBy = Value(createdBy),
       expiresAt = Value(expiresAt),
       createdAt = Value(createdAt);
  static Insertable<HabitGroupInviteRow> custom({
    Expression<String>? code,
    Expression<String>? groupId,
    Expression<String>? createdBy,
    Expression<String>? expiresAt,
    Expression<String>? revokedAt,
    Expression<String>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (code != null) 'code': code,
      if (groupId != null) 'group_id': groupId,
      if (createdBy != null) 'created_by': createdBy,
      if (expiresAt != null) 'expires_at': expiresAt,
      if (revokedAt != null) 'revoked_at': revokedAt,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HabitGroupInvitesCompanion copyWith({
    Value<String>? code,
    Value<String>? groupId,
    Value<String>? createdBy,
    Value<String>? expiresAt,
    Value<String?>? revokedAt,
    Value<String>? createdAt,
    Value<int>? rowid,
  }) {
    return HabitGroupInvitesCompanion(
      code: code ?? this.code,
      groupId: groupId ?? this.groupId,
      createdBy: createdBy ?? this.createdBy,
      expiresAt: expiresAt ?? this.expiresAt,
      revokedAt: revokedAt ?? this.revokedAt,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (groupId.present) {
      map['group_id'] = Variable<String>(groupId.value);
    }
    if (createdBy.present) {
      map['created_by'] = Variable<String>(createdBy.value);
    }
    if (expiresAt.present) {
      map['expires_at'] = Variable<String>(expiresAt.value);
    }
    if (revokedAt.present) {
      map['revoked_at'] = Variable<String>(revokedAt.value);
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
    return (StringBuffer('HabitGroupInvitesCompanion(')
          ..write('code: $code, ')
          ..write('groupId: $groupId, ')
          ..write('createdBy: $createdBy, ')
          ..write('expiresAt: $expiresAt, ')
          ..write('revokedAt: $revokedAt, ')
          ..write('createdAt: $createdAt, ')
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
  late final $PulseQuestionsTable pulseQuestions = $PulseQuestionsTable(this);
  late final $PulseTopicsTable pulseTopics = $PulseTopicsTable(this);
  late final $PulseWritingsTable pulseWritings = $PulseWritingsTable(this);
  late final $PulseDraftsTable pulseDrafts = $PulseDraftsTable(this);
  late final $PulseKeyEnvelopeMetaTable pulseKeyEnvelopeMeta =
      $PulseKeyEnvelopeMetaTable(this);
  late final $ReflectionActivityDaysTable reflectionActivityDays =
      $ReflectionActivityDaysTable(this);
  late final $HabitGroupsTable habitGroups = $HabitGroupsTable(this);
  late final $HabitGroupMembersTable habitGroupMembers =
      $HabitGroupMembersTable(this);
  late final $HabitGroupLinksTable habitGroupLinks = $HabitGroupLinksTable(
    this,
  );
  late final $HabitGroupCheckinsTable habitGroupCheckins =
      $HabitGroupCheckinsTable(this);
  late final $HabitGroupInvitesTable habitGroupInvites =
      $HabitGroupInvitesTable(this);
  late final Index idxCheckInsHabitDate = Index(
    'idx_check_ins_habit_date',
    'CREATE INDEX idx_check_ins_habit_date ON check_ins (habit_id, local_date)',
  );
  late final Index idxSyncOutboxDrain = Index(
    'idx_sync_outbox_drain',
    'CREATE INDEX idx_sync_outbox_drain ON sync_outbox (dead_at, next_attempt_at, created_at, id)',
  );
  late final Index idxPulseWritingsWeekActive = Index(
    'idx_pulse_writings_week_active',
    'CREATE INDEX idx_pulse_writings_week_active ON pulse_writings (week_key, deleted_at)',
  );
  late final Index idxHabitGroupMembersGroupJoined = Index(
    'idx_habit_group_members_group_joined',
    'CREATE INDEX idx_habit_group_members_group_joined ON habit_group_members (group_id, joined_at, id)',
  );
  late final Index idxHabitGroupCheckinsGroupDate = Index(
    'idx_habit_group_checkins_group_date',
    'CREATE INDEX idx_habit_group_checkins_group_date ON habit_group_checkins (group_id, local_date)',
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
    pulseQuestions,
    pulseTopics,
    pulseWritings,
    pulseDrafts,
    pulseKeyEnvelopeMeta,
    reflectionActivityDays,
    habitGroups,
    habitGroupMembers,
    habitGroupLinks,
    habitGroupCheckins,
    habitGroupInvites,
    idxCheckInsHabitDate,
    idxSyncOutboxDrain,
    idxPulseWritingsWeekActive,
    idxHabitGroupMembersGroupJoined,
    idxHabitGroupCheckinsGroupDate,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'habit_groups',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('habit_group_members', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'habit_groups',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('habit_group_links', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'habit_groups',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('habit_group_checkins', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'habit_groups',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('habit_group_invites', kind: UpdateKind.delete)],
    ),
  ]);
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
      Value<int> lastPulseRev,
      Value<String?> lastSyncedAt,
      Value<String?> lastGroupsPulledAt,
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
      Value<int> lastPulseRev,
      Value<String?> lastSyncedAt,
      Value<String?> lastGroupsPulledAt,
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

  ColumnFilters<int> get lastPulseRev => $composableBuilder(
    column: $table.lastPulseRev,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastGroupsPulledAt => $composableBuilder(
    column: $table.lastGroupsPulledAt,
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

  ColumnOrderings<int> get lastPulseRev => $composableBuilder(
    column: $table.lastPulseRev,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastGroupsPulledAt => $composableBuilder(
    column: $table.lastGroupsPulledAt,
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

  GeneratedColumn<int> get lastPulseRev => $composableBuilder(
    column: $table.lastPulseRev,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastSyncedAt => $composableBuilder(
    column: $table.lastSyncedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastGroupsPulledAt => $composableBuilder(
    column: $table.lastGroupsPulledAt,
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
                Value<int> lastPulseRev = const Value.absent(),
                Value<String?> lastSyncedAt = const Value.absent(),
                Value<String?> lastGroupsPulledAt = const Value.absent(),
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
                lastPulseRev: lastPulseRev,
                lastSyncedAt: lastSyncedAt,
                lastGroupsPulledAt: lastGroupsPulledAt,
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
                Value<int> lastPulseRev = const Value.absent(),
                Value<String?> lastSyncedAt = const Value.absent(),
                Value<String?> lastGroupsPulledAt = const Value.absent(),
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
                lastPulseRev: lastPulseRev,
                lastSyncedAt: lastSyncedAt,
                lastGroupsPulledAt: lastGroupsPulledAt,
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
  Value<String> habitKind,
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
  Value<String> habitKind,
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

  ColumnFilters<String> get habitKind => $composableBuilder(
    column: $table.habitKind,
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

  ColumnOrderings<String> get habitKind => $composableBuilder(
    column: $table.habitKind,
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

  GeneratedColumn<String> get habitKind =>
      $composableBuilder(column: $table.habitKind, builder: (column) => column);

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
                Value<String> habitKind = const Value.absent(),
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
                habitKind: habitKind,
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
                Value<String> habitKind = const Value.absent(),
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
                habitKind: habitKind,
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
typedef $$PulseQuestionsTableCreateCompanionBuilder =
    PulseQuestionsCompanion Function({
      required String id,
      required String prompt,
      required String family,
      Value<String?> defaultTopicId,
      Value<String> locale,
      required int active,
      required int sortOrder,
      required int version,
      required String syncedAt,
      Value<int> rowid,
    });
typedef $$PulseQuestionsTableUpdateCompanionBuilder =
    PulseQuestionsCompanion Function({
      Value<String> id,
      Value<String> prompt,
      Value<String> family,
      Value<String?> defaultTopicId,
      Value<String> locale,
      Value<int> active,
      Value<int> sortOrder,
      Value<int> version,
      Value<String> syncedAt,
      Value<int> rowid,
    });

class $$PulseQuestionsTableFilterComposer
    extends Composer<_$AppDatabase, $PulseQuestionsTable> {
  $$PulseQuestionsTableFilterComposer({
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

  ColumnFilters<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get family => $composableBuilder(
    column: $table.family,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get defaultTopicId => $composableBuilder(
    column: $table.defaultTopicId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get locale => $composableBuilder(
    column: $table.locale,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PulseQuestionsTableOrderingComposer
    extends Composer<_$AppDatabase, $PulseQuestionsTable> {
  $$PulseQuestionsTableOrderingComposer({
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

  ColumnOrderings<String> get prompt => $composableBuilder(
    column: $table.prompt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get family => $composableBuilder(
    column: $table.family,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get defaultTopicId => $composableBuilder(
    column: $table.defaultTopicId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get locale => $composableBuilder(
    column: $table.locale,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sortOrder => $composableBuilder(
    column: $table.sortOrder,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PulseQuestionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PulseQuestionsTable> {
  $$PulseQuestionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get prompt =>
      $composableBuilder(column: $table.prompt, builder: (column) => column);

  GeneratedColumn<String> get family =>
      $composableBuilder(column: $table.family, builder: (column) => column);

  GeneratedColumn<String> get defaultTopicId => $composableBuilder(
    column: $table.defaultTopicId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get locale =>
      $composableBuilder(column: $table.locale, builder: (column) => column);

  GeneratedColumn<int> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$PulseQuestionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PulseQuestionsTable,
          PulseQuestionRow,
          $$PulseQuestionsTableFilterComposer,
          $$PulseQuestionsTableOrderingComposer,
          $$PulseQuestionsTableAnnotationComposer,
          $$PulseQuestionsTableCreateCompanionBuilder,
          $$PulseQuestionsTableUpdateCompanionBuilder,
          (
            PulseQuestionRow,
            BaseReferences<
              _$AppDatabase,
              $PulseQuestionsTable,
              PulseQuestionRow
            >,
          ),
          PulseQuestionRow,
          PrefetchHooks Function()
        > {
  $$PulseQuestionsTableTableManager(
    _$AppDatabase db,
    $PulseQuestionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PulseQuestionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PulseQuestionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PulseQuestionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> prompt = const Value.absent(),
                Value<String> family = const Value.absent(),
                Value<String?> defaultTopicId = const Value.absent(),
                Value<String> locale = const Value.absent(),
                Value<int> active = const Value.absent(),
                Value<int> sortOrder = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<String> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseQuestionsCompanion(
                id: id,
                prompt: prompt,
                family: family,
                defaultTopicId: defaultTopicId,
                locale: locale,
                active: active,
                sortOrder: sortOrder,
                version: version,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String prompt,
                required String family,
                Value<String?> defaultTopicId = const Value.absent(),
                Value<String> locale = const Value.absent(),
                required int active,
                required int sortOrder,
                required int version,
                required String syncedAt,
                Value<int> rowid = const Value.absent(),
              }) => PulseQuestionsCompanion.insert(
                id: id,
                prompt: prompt,
                family: family,
                defaultTopicId: defaultTopicId,
                locale: locale,
                active: active,
                sortOrder: sortOrder,
                version: version,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PulseQuestionsTable, PulseQuestionRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PulseQuestionsTable,
                    PulseQuestionRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PulseQuestionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PulseQuestionsTable,
      PulseQuestionRow,
      $$PulseQuestionsTableFilterComposer,
      $$PulseQuestionsTableOrderingComposer,
      $$PulseQuestionsTableAnnotationComposer,
      $$PulseQuestionsTableCreateCompanionBuilder,
      $$PulseQuestionsTableUpdateCompanionBuilder,
      (
        PulseQuestionRow,
        BaseReferences<_$AppDatabase, $PulseQuestionsTable, PulseQuestionRow>,
      ),
      PulseQuestionRow,
      PrefetchHooks Function()
    >;
typedef $$PulseTopicsTableCreateCompanionBuilder =
    PulseTopicsCompanion Function({
      required String id,
      required String label,
      Value<String?> description,
      required int active,
      Value<String?> aliasOf,
      required int version,
      required String syncedAt,
      Value<int> rowid,
    });
typedef $$PulseTopicsTableUpdateCompanionBuilder =
    PulseTopicsCompanion Function({
      Value<String> id,
      Value<String> label,
      Value<String?> description,
      Value<int> active,
      Value<String?> aliasOf,
      Value<int> version,
      Value<String> syncedAt,
      Value<int> rowid,
    });

class $$PulseTopicsTableFilterComposer
    extends Composer<_$AppDatabase, $PulseTopicsTable> {
  $$PulseTopicsTableFilterComposer({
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

  ColumnFilters<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get aliasOf => $composableBuilder(
    column: $table.aliasOf,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PulseTopicsTableOrderingComposer
    extends Composer<_$AppDatabase, $PulseTopicsTable> {
  $$PulseTopicsTableOrderingComposer({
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

  ColumnOrderings<String> get label => $composableBuilder(
    column: $table.label,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get active => $composableBuilder(
    column: $table.active,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get aliasOf => $composableBuilder(
    column: $table.aliasOf,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get version => $composableBuilder(
    column: $table.version,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PulseTopicsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PulseTopicsTable> {
  $$PulseTopicsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get label =>
      $composableBuilder(column: $table.label, builder: (column) => column);

  GeneratedColumn<String> get description => $composableBuilder(
    column: $table.description,
    builder: (column) => column,
  );

  GeneratedColumn<int> get active =>
      $composableBuilder(column: $table.active, builder: (column) => column);

  GeneratedColumn<String> get aliasOf =>
      $composableBuilder(column: $table.aliasOf, builder: (column) => column);

  GeneratedColumn<int> get version =>
      $composableBuilder(column: $table.version, builder: (column) => column);

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$PulseTopicsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PulseTopicsTable,
          PulseTopicRow,
          $$PulseTopicsTableFilterComposer,
          $$PulseTopicsTableOrderingComposer,
          $$PulseTopicsTableAnnotationComposer,
          $$PulseTopicsTableCreateCompanionBuilder,
          $$PulseTopicsTableUpdateCompanionBuilder,
          (
            PulseTopicRow,
            BaseReferences<_$AppDatabase, $PulseTopicsTable, PulseTopicRow>,
          ),
          PulseTopicRow,
          PrefetchHooks Function()
        > {
  $$PulseTopicsTableTableManager(_$AppDatabase db, $PulseTopicsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PulseTopicsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PulseTopicsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PulseTopicsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> label = const Value.absent(),
                Value<String?> description = const Value.absent(),
                Value<int> active = const Value.absent(),
                Value<String?> aliasOf = const Value.absent(),
                Value<int> version = const Value.absent(),
                Value<String> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseTopicsCompanion(
                id: id,
                label: label,
                description: description,
                active: active,
                aliasOf: aliasOf,
                version: version,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String label,
                Value<String?> description = const Value.absent(),
                required int active,
                Value<String?> aliasOf = const Value.absent(),
                required int version,
                required String syncedAt,
                Value<int> rowid = const Value.absent(),
              }) => PulseTopicsCompanion.insert(
                id: id,
                label: label,
                description: description,
                active: active,
                aliasOf: aliasOf,
                version: version,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PulseTopicsTable, PulseTopicRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PulseTopicsTable,
                    PulseTopicRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PulseTopicsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PulseTopicsTable,
      PulseTopicRow,
      $$PulseTopicsTableFilterComposer,
      $$PulseTopicsTableOrderingComposer,
      $$PulseTopicsTableAnnotationComposer,
      $$PulseTopicsTableCreateCompanionBuilder,
      $$PulseTopicsTableUpdateCompanionBuilder,
      (
        PulseTopicRow,
        BaseReferences<_$AppDatabase, $PulseTopicsTable, PulseTopicRow>,
      ),
      PulseTopicRow,
      PrefetchHooks Function()
    >;
typedef $$PulseWritingsTableCreateCompanionBuilder =
    PulseWritingsCompanion Function({
      required String id,
      required String authorId,
      Value<String?> questionId,
      required String bodyCiphertext,
      required String bodyNonce,
      Value<int> cipherVersion,
      Value<String?> topicIdsJson,
      required String weekKey,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      required String syncState,
      Value<int> revision,
      Value<int?> classifiedRevision,
      Value<int> rowid,
    });
typedef $$PulseWritingsTableUpdateCompanionBuilder =
    PulseWritingsCompanion Function({
      Value<String> id,
      Value<String> authorId,
      Value<String?> questionId,
      Value<String> bodyCiphertext,
      Value<String> bodyNonce,
      Value<int> cipherVersion,
      Value<String?> topicIdsJson,
      Value<String> weekKey,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<String> syncState,
      Value<int> revision,
      Value<int?> classifiedRevision,
      Value<int> rowid,
    });

class $$PulseWritingsTableFilterComposer
    extends Composer<_$AppDatabase, $PulseWritingsTable> {
  $$PulseWritingsTableFilterComposer({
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

  ColumnFilters<String> get authorId => $composableBuilder(
    column: $table.authorId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get questionId => $composableBuilder(
    column: $table.questionId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyCiphertext => $composableBuilder(
    column: $table.bodyCiphertext,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyNonce => $composableBuilder(
    column: $table.bodyNonce,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cipherVersion => $composableBuilder(
    column: $table.cipherVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get topicIdsJson => $composableBuilder(
    column: $table.topicIdsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get weekKey => $composableBuilder(
    column: $table.weekKey,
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

  ColumnFilters<String> get syncState => $composableBuilder(
    column: $table.syncState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get classifiedRevision => $composableBuilder(
    column: $table.classifiedRevision,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PulseWritingsTableOrderingComposer
    extends Composer<_$AppDatabase, $PulseWritingsTable> {
  $$PulseWritingsTableOrderingComposer({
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

  ColumnOrderings<String> get authorId => $composableBuilder(
    column: $table.authorId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get questionId => $composableBuilder(
    column: $table.questionId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyCiphertext => $composableBuilder(
    column: $table.bodyCiphertext,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyNonce => $composableBuilder(
    column: $table.bodyNonce,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cipherVersion => $composableBuilder(
    column: $table.cipherVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get topicIdsJson => $composableBuilder(
    column: $table.topicIdsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get weekKey => $composableBuilder(
    column: $table.weekKey,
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

  ColumnOrderings<String> get syncState => $composableBuilder(
    column: $table.syncState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get classifiedRevision => $composableBuilder(
    column: $table.classifiedRevision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PulseWritingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PulseWritingsTable> {
  $$PulseWritingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get authorId =>
      $composableBuilder(column: $table.authorId, builder: (column) => column);

  GeneratedColumn<String> get questionId => $composableBuilder(
    column: $table.questionId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bodyCiphertext => $composableBuilder(
    column: $table.bodyCiphertext,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bodyNonce =>
      $composableBuilder(column: $table.bodyNonce, builder: (column) => column);

  GeneratedColumn<int> get cipherVersion => $composableBuilder(
    column: $table.cipherVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get topicIdsJson => $composableBuilder(
    column: $table.topicIdsJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get weekKey =>
      $composableBuilder(column: $table.weekKey, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get syncState =>
      $composableBuilder(column: $table.syncState, builder: (column) => column);

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);

  GeneratedColumn<int> get classifiedRevision => $composableBuilder(
    column: $table.classifiedRevision,
    builder: (column) => column,
  );
}

class $$PulseWritingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PulseWritingsTable,
          PulseWritingRow,
          $$PulseWritingsTableFilterComposer,
          $$PulseWritingsTableOrderingComposer,
          $$PulseWritingsTableAnnotationComposer,
          $$PulseWritingsTableCreateCompanionBuilder,
          $$PulseWritingsTableUpdateCompanionBuilder,
          (
            PulseWritingRow,
            BaseReferences<_$AppDatabase, $PulseWritingsTable, PulseWritingRow>,
          ),
          PulseWritingRow,
          PrefetchHooks Function()
        > {
  $$PulseWritingsTableTableManager(_$AppDatabase db, $PulseWritingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PulseWritingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PulseWritingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PulseWritingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> authorId = const Value.absent(),
                Value<String?> questionId = const Value.absent(),
                Value<String> bodyCiphertext = const Value.absent(),
                Value<String> bodyNonce = const Value.absent(),
                Value<int> cipherVersion = const Value.absent(),
                Value<String?> topicIdsJson = const Value.absent(),
                Value<String> weekKey = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<String> syncState = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int?> classifiedRevision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseWritingsCompanion(
                id: id,
                authorId: authorId,
                questionId: questionId,
                bodyCiphertext: bodyCiphertext,
                bodyNonce: bodyNonce,
                cipherVersion: cipherVersion,
                topicIdsJson: topicIdsJson,
                weekKey: weekKey,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncState: syncState,
                revision: revision,
                classifiedRevision: classifiedRevision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String authorId,
                Value<String?> questionId = const Value.absent(),
                required String bodyCiphertext,
                required String bodyNonce,
                Value<int> cipherVersion = const Value.absent(),
                Value<String?> topicIdsJson = const Value.absent(),
                required String weekKey,
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                required String syncState,
                Value<int> revision = const Value.absent(),
                Value<int?> classifiedRevision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseWritingsCompanion.insert(
                id: id,
                authorId: authorId,
                questionId: questionId,
                bodyCiphertext: bodyCiphertext,
                bodyNonce: bodyNonce,
                cipherVersion: cipherVersion,
                topicIdsJson: topicIdsJson,
                weekKey: weekKey,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                syncState: syncState,
                revision: revision,
                classifiedRevision: classifiedRevision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PulseWritingsTable, PulseWritingRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PulseWritingsTable,
                    PulseWritingRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PulseWritingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PulseWritingsTable,
      PulseWritingRow,
      $$PulseWritingsTableFilterComposer,
      $$PulseWritingsTableOrderingComposer,
      $$PulseWritingsTableAnnotationComposer,
      $$PulseWritingsTableCreateCompanionBuilder,
      $$PulseWritingsTableUpdateCompanionBuilder,
      (
        PulseWritingRow,
        BaseReferences<_$AppDatabase, $PulseWritingsTable, PulseWritingRow>,
      ),
      PulseWritingRow,
      PrefetchHooks Function()
    >;
typedef $$PulseDraftsTableCreateCompanionBuilder =
    PulseDraftsCompanion Function({
      required String id,
      required String bodyCiphertext,
      required String bodyNonce,
      Value<int> cipherVersion,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$PulseDraftsTableUpdateCompanionBuilder =
    PulseDraftsCompanion Function({
      Value<String> id,
      Value<String> bodyCiphertext,
      Value<String> bodyNonce,
      Value<int> cipherVersion,
      Value<String> updatedAt,
      Value<int> rowid,
    });

class $$PulseDraftsTableFilterComposer
    extends Composer<_$AppDatabase, $PulseDraftsTable> {
  $$PulseDraftsTableFilterComposer({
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

  ColumnFilters<String> get bodyCiphertext => $composableBuilder(
    column: $table.bodyCiphertext,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bodyNonce => $composableBuilder(
    column: $table.bodyNonce,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cipherVersion => $composableBuilder(
    column: $table.cipherVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PulseDraftsTableOrderingComposer
    extends Composer<_$AppDatabase, $PulseDraftsTable> {
  $$PulseDraftsTableOrderingComposer({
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

  ColumnOrderings<String> get bodyCiphertext => $composableBuilder(
    column: $table.bodyCiphertext,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bodyNonce => $composableBuilder(
    column: $table.bodyNonce,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cipherVersion => $composableBuilder(
    column: $table.cipherVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PulseDraftsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PulseDraftsTable> {
  $$PulseDraftsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bodyCiphertext => $composableBuilder(
    column: $table.bodyCiphertext,
    builder: (column) => column,
  );

  GeneratedColumn<String> get bodyNonce =>
      $composableBuilder(column: $table.bodyNonce, builder: (column) => column);

  GeneratedColumn<int> get cipherVersion => $composableBuilder(
    column: $table.cipherVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$PulseDraftsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PulseDraftsTable,
          PulseDraftRow,
          $$PulseDraftsTableFilterComposer,
          $$PulseDraftsTableOrderingComposer,
          $$PulseDraftsTableAnnotationComposer,
          $$PulseDraftsTableCreateCompanionBuilder,
          $$PulseDraftsTableUpdateCompanionBuilder,
          (
            PulseDraftRow,
            BaseReferences<_$AppDatabase, $PulseDraftsTable, PulseDraftRow>,
          ),
          PulseDraftRow,
          PrefetchHooks Function()
        > {
  $$PulseDraftsTableTableManager(_$AppDatabase db, $PulseDraftsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PulseDraftsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PulseDraftsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PulseDraftsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> bodyCiphertext = const Value.absent(),
                Value<String> bodyNonce = const Value.absent(),
                Value<int> cipherVersion = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseDraftsCompanion(
                id: id,
                bodyCiphertext: bodyCiphertext,
                bodyNonce: bodyNonce,
                cipherVersion: cipherVersion,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String bodyCiphertext,
                required String bodyNonce,
                Value<int> cipherVersion = const Value.absent(),
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => PulseDraftsCompanion.insert(
                id: id,
                bodyCiphertext: bodyCiphertext,
                bodyNonce: bodyNonce,
                cipherVersion: cipherVersion,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PulseDraftsTable, PulseDraftRow>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PulseDraftsTable,
                    PulseDraftRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PulseDraftsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PulseDraftsTable,
      PulseDraftRow,
      $$PulseDraftsTableFilterComposer,
      $$PulseDraftsTableOrderingComposer,
      $$PulseDraftsTableAnnotationComposer,
      $$PulseDraftsTableCreateCompanionBuilder,
      $$PulseDraftsTableUpdateCompanionBuilder,
      (
        PulseDraftRow,
        BaseReferences<_$AppDatabase, $PulseDraftsTable, PulseDraftRow>,
      ),
      PulseDraftRow,
      PrefetchHooks Function()
    >;
typedef $$PulseKeyEnvelopeMetaTableCreateCompanionBuilder =
    PulseKeyEnvelopeMetaCompanion Function({
      Value<String> id,
      required int envelopeVersion,
      required int hasRecoveryEnvelope,
      Value<String?> syncedAt,
      Value<int> rowid,
    });
typedef $$PulseKeyEnvelopeMetaTableUpdateCompanionBuilder =
    PulseKeyEnvelopeMetaCompanion Function({
      Value<String> id,
      Value<int> envelopeVersion,
      Value<int> hasRecoveryEnvelope,
      Value<String?> syncedAt,
      Value<int> rowid,
    });

class $$PulseKeyEnvelopeMetaTableFilterComposer
    extends Composer<_$AppDatabase, $PulseKeyEnvelopeMetaTable> {
  $$PulseKeyEnvelopeMetaTableFilterComposer({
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

  ColumnFilters<int> get envelopeVersion => $composableBuilder(
    column: $table.envelopeVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get hasRecoveryEnvelope => $composableBuilder(
    column: $table.hasRecoveryEnvelope,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PulseKeyEnvelopeMetaTableOrderingComposer
    extends Composer<_$AppDatabase, $PulseKeyEnvelopeMetaTable> {
  $$PulseKeyEnvelopeMetaTableOrderingComposer({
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

  ColumnOrderings<int> get envelopeVersion => $composableBuilder(
    column: $table.envelopeVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get hasRecoveryEnvelope => $composableBuilder(
    column: $table.hasRecoveryEnvelope,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PulseKeyEnvelopeMetaTableAnnotationComposer
    extends Composer<_$AppDatabase, $PulseKeyEnvelopeMetaTable> {
  $$PulseKeyEnvelopeMetaTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get envelopeVersion => $composableBuilder(
    column: $table.envelopeVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get hasRecoveryEnvelope => $composableBuilder(
    column: $table.hasRecoveryEnvelope,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$PulseKeyEnvelopeMetaTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PulseKeyEnvelopeMetaTable,
          PulseKeyEnvelopeMetaRow,
          $$PulseKeyEnvelopeMetaTableFilterComposer,
          $$PulseKeyEnvelopeMetaTableOrderingComposer,
          $$PulseKeyEnvelopeMetaTableAnnotationComposer,
          $$PulseKeyEnvelopeMetaTableCreateCompanionBuilder,
          $$PulseKeyEnvelopeMetaTableUpdateCompanionBuilder,
          (
            PulseKeyEnvelopeMetaRow,
            BaseReferences<
              _$AppDatabase,
              $PulseKeyEnvelopeMetaTable,
              PulseKeyEnvelopeMetaRow
            >,
          ),
          PulseKeyEnvelopeMetaRow,
          PrefetchHooks Function()
        > {
  $$PulseKeyEnvelopeMetaTableTableManager(
    _$AppDatabase db,
    $PulseKeyEnvelopeMetaTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PulseKeyEnvelopeMetaTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PulseKeyEnvelopeMetaTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$PulseKeyEnvelopeMetaTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> envelopeVersion = const Value.absent(),
                Value<int> hasRecoveryEnvelope = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseKeyEnvelopeMetaCompanion(
                id: id,
                envelopeVersion: envelopeVersion,
                hasRecoveryEnvelope: hasRecoveryEnvelope,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                required int envelopeVersion,
                required int hasRecoveryEnvelope,
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PulseKeyEnvelopeMetaCompanion.insert(
                id: id,
                envelopeVersion: envelopeVersion,
                hasRecoveryEnvelope: hasRecoveryEnvelope,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $PulseKeyEnvelopeMetaTable,
                    PulseKeyEnvelopeMetaRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $PulseKeyEnvelopeMetaTable,
                    PulseKeyEnvelopeMetaRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PulseKeyEnvelopeMetaTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PulseKeyEnvelopeMetaTable,
      PulseKeyEnvelopeMetaRow,
      $$PulseKeyEnvelopeMetaTableFilterComposer,
      $$PulseKeyEnvelopeMetaTableOrderingComposer,
      $$PulseKeyEnvelopeMetaTableAnnotationComposer,
      $$PulseKeyEnvelopeMetaTableCreateCompanionBuilder,
      $$PulseKeyEnvelopeMetaTableUpdateCompanionBuilder,
      (
        PulseKeyEnvelopeMetaRow,
        BaseReferences<
          _$AppDatabase,
          $PulseKeyEnvelopeMetaTable,
          PulseKeyEnvelopeMetaRow
        >,
      ),
      PulseKeyEnvelopeMetaRow,
      PrefetchHooks Function()
    >;
typedef $$ReflectionActivityDaysTableCreateCompanionBuilder =
    ReflectionActivityDaysCompanion Function({
      required String activityDate,
      Value<String?> syncedAt,
      Value<int> rowid,
    });
typedef $$ReflectionActivityDaysTableUpdateCompanionBuilder =
    ReflectionActivityDaysCompanion Function({
      Value<String> activityDate,
      Value<String?> syncedAt,
      Value<int> rowid,
    });

class $$ReflectionActivityDaysTableFilterComposer
    extends Composer<_$AppDatabase, $ReflectionActivityDaysTable> {
  $$ReflectionActivityDaysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get activityDate => $composableBuilder(
    column: $table.activityDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReflectionActivityDaysTableOrderingComposer
    extends Composer<_$AppDatabase, $ReflectionActivityDaysTable> {
  $$ReflectionActivityDaysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get activityDate => $composableBuilder(
    column: $table.activityDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get syncedAt => $composableBuilder(
    column: $table.syncedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReflectionActivityDaysTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReflectionActivityDaysTable> {
  $$ReflectionActivityDaysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get activityDate => $composableBuilder(
    column: $table.activityDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get syncedAt =>
      $composableBuilder(column: $table.syncedAt, builder: (column) => column);
}

class $$ReflectionActivityDaysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReflectionActivityDaysTable,
          ReflectionActivityDayRow,
          $$ReflectionActivityDaysTableFilterComposer,
          $$ReflectionActivityDaysTableOrderingComposer,
          $$ReflectionActivityDaysTableAnnotationComposer,
          $$ReflectionActivityDaysTableCreateCompanionBuilder,
          $$ReflectionActivityDaysTableUpdateCompanionBuilder,
          (
            ReflectionActivityDayRow,
            BaseReferences<
              _$AppDatabase,
              $ReflectionActivityDaysTable,
              ReflectionActivityDayRow
            >,
          ),
          ReflectionActivityDayRow,
          PrefetchHooks Function()
        > {
  $$ReflectionActivityDaysTableTableManager(
    _$AppDatabase db,
    $ReflectionActivityDaysTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReflectionActivityDaysTableFilterComposer(
                $db: db,
                $table: table,
              ),
          createOrderingComposer: () =>
              $$ReflectionActivityDaysTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ReflectionActivityDaysTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> activityDate = const Value.absent(),
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReflectionActivityDaysCompanion(
                activityDate: activityDate,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String activityDate,
                Value<String?> syncedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReflectionActivityDaysCompanion.insert(
                activityDate: activityDate,
                syncedAt: syncedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<
                    $ReflectionActivityDaysTable,
                    ReflectionActivityDayRow
                  >(table),
                  BaseReferences<
                    _$AppDatabase,
                    $ReflectionActivityDaysTable,
                    ReflectionActivityDayRow
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReflectionActivityDaysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReflectionActivityDaysTable,
      ReflectionActivityDayRow,
      $$ReflectionActivityDaysTableFilterComposer,
      $$ReflectionActivityDaysTableOrderingComposer,
      $$ReflectionActivityDaysTableAnnotationComposer,
      $$ReflectionActivityDaysTableCreateCompanionBuilder,
      $$ReflectionActivityDaysTableUpdateCompanionBuilder,
      (
        ReflectionActivityDayRow,
        BaseReferences<
          _$AppDatabase,
          $ReflectionActivityDaysTable,
          ReflectionActivityDayRow
        >,
      ),
      ReflectionActivityDayRow,
      PrefetchHooks Function()
    >;
typedef $$HabitGroupsTableCreateCompanionBuilder =
    HabitGroupsCompanion Function({
      required String id,
      required String name,
      required String sharedHabitTitle,
      required String frequency,
      required int weeklyTarget,
      Value<int> maxMembers,
      required String createdAt,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });
typedef $$HabitGroupsTableUpdateCompanionBuilder =
    HabitGroupsCompanion Function({
      Value<String> id,
      Value<String> name,
      Value<String> sharedHabitTitle,
      Value<String> frequency,
      Value<int> weeklyTarget,
      Value<int> maxMembers,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });

final class $$HabitGroupsTableReferences
    extends BaseReferences<_$AppDatabase, $HabitGroupsTable, HabitGroupRow> {
  $$HabitGroupsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$HabitGroupMembersTable, List<HabitGroupMemberRow>>
  _habitGroupMembersRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.habitGroupMembers,
        aliasName: 'habit_groups__id__habit_group_members__group_id',
      );

  $$HabitGroupMembersTableProcessedTableManager get habitGroupMembersRefs {
    final manager = $$HabitGroupMembersTableTableManager(
      $_db,
      $_db.habitGroupMembers,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _habitGroupMembersRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$HabitGroupLinksTable, List<HabitGroupLinkRow>>
  _habitGroupLinksRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.habitGroupLinks,
    aliasName: 'habit_groups__id__habit_group_links__group_id',
  );

  $$HabitGroupLinksTableProcessedTableManager get habitGroupLinksRefs {
    final manager = $$HabitGroupLinksTableTableManager(
      $_db,
      $_db.habitGroupLinks,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _habitGroupLinksRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<
    $HabitGroupCheckinsTable,
    List<HabitGroupCheckInRow>
  >
  _habitGroupCheckinsRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.habitGroupCheckins,
        aliasName: 'habit_groups__id__habit_group_checkins__group_id',
      );

  $$HabitGroupCheckinsTableProcessedTableManager get habitGroupCheckinsRefs {
    final manager = $$HabitGroupCheckinsTableTableManager(
      $_db,
      $_db.habitGroupCheckins,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _habitGroupCheckinsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$HabitGroupInvitesTable, List<HabitGroupInviteRow>>
  _habitGroupInvitesRefsTable(_$AppDatabase db) =>
      MultiTypedResultKey.fromTable(
        db.habitGroupInvites,
        aliasName: 'habit_groups__id__habit_group_invites__group_id',
      );

  $$HabitGroupInvitesTableProcessedTableManager get habitGroupInvitesRefs {
    final manager = $$HabitGroupInvitesTableTableManager(
      $_db,
      $_db.habitGroupInvites,
    ).filter((f) => f.groupId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _habitGroupInvitesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$HabitGroupsTableFilterComposer
    extends Composer<_$AppDatabase, $HabitGroupsTable> {
  $$HabitGroupsTableFilterComposer({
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

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sharedHabitTitle => $composableBuilder(
    column: $table.sharedHabitTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get frequency => $composableBuilder(
    column: $table.frequency,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get weeklyTarget => $composableBuilder(
    column: $table.weeklyTarget,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxMembers => $composableBuilder(
    column: $table.maxMembers,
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

  Expression<bool> habitGroupMembersRefs(
    Expression<bool> Function($$HabitGroupMembersTableFilterComposer f) f,
  ) {
    final $$HabitGroupMembersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitGroupMembers,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupMembersTableFilterComposer(
            $db: $db,
            $table: $db.habitGroupMembers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> habitGroupLinksRefs(
    Expression<bool> Function($$HabitGroupLinksTableFilterComposer f) f,
  ) {
    final $$HabitGroupLinksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitGroupLinks,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupLinksTableFilterComposer(
            $db: $db,
            $table: $db.habitGroupLinks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> habitGroupCheckinsRefs(
    Expression<bool> Function($$HabitGroupCheckinsTableFilterComposer f) f,
  ) {
    final $$HabitGroupCheckinsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitGroupCheckins,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupCheckinsTableFilterComposer(
            $db: $db,
            $table: $db.habitGroupCheckins,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> habitGroupInvitesRefs(
    Expression<bool> Function($$HabitGroupInvitesTableFilterComposer f) f,
  ) {
    final $$HabitGroupInvitesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitGroupInvites,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupInvitesTableFilterComposer(
            $db: $db,
            $table: $db.habitGroupInvites,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$HabitGroupsTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitGroupsTable> {
  $$HabitGroupsTableOrderingComposer({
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

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sharedHabitTitle => $composableBuilder(
    column: $table.sharedHabitTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get frequency => $composableBuilder(
    column: $table.frequency,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get weeklyTarget => $composableBuilder(
    column: $table.weeklyTarget,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxMembers => $composableBuilder(
    column: $table.maxMembers,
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

class $$HabitGroupsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitGroupsTable> {
  $$HabitGroupsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get sharedHabitTitle => $composableBuilder(
    column: $table.sharedHabitTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get frequency =>
      $composableBuilder(column: $table.frequency, builder: (column) => column);

  GeneratedColumn<int> get weeklyTarget => $composableBuilder(
    column: $table.weeklyTarget,
    builder: (column) => column,
  );

  GeneratedColumn<int> get maxMembers => $composableBuilder(
    column: $table.maxMembers,
    builder: (column) => column,
  );

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  Expression<T> habitGroupMembersRefs<T extends Object>(
    Expression<T> Function($$HabitGroupMembersTableAnnotationComposer a) f,
  ) {
    final $$HabitGroupMembersTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.habitGroupMembers,
          getReferencedColumn: (t) => t.groupId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$HabitGroupMembersTableAnnotationComposer(
                $db: $db,
                $table: $db.habitGroupMembers,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> habitGroupLinksRefs<T extends Object>(
    Expression<T> Function($$HabitGroupLinksTableAnnotationComposer a) f,
  ) {
    final $$HabitGroupLinksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.habitGroupLinks,
      getReferencedColumn: (t) => t.groupId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupLinksTableAnnotationComposer(
            $db: $db,
            $table: $db.habitGroupLinks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> habitGroupCheckinsRefs<T extends Object>(
    Expression<T> Function($$HabitGroupCheckinsTableAnnotationComposer a) f,
  ) {
    final $$HabitGroupCheckinsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.habitGroupCheckins,
          getReferencedColumn: (t) => t.groupId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$HabitGroupCheckinsTableAnnotationComposer(
                $db: $db,
                $table: $db.habitGroupCheckins,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }

  Expression<T> habitGroupInvitesRefs<T extends Object>(
    Expression<T> Function($$HabitGroupInvitesTableAnnotationComposer a) f,
  ) {
    final $$HabitGroupInvitesTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.id,
          referencedTable: $db.habitGroupInvites,
          getReferencedColumn: (t) => t.groupId,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$HabitGroupInvitesTableAnnotationComposer(
                $db: $db,
                $table: $db.habitGroupInvites,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return f(composer);
  }
}

class $$HabitGroupsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitGroupsTable,
          HabitGroupRow,
          $$HabitGroupsTableFilterComposer,
          $$HabitGroupsTableOrderingComposer,
          $$HabitGroupsTableAnnotationComposer,
          $$HabitGroupsTableCreateCompanionBuilder,
          $$HabitGroupsTableUpdateCompanionBuilder,
          (HabitGroupRow, $$HabitGroupsTableReferences),
          HabitGroupRow,
          PrefetchHooks Function({
            bool habitGroupMembersRefs,
            bool habitGroupLinksRefs,
            bool habitGroupCheckinsRefs,
            bool habitGroupInvitesRefs,
          })
        > {
  $$HabitGroupsTableTableManager(_$AppDatabase db, $HabitGroupsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitGroupsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitGroupsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitGroupsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> sharedHabitTitle = const Value.absent(),
                Value<String> frequency = const Value.absent(),
                Value<int> weeklyTarget = const Value.absent(),
                Value<int> maxMembers = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupsCompanion(
                id: id,
                name: name,
                sharedHabitTitle: sharedHabitTitle,
                frequency: frequency,
                weeklyTarget: weeklyTarget,
                maxMembers: maxMembers,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String name,
                required String sharedHabitTitle,
                required String frequency,
                required int weeklyTarget,
                Value<int> maxMembers = const Value.absent(),
                required String createdAt,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupsCompanion.insert(
                id: id,
                name: name,
                sharedHabitTitle: sharedHabitTitle,
                frequency: frequency,
                weeklyTarget: weeklyTarget,
                maxMembers: maxMembers,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitGroupsTable, HabitGroupRow>(table),
                  $$HabitGroupsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                habitGroupMembersRefs = false,
                habitGroupLinksRefs = false,
                habitGroupCheckinsRefs = false,
                habitGroupInvitesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (habitGroupMembersRefs) db.habitGroupMembers,
                    if (habitGroupLinksRefs) db.habitGroupLinks,
                    if (habitGroupCheckinsRefs) db.habitGroupCheckins,
                    if (habitGroupInvitesRefs) db.habitGroupInvites,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (habitGroupMembersRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitGroupRow,
                          $HabitGroupsTable,
                          HabitGroupMemberRow,
                          $HabitGroupMembersTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitGroupsTableReferences
                              ._habitGroupMembersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitGroupsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitGroupMembersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                      if (habitGroupLinksRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitGroupRow,
                          $HabitGroupsTable,
                          HabitGroupLinkRow,
                          $HabitGroupLinksTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitGroupsTableReferences
                              ._habitGroupLinksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitGroupsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitGroupLinksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                      if (habitGroupCheckinsRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitGroupRow,
                          $HabitGroupsTable,
                          HabitGroupCheckInRow,
                          $HabitGroupCheckinsTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitGroupsTableReferences
                              ._habitGroupCheckinsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitGroupsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitGroupCheckinsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                      if (habitGroupInvitesRefs)
                        await $_getPrefetchedDataByColumns<
                          HabitGroupRow,
                          $HabitGroupsTable,
                          HabitGroupInviteRow,
                          $HabitGroupInvitesTable
                        >(
                          currentTable: table,
                          referencedTable: $$HabitGroupsTableReferences
                              ._habitGroupInvitesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$HabitGroupsTableReferences(
                                db,
                                table,
                                p0,
                              ).habitGroupInvitesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'group_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$HabitGroupsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitGroupsTable,
      HabitGroupRow,
      $$HabitGroupsTableFilterComposer,
      $$HabitGroupsTableOrderingComposer,
      $$HabitGroupsTableAnnotationComposer,
      $$HabitGroupsTableCreateCompanionBuilder,
      $$HabitGroupsTableUpdateCompanionBuilder,
      (HabitGroupRow, $$HabitGroupsTableReferences),
      HabitGroupRow,
      PrefetchHooks Function({
        bool habitGroupMembersRefs,
        bool habitGroupLinksRefs,
        bool habitGroupCheckinsRefs,
        bool habitGroupInvitesRefs,
      })
    >;
typedef $$HabitGroupMembersTableCreateCompanionBuilder =
    HabitGroupMembersCompanion Function({
      required String id,
      required String groupId,
      required String userId,
      required String displayHandle,
      required String role,
      required String joinedAt,
      required String joinedDate,
      Value<String?> leftAt,
      Value<String?> leftDate,
      Value<int> rowid,
    });
typedef $$HabitGroupMembersTableUpdateCompanionBuilder =
    HabitGroupMembersCompanion Function({
      Value<String> id,
      Value<String> groupId,
      Value<String> userId,
      Value<String> displayHandle,
      Value<String> role,
      Value<String> joinedAt,
      Value<String> joinedDate,
      Value<String?> leftAt,
      Value<String?> leftDate,
      Value<int> rowid,
    });

final class $$HabitGroupMembersTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $HabitGroupMembersTable,
          HabitGroupMemberRow
        > {
  $$HabitGroupMembersTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $HabitGroupsTable _groupIdTable(_$AppDatabase db) => db.habitGroups
      .createAlias('habit_group_members__group_id__habit_groups__id');

  $$HabitGroupsTableProcessedTableManager get groupId {
    final $_column = $_itemColumn<String>('group_id')!;

    final manager = $$HabitGroupsTableTableManager(
      $_db,
      $_db.habitGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitGroupMembersTableFilterComposer
    extends Composer<_$AppDatabase, $HabitGroupMembersTable> {
  $$HabitGroupMembersTableFilterComposer({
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

  ColumnFilters<String> get displayHandle => $composableBuilder(
    column: $table.displayHandle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get joinedAt => $composableBuilder(
    column: $table.joinedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get joinedDate => $composableBuilder(
    column: $table.joinedDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get leftAt => $composableBuilder(
    column: $table.leftAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get leftDate => $composableBuilder(
    column: $table.leftDate,
    builder: (column) => ColumnFilters(column),
  );

  $$HabitGroupsTableFilterComposer get groupId {
    final $$HabitGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableFilterComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupMembersTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitGroupMembersTable> {
  $$HabitGroupMembersTableOrderingComposer({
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

  ColumnOrderings<String> get displayHandle => $composableBuilder(
    column: $table.displayHandle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get role => $composableBuilder(
    column: $table.role,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get joinedAt => $composableBuilder(
    column: $table.joinedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get joinedDate => $composableBuilder(
    column: $table.joinedDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get leftAt => $composableBuilder(
    column: $table.leftAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get leftDate => $composableBuilder(
    column: $table.leftDate,
    builder: (column) => ColumnOrderings(column),
  );

  $$HabitGroupsTableOrderingComposer get groupId {
    final $$HabitGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupMembersTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitGroupMembersTable> {
  $$HabitGroupMembersTableAnnotationComposer({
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

  GeneratedColumn<String> get displayHandle => $composableBuilder(
    column: $table.displayHandle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get role =>
      $composableBuilder(column: $table.role, builder: (column) => column);

  GeneratedColumn<String> get joinedAt =>
      $composableBuilder(column: $table.joinedAt, builder: (column) => column);

  GeneratedColumn<String> get joinedDate => $composableBuilder(
    column: $table.joinedDate,
    builder: (column) => column,
  );

  GeneratedColumn<String> get leftAt =>
      $composableBuilder(column: $table.leftAt, builder: (column) => column);

  GeneratedColumn<String> get leftDate =>
      $composableBuilder(column: $table.leftDate, builder: (column) => column);

  $$HabitGroupsTableAnnotationComposer get groupId {
    final $$HabitGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupMembersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitGroupMembersTable,
          HabitGroupMemberRow,
          $$HabitGroupMembersTableFilterComposer,
          $$HabitGroupMembersTableOrderingComposer,
          $$HabitGroupMembersTableAnnotationComposer,
          $$HabitGroupMembersTableCreateCompanionBuilder,
          $$HabitGroupMembersTableUpdateCompanionBuilder,
          (HabitGroupMemberRow, $$HabitGroupMembersTableReferences),
          HabitGroupMemberRow,
          PrefetchHooks Function({bool groupId})
        > {
  $$HabitGroupMembersTableTableManager(
    _$AppDatabase db,
    $HabitGroupMembersTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitGroupMembersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitGroupMembersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitGroupMembersTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> groupId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> displayHandle = const Value.absent(),
                Value<String> role = const Value.absent(),
                Value<String> joinedAt = const Value.absent(),
                Value<String> joinedDate = const Value.absent(),
                Value<String?> leftAt = const Value.absent(),
                Value<String?> leftDate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupMembersCompanion(
                id: id,
                groupId: groupId,
                userId: userId,
                displayHandle: displayHandle,
                role: role,
                joinedAt: joinedAt,
                joinedDate: joinedDate,
                leftAt: leftAt,
                leftDate: leftDate,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String groupId,
                required String userId,
                required String displayHandle,
                required String role,
                required String joinedAt,
                required String joinedDate,
                Value<String?> leftAt = const Value.absent(),
                Value<String?> leftDate = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupMembersCompanion.insert(
                id: id,
                groupId: groupId,
                userId: userId,
                displayHandle: displayHandle,
                role: role,
                joinedAt: joinedAt,
                joinedDate: joinedDate,
                leftAt: leftAt,
                leftDate: leftDate,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitGroupMembersTable, HabitGroupMemberRow>(
                    table,
                  ),
                  $$HabitGroupMembersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({groupId = false}) {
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
                    if (groupId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.groupId,
                        referencedTable: $$HabitGroupMembersTableReferences
                            ._groupIdTable(db),
                        referencedColumn: $$HabitGroupMembersTableReferences
                            ._groupIdTable(db)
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

typedef $$HabitGroupMembersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitGroupMembersTable,
      HabitGroupMemberRow,
      $$HabitGroupMembersTableFilterComposer,
      $$HabitGroupMembersTableOrderingComposer,
      $$HabitGroupMembersTableAnnotationComposer,
      $$HabitGroupMembersTableCreateCompanionBuilder,
      $$HabitGroupMembersTableUpdateCompanionBuilder,
      (HabitGroupMemberRow, $$HabitGroupMembersTableReferences),
      HabitGroupMemberRow,
      PrefetchHooks Function({bool groupId})
    >;
typedef $$HabitGroupLinksTableCreateCompanionBuilder =
    HabitGroupLinksCompanion Function({
      required String groupId,
      required String userId,
      required String habitId,
      required String createdAt,
      required String updatedAt,
      Value<int> rowid,
    });
typedef $$HabitGroupLinksTableUpdateCompanionBuilder =
    HabitGroupLinksCompanion Function({
      Value<String> groupId,
      Value<String> userId,
      Value<String> habitId,
      Value<String> createdAt,
      Value<String> updatedAt,
      Value<int> rowid,
    });

final class $$HabitGroupLinksTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $HabitGroupLinksTable,
          HabitGroupLinkRow
        > {
  $$HabitGroupLinksTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $HabitGroupsTable _groupIdTable(_$AppDatabase db) => db.habitGroups
      .createAlias('habit_group_links__group_id__habit_groups__id');

  $$HabitGroupsTableProcessedTableManager get groupId {
    final $_column = $_itemColumn<String>('group_id')!;

    final manager = $$HabitGroupsTableTableManager(
      $_db,
      $_db.habitGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitGroupLinksTableFilterComposer
    extends Composer<_$AppDatabase, $HabitGroupLinksTable> {
  $$HabitGroupLinksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get habitId => $composableBuilder(
    column: $table.habitId,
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

  $$HabitGroupsTableFilterComposer get groupId {
    final $$HabitGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableFilterComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupLinksTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitGroupLinksTable> {
  $$HabitGroupLinksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get habitId => $composableBuilder(
    column: $table.habitId,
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

  $$HabitGroupsTableOrderingComposer get groupId {
    final $$HabitGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupLinksTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitGroupLinksTable> {
  $$HabitGroupLinksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get habitId =>
      $composableBuilder(column: $table.habitId, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$HabitGroupsTableAnnotationComposer get groupId {
    final $$HabitGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupLinksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitGroupLinksTable,
          HabitGroupLinkRow,
          $$HabitGroupLinksTableFilterComposer,
          $$HabitGroupLinksTableOrderingComposer,
          $$HabitGroupLinksTableAnnotationComposer,
          $$HabitGroupLinksTableCreateCompanionBuilder,
          $$HabitGroupLinksTableUpdateCompanionBuilder,
          (HabitGroupLinkRow, $$HabitGroupLinksTableReferences),
          HabitGroupLinkRow,
          PrefetchHooks Function({bool groupId})
        > {
  $$HabitGroupLinksTableTableManager(
    _$AppDatabase db,
    $HabitGroupLinksTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitGroupLinksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitGroupLinksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitGroupLinksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> groupId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> habitId = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupLinksCompanion(
                groupId: groupId,
                userId: userId,
                habitId: habitId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String groupId,
                required String userId,
                required String habitId,
                required String createdAt,
                required String updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupLinksCompanion.insert(
                groupId: groupId,
                userId: userId,
                habitId: habitId,
                createdAt: createdAt,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitGroupLinksTable, HabitGroupLinkRow>(table),
                  $$HabitGroupLinksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({groupId = false}) {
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
                    if (groupId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.groupId,
                        referencedTable: $$HabitGroupLinksTableReferences
                            ._groupIdTable(db),
                        referencedColumn: $$HabitGroupLinksTableReferences
                            ._groupIdTable(db)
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

typedef $$HabitGroupLinksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitGroupLinksTable,
      HabitGroupLinkRow,
      $$HabitGroupLinksTableFilterComposer,
      $$HabitGroupLinksTableOrderingComposer,
      $$HabitGroupLinksTableAnnotationComposer,
      $$HabitGroupLinksTableCreateCompanionBuilder,
      $$HabitGroupLinksTableUpdateCompanionBuilder,
      (HabitGroupLinkRow, $$HabitGroupLinksTableReferences),
      HabitGroupLinkRow,
      PrefetchHooks Function({bool groupId})
    >;
typedef $$HabitGroupCheckinsTableCreateCompanionBuilder =
    HabitGroupCheckinsCompanion Function({
      required String groupId,
      required String userId,
      required String localDate,
      required String updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });
typedef $$HabitGroupCheckinsTableUpdateCompanionBuilder =
    HabitGroupCheckinsCompanion Function({
      Value<String> groupId,
      Value<String> userId,
      Value<String> localDate,
      Value<String> updatedAt,
      Value<String?> deletedAt,
      Value<int> rowid,
    });

final class $$HabitGroupCheckinsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $HabitGroupCheckinsTable,
          HabitGroupCheckInRow
        > {
  $$HabitGroupCheckinsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $HabitGroupsTable _groupIdTable(_$AppDatabase db) => db.habitGroups
      .createAlias('habit_group_checkins__group_id__habit_groups__id');

  $$HabitGroupsTableProcessedTableManager get groupId {
    final $_column = $_itemColumn<String>('group_id')!;

    final manager = $$HabitGroupsTableTableManager(
      $_db,
      $_db.habitGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitGroupCheckinsTableFilterComposer
    extends Composer<_$AppDatabase, $HabitGroupCheckinsTable> {
  $$HabitGroupCheckinsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get localDate => $composableBuilder(
    column: $table.localDate,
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

  $$HabitGroupsTableFilterComposer get groupId {
    final $$HabitGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableFilterComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupCheckinsTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitGroupCheckinsTable> {
  $$HabitGroupCheckinsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get userId => $composableBuilder(
    column: $table.userId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get localDate => $composableBuilder(
    column: $table.localDate,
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

  $$HabitGroupsTableOrderingComposer get groupId {
    final $$HabitGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupCheckinsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitGroupCheckinsTable> {
  $$HabitGroupCheckinsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get userId =>
      $composableBuilder(column: $table.userId, builder: (column) => column);

  GeneratedColumn<String> get localDate =>
      $composableBuilder(column: $table.localDate, builder: (column) => column);

  GeneratedColumn<String> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  $$HabitGroupsTableAnnotationComposer get groupId {
    final $$HabitGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupCheckinsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitGroupCheckinsTable,
          HabitGroupCheckInRow,
          $$HabitGroupCheckinsTableFilterComposer,
          $$HabitGroupCheckinsTableOrderingComposer,
          $$HabitGroupCheckinsTableAnnotationComposer,
          $$HabitGroupCheckinsTableCreateCompanionBuilder,
          $$HabitGroupCheckinsTableUpdateCompanionBuilder,
          (HabitGroupCheckInRow, $$HabitGroupCheckinsTableReferences),
          HabitGroupCheckInRow,
          PrefetchHooks Function({bool groupId})
        > {
  $$HabitGroupCheckinsTableTableManager(
    _$AppDatabase db,
    $HabitGroupCheckinsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitGroupCheckinsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitGroupCheckinsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitGroupCheckinsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> groupId = const Value.absent(),
                Value<String> userId = const Value.absent(),
                Value<String> localDate = const Value.absent(),
                Value<String> updatedAt = const Value.absent(),
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupCheckinsCompanion(
                groupId: groupId,
                userId: userId,
                localDate: localDate,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String groupId,
                required String userId,
                required String localDate,
                required String updatedAt,
                Value<String?> deletedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupCheckinsCompanion.insert(
                groupId: groupId,
                userId: userId,
                localDate: localDate,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitGroupCheckinsTable, HabitGroupCheckInRow>(
                    table,
                  ),
                  $$HabitGroupCheckinsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({groupId = false}) {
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
                    if (groupId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.groupId,
                        referencedTable: $$HabitGroupCheckinsTableReferences
                            ._groupIdTable(db),
                        referencedColumn: $$HabitGroupCheckinsTableReferences
                            ._groupIdTable(db)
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

typedef $$HabitGroupCheckinsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitGroupCheckinsTable,
      HabitGroupCheckInRow,
      $$HabitGroupCheckinsTableFilterComposer,
      $$HabitGroupCheckinsTableOrderingComposer,
      $$HabitGroupCheckinsTableAnnotationComposer,
      $$HabitGroupCheckinsTableCreateCompanionBuilder,
      $$HabitGroupCheckinsTableUpdateCompanionBuilder,
      (HabitGroupCheckInRow, $$HabitGroupCheckinsTableReferences),
      HabitGroupCheckInRow,
      PrefetchHooks Function({bool groupId})
    >;
typedef $$HabitGroupInvitesTableCreateCompanionBuilder =
    HabitGroupInvitesCompanion Function({
      required String code,
      required String groupId,
      required String createdBy,
      required String expiresAt,
      Value<String?> revokedAt,
      required String createdAt,
      Value<int> rowid,
    });
typedef $$HabitGroupInvitesTableUpdateCompanionBuilder =
    HabitGroupInvitesCompanion Function({
      Value<String> code,
      Value<String> groupId,
      Value<String> createdBy,
      Value<String> expiresAt,
      Value<String?> revokedAt,
      Value<String> createdAt,
      Value<int> rowid,
    });

final class $$HabitGroupInvitesTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $HabitGroupInvitesTable,
          HabitGroupInviteRow
        > {
  $$HabitGroupInvitesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $HabitGroupsTable _groupIdTable(_$AppDatabase db) => db.habitGroups
      .createAlias('habit_group_invites__group_id__habit_groups__id');

  $$HabitGroupsTableProcessedTableManager get groupId {
    final $_column = $_itemColumn<String>('group_id')!;

    final manager = $$HabitGroupsTableTableManager(
      $_db,
      $_db.habitGroups,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_groupIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$HabitGroupInvitesTableFilterComposer
    extends Composer<_$AppDatabase, $HabitGroupInvitesTable> {
  $$HabitGroupInvitesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get revokedAt => $composableBuilder(
    column: $table.revokedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  $$HabitGroupsTableFilterComposer get groupId {
    final $$HabitGroupsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableFilterComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupInvitesTableOrderingComposer
    extends Composer<_$AppDatabase, $HabitGroupInvitesTable> {
  $$HabitGroupInvitesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdBy => $composableBuilder(
    column: $table.createdBy,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get expiresAt => $composableBuilder(
    column: $table.expiresAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get revokedAt => $composableBuilder(
    column: $table.revokedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$HabitGroupsTableOrderingComposer get groupId {
    final $$HabitGroupsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableOrderingComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupInvitesTableAnnotationComposer
    extends Composer<_$AppDatabase, $HabitGroupInvitesTable> {
  $$HabitGroupInvitesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get createdBy =>
      $composableBuilder(column: $table.createdBy, builder: (column) => column);

  GeneratedColumn<String> get expiresAt =>
      $composableBuilder(column: $table.expiresAt, builder: (column) => column);

  GeneratedColumn<String> get revokedAt =>
      $composableBuilder(column: $table.revokedAt, builder: (column) => column);

  GeneratedColumn<String> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  $$HabitGroupsTableAnnotationComposer get groupId {
    final $$HabitGroupsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.groupId,
      referencedTable: $db.habitGroups,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$HabitGroupsTableAnnotationComposer(
            $db: $db,
            $table: $db.habitGroups,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$HabitGroupInvitesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HabitGroupInvitesTable,
          HabitGroupInviteRow,
          $$HabitGroupInvitesTableFilterComposer,
          $$HabitGroupInvitesTableOrderingComposer,
          $$HabitGroupInvitesTableAnnotationComposer,
          $$HabitGroupInvitesTableCreateCompanionBuilder,
          $$HabitGroupInvitesTableUpdateCompanionBuilder,
          (HabitGroupInviteRow, $$HabitGroupInvitesTableReferences),
          HabitGroupInviteRow,
          PrefetchHooks Function({bool groupId})
        > {
  $$HabitGroupInvitesTableTableManager(
    _$AppDatabase db,
    $HabitGroupInvitesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HabitGroupInvitesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HabitGroupInvitesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HabitGroupInvitesTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> code = const Value.absent(),
                Value<String> groupId = const Value.absent(),
                Value<String> createdBy = const Value.absent(),
                Value<String> expiresAt = const Value.absent(),
                Value<String?> revokedAt = const Value.absent(),
                Value<String> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupInvitesCompanion(
                code: code,
                groupId: groupId,
                createdBy: createdBy,
                expiresAt: expiresAt,
                revokedAt: revokedAt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String code,
                required String groupId,
                required String createdBy,
                required String expiresAt,
                Value<String?> revokedAt = const Value.absent(),
                required String createdAt,
                Value<int> rowid = const Value.absent(),
              }) => HabitGroupInvitesCompanion.insert(
                code: code,
                groupId: groupId,
                createdBy: createdBy,
                expiresAt: expiresAt,
                revokedAt: revokedAt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$HabitGroupInvitesTable, HabitGroupInviteRow>(
                    table,
                  ),
                  $$HabitGroupInvitesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({groupId = false}) {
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
                    if (groupId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.groupId,
                        referencedTable: $$HabitGroupInvitesTableReferences
                            ._groupIdTable(db),
                        referencedColumn: $$HabitGroupInvitesTableReferences
                            ._groupIdTable(db)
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

typedef $$HabitGroupInvitesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HabitGroupInvitesTable,
      HabitGroupInviteRow,
      $$HabitGroupInvitesTableFilterComposer,
      $$HabitGroupInvitesTableOrderingComposer,
      $$HabitGroupInvitesTableAnnotationComposer,
      $$HabitGroupInvitesTableCreateCompanionBuilder,
      $$HabitGroupInvitesTableUpdateCompanionBuilder,
      (HabitGroupInviteRow, $$HabitGroupInvitesTableReferences),
      HabitGroupInviteRow,
      PrefetchHooks Function({bool groupId})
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
  $$PulseQuestionsTableTableManager get pulseQuestions =>
      $$PulseQuestionsTableTableManager(_db, _db.pulseQuestions);
  $$PulseTopicsTableTableManager get pulseTopics =>
      $$PulseTopicsTableTableManager(_db, _db.pulseTopics);
  $$PulseWritingsTableTableManager get pulseWritings =>
      $$PulseWritingsTableTableManager(_db, _db.pulseWritings);
  $$PulseDraftsTableTableManager get pulseDrafts =>
      $$PulseDraftsTableTableManager(_db, _db.pulseDrafts);
  $$PulseKeyEnvelopeMetaTableTableManager get pulseKeyEnvelopeMeta =>
      $$PulseKeyEnvelopeMetaTableTableManager(_db, _db.pulseKeyEnvelopeMeta);
  $$ReflectionActivityDaysTableTableManager get reflectionActivityDays =>
      $$ReflectionActivityDaysTableTableManager(
        _db,
        _db.reflectionActivityDays,
      );
  $$HabitGroupsTableTableManager get habitGroups =>
      $$HabitGroupsTableTableManager(_db, _db.habitGroups);
  $$HabitGroupMembersTableTableManager get habitGroupMembers =>
      $$HabitGroupMembersTableTableManager(_db, _db.habitGroupMembers);
  $$HabitGroupLinksTableTableManager get habitGroupLinks =>
      $$HabitGroupLinksTableTableManager(_db, _db.habitGroupLinks);
  $$HabitGroupCheckinsTableTableManager get habitGroupCheckins =>
      $$HabitGroupCheckinsTableTableManager(_db, _db.habitGroupCheckins);
  $$HabitGroupInvitesTableTableManager get habitGroupInvites =>
      $$HabitGroupInvitesTableTableManager(_db, _db.habitGroupInvites);
}
