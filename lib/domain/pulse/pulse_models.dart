import 'dart:convert';
import 'dart:typed_data';

/// Canonical machine-readable error codes for Social Pulse RPCs, Edge
/// Functions, and local validation.
abstract final class PulseErrorCode {
  static const String weeklyQuotaExceeded = 'weekly_quota_exceeded';
  static const String invalidWeekKey = 'invalid_week_key';
  static const String invalidPayload = 'invalid_payload';
  static const String writingNotFound = 'writing_not_found';
  static const String staleRevision = 'stale_revision';
  static const String rateLimited = 'rate_limited';
  static const String submissionRejected = 'submission_rejected';

  /// Complete set of frozen Social Pulse machine error codes.
  static const Set<String> all = <String>{
    weeklyQuotaExceeded,
    invalidWeekKey,
    invalidPayload,
    writingNotFound,
    staleRevision,
    rateLimited,
    submissionRejected,
  };
}

/// Entity types reserved in `sync_outbox` for the dedicated `pulse_push` RPC
/// pipeline (ADR 013).
///
/// Slice 2 `OutboxStore` / `sync_push` MUST skip these rows and never send,
/// back off, or dead-letter them.
abstract final class PulseOutboxEntityType {
  static const String writingUpsert = 'pulse_writing_upsert';
  static const String writingDelete = 'pulse_writing_delete';

  static const Set<String> all = <String>{writingUpsert, writingDelete};
}

/// Typed exception for Social Pulse domain validation and wire errors.
class PulseException implements Exception {
  final String code;
  final String message;

  const PulseException(this.code, this.message);

  @override
  String toString() => 'PulseException($code: $message)';
}

/// Editorial question family in the Social Pulse catalog.
enum PulseQuestionFamily {
  selfReflection('self_reflection'),
  societal('societal');

  const PulseQuestionFamily(this.wireValue);

  final String wireValue;

  static PulseQuestionFamily parse(String value) {
    for (final family in values) {
      if (family.wireValue == value) {
        return family;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse question family: "$value".',
    );
  }
}

/// Local persistence/sync lifecycle state for a `pulse_writings` row.
enum PulseSyncState {
  localOnly('local_only'),
  pending('pending'),
  synced('synced'),
  error('error');

  const PulseSyncState(this.wireValue);

  final String wireValue;

  static PulseSyncState parse(String value) {
    for (final state in values) {
      if (state.wireValue == value) {
        return state;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse sync state: "$value".',
    );
  }
}

/// Safety classification result returned by `classify-pulse-writing`.
enum PulseSafetyStatus {
  ok('ok'),
  crisisSupport('crisis_support');

  const PulseSafetyStatus(this.wireValue);

  final String wireValue;

  static PulseSafetyStatus parse(String value) {
    for (final status in values) {
      if (status.wireValue == value) {
        return status;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse safety status: "$value".',
    );
  }
}

/// Canonical AES-256-GCM associated data (AAD) encoder for `pulse_writings`
/// ciphertext per ADR 012.
///
/// Strictly binds `writing_id || cipher_version` and **excludes `author_id`**
/// so cloud bind and Claim Account identity changes do not invalidate existing
/// ciphertext.
///
/// Canonical UTF-8 format: `"<writing_id>|<cipher_version>"` where
/// `writing_id` is non-empty and does not contain `|`, and `cipher_version` is
/// a positive integer (`>= 1`).
abstract final class PulseAad {
  static final _hexChars = '0123456789abcdef';

  /// Returns the canonical UTF-8 AAD string `"<writing_id>|<cipher_version>"`.
  static String encodeString({
    required String writingId,
    required int cipherVersion,
  }) {
    if (writingId.isEmpty || writingId.contains('|')) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid writing_id for Pulse AAD encoding.',
      );
    }
    if (cipherVersion < 1) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid cipher_version for Pulse AAD encoding: $cipherVersion.',
      );
    }
    return '$writingId|$cipherVersion';
  }

  /// Returns the canonical UTF-8 AAD bytes.
  static Uint8List encode({
    required String writingId,
    required int cipherVersion,
  }) {
    return Uint8List.fromList(
      utf8.encode(
        encodeString(writingId: writingId, cipherVersion: cipherVersion),
      ),
    );
  }

  /// Returns the canonical AAD encoded as unpadded base64url.
  static String encodeBase64Url({
    required String writingId,
    required int cipherVersion,
  }) {
    final bytes = encode(writingId: writingId, cipherVersion: cipherVersion);
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  /// Returns the canonical AAD encoded as lowercase hex.
  static String encodeHex({
    required String writingId,
    required int cipherVersion,
  }) {
    final bytes = encode(writingId: writingId, cipherVersion: cipherVersion);
    final buffer = StringBuffer();
    for (final byte in bytes) {
      buffer
        ..write(_hexChars[(byte >> 4) & 0x0f])
        ..write(_hexChars[byte & 0x0f]);
    }
    return buffer.toString();
  }
}

/// Editorial prompt from the server-managed `pulse_questions` catalog.
final class PulseQuestion {
  final String id;
  final String prompt;
  final PulseQuestionFamily family;
  final String? defaultTopicId;
  final String locale;
  final bool active;
  final int sortOrder;
  final int version;
  final DateTime syncedAt;

  const PulseQuestion({
    required this.id,
    required this.prompt,
    required this.family,
    this.defaultTopicId,
    this.locale = 'en',
    required this.active,
    required this.sortOrder,
    required this.version,
    required this.syncedAt,
  });

  factory PulseQuestion.fromJson(Map<String, Object?> json) {
    final syncedRaw = json['synced_at'];
    final syncedAt = syncedRaw is String ? DateTime.tryParse(syncedRaw) : null;
    final defaultTopicId = json['default_topic_id'];
    final locale = json['locale'];
    final activeRaw = json['active'];
    final validActive =
        activeRaw is bool || (activeRaw is int && (activeRaw == 0 || activeRaw == 1));
    if (json['id'] is! String ||
        json['prompt'] is! String ||
        json['family'] is! String ||
        defaultTopicId is! String? ||
        locale is! String? ||
        !validActive ||
        json['sort_order'] is! int ||
        json['version'] is! int ||
        syncedAt == null ||
        !syncedAt.isUtc) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid PulseQuestion JSON.',
      );
    }
    final active = activeRaw is bool ? activeRaw : activeRaw != 0;
    return PulseQuestion(
      id: json['id'] as String,
      prompt: json['prompt'] as String,
      family: PulseQuestionFamily.parse(json['family'] as String),
      defaultTopicId: defaultTopicId,
      locale: locale ?? 'en',
      active: active,
      sortOrder: json['sort_order'] as int,
      version: json['version'] as int,
      syncedAt: syncedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'prompt': prompt,
    'family': family.wireValue,
    'default_topic_id': defaultTopicId,
    'locale': locale,
    'active': active,
    'sort_order': sortOrder,
    'version': version,
    'synced_at': syncedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseQuestion &&
          other.id == id &&
          other.prompt == prompt &&
          other.family == family &&
          other.defaultTopicId == defaultTopicId &&
          other.locale == locale &&
          other.active == active &&
          other.sortOrder == sortOrder &&
          other.version == version &&
          other.syncedAt == syncedAt);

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
}

/// Editorial topic from the versioned `pulse_topics` taxonomy (ADR 010).
final class PulseTopic {
  final String id;
  final String label;
  final String? description;
  final bool active;
  final String? aliasOf;
  final int version;
  final DateTime syncedAt;

  const PulseTopic({
    required this.id,
    required this.label,
    this.description,
    required this.active,
    this.aliasOf,
    required this.version,
    required this.syncedAt,
  });

  factory PulseTopic.fromJson(Map<String, Object?> json) {
    final syncedRaw = json['synced_at'];
    final syncedAt = syncedRaw is String ? DateTime.tryParse(syncedRaw) : null;
    final description = json['description'];
    final aliasOf = json['alias_of'];
    final activeRaw = json['active'];
    final validActive =
        activeRaw is bool || (activeRaw is int && (activeRaw == 0 || activeRaw == 1));
    if (json['id'] is! String ||
        json['label'] is! String ||
        description is! String? ||
        aliasOf is! String? ||
        !validActive ||
        json['version'] is! int ||
        syncedAt == null ||
        !syncedAt.isUtc) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid PulseTopic JSON.',
      );
    }
    final active = activeRaw is bool ? activeRaw : activeRaw != 0;
    return PulseTopic(
      id: json['id'] as String,
      label: json['label'] as String,
      description: description,
      active: active,
      aliasOf: aliasOf,
      version: json['version'] as int,
      syncedAt: syncedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'label': label,
    'description': description,
    'active': active,
    'alias_of': aliasOf,
    'version': version,
    'synced_at': syncedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseTopic &&
          other.id == id &&
          other.label == label &&
          other.description == description &&
          other.active == active &&
          other.aliasOf == aliasOf &&
          other.version == version &&
          other.syncedAt == syncedAt);

  @override
  int get hashCode =>
      Object.hash(id, label, description, active, aliasOf, version, syncedAt);
}

/// Non-plaintext metadata for a `pulse_writings` row used by quota evaluation
/// and sync state tracking.
final class PulseWritingMetadata {
  final String id;
  final String authorId;
  final String? questionId;
  final List<String> topicIds;
  final String weekKey;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final PulseSyncState syncState;
  final int revision;
  final int? classifiedRevision;
  final int cipherVersion;

  const PulseWritingMetadata({
    required this.id,
    required this.authorId,
    this.questionId,
    this.topicIds = const <String>[],
    required this.weekKey,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.syncState,
    this.revision = 0,
    this.classifiedRevision,
    this.cipherVersion = 1,
  });

  /// Whether this writing has been soft-deleted.
  bool get isDeleted => deletedAt != null;

  /// Whether this writing is currently active (not soft-deleted).
  bool get isActive => deletedAt == null;
}

/// Private crisis helpline resource returned when
/// `safety_status == "crisis_support"`.
final class PulseHelplineResource {
  final String country;
  final String name;
  final String contact;
  final String? url;

  const PulseHelplineResource({
    required this.country,
    required this.name,
    required this.contact,
    this.url,
  });

  factory PulseHelplineResource.fromJson(Map<String, Object?> json) {
    final country = json['country'];
    final name = json['name'];
    final contact = json['contact'];
    final url = json['url'];
    if (country is! String ||
        name is! String ||
        contact is! String ||
        (url != null && url is! String)) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid PulseHelplineResource JSON.',
      );
    }
    return PulseHelplineResource(
      country: country,
      name: name,
      contact: contact,
      url: url as String?,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'country': country,
    'name': name,
    'contact': contact,
    if (url != null) 'url': url,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHelplineResource &&
          other.country == country &&
          other.name == name &&
          other.contact == contact &&
          other.url == url);

  @override
  int get hashCode => Object.hash(country, name, contact, url);
}

/// Result returned by `POST /functions/v1/classify-pulse-writing`.
///
/// Never contains or echoes writing plaintext.
final class PulseClassificationResult {
  final String writingId;
  final int revision;
  final List<String> topicIds;
  final double confidence;
  final PulseSafetyStatus safetyStatus;
  final List<PulseHelplineResource> helplines;
  final DateTime classifiedAt;

  const PulseClassificationResult({
    required this.writingId,
    required this.revision,
    required this.topicIds,
    required this.confidence,
    required this.safetyStatus,
    this.helplines = const <PulseHelplineResource>[],
    required this.classifiedAt,
  });

  factory PulseClassificationResult.fromJson(Map<String, Object?> json) {
    final writingId = json['writing_id'];
    final revision = json['revision'];
    final topicIdsRaw = json['topic_ids'];
    final confidenceRaw = json['confidence'];
    final safetyRaw = json['safety_status'];
    final helplinesRaw = json['helplines'];
    final classifiedAtRaw = json['classified_at'];

    final classifiedAt = classifiedAtRaw is String
        ? DateTime.tryParse(classifiedAtRaw)
        : null;

    if (writingId is! String ||
        revision is! int ||
        topicIdsRaw is! List ||
        confidenceRaw is! num ||
        safetyRaw is! String ||
        classifiedAt == null ||
        !classifiedAt.isUtc) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid PulseClassificationResult JSON.',
      );
    }

    final topicIds = <String>[
      for (final item in topicIdsRaw)
        if (item is String)
          item
        else
          throw const PulseException(
            PulseErrorCode.invalidPayload,
            'Invalid topic_ids entry in PulseClassificationResult.',
          ),
    ];

    final helplines = <PulseHelplineResource>[];
    if (helplinesRaw != null) {
      if (helplinesRaw is! List) {
        throw const PulseException(
          PulseErrorCode.invalidPayload,
          'Invalid helplines list in PulseClassificationResult.',
        );
      }
      for (final entry in helplinesRaw) {
        if (entry is! Map) {
          throw const PulseException(
            PulseErrorCode.invalidPayload,
            'Invalid helpline entry in PulseClassificationResult.',
          );
        }
        helplines.add(
          PulseHelplineResource.fromJson(<String, Object?>{
            for (final kv in entry.entries)
              if (kv.key is String) kv.key as String: kv.value,
          }),
        );
      }
    }

    return PulseClassificationResult(
      writingId: writingId,
      revision: revision,
      topicIds: List.unmodifiable(topicIds),
      confidence: confidenceRaw.toDouble(),
      safetyStatus: PulseSafetyStatus.parse(safetyRaw),
      helplines: List.unmodifiable(helplines),
      classifiedAt: classifiedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'writing_id': writingId,
    'revision': revision,
    'topic_ids': topicIds,
    'confidence': confidence,
    'safety_status': safetyStatus.wireValue,
    if (helplines.isNotEmpty)
      'helplines': [for (final h in helplines) h.toJson()],
    'classified_at': classifiedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PulseClassificationResult) return false;
    if (other.writingId != writingId ||
        other.revision != revision ||
        other.confidence != confidence ||
        other.safetyStatus != safetyStatus ||
        other.classifiedAt != classifiedAt ||
        other.topicIds.length != topicIds.length ||
        other.helplines.length != helplines.length) {
      return false;
    }
    for (var i = 0; i < topicIds.length; i++) {
      if (other.topicIds[i] != topicIds[i]) return false;
    }
    for (var i = 0; i < helplines.length; i++) {
      if (other.helplines[i] != helplines[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    writingId,
    revision,
    Object.hashAll(topicIds),
    confidence,
    safetyStatus,
    Object.hashAll(helplines),
    classifiedAt,
  );
}
