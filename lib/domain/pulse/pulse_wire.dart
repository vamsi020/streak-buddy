import '../models/local_date.dart';
import 'pulse_models.dart';
import 'pulse_quota.dart';

final RegExp _utcIsoPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$',
);

String _requireString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Missing or invalid string field "$key".',
    );
  }
  return value;
}

String? _optionalString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid nullable string field "$key".',
    );
  }
  return value;
}

int _requireInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Missing or invalid integer field "$key".',
    );
  }
  return value;
}

int? _optionalInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! int) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid nullable integer field "$key".',
    );
  }
  return value;
}

bool _requireBool(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! bool) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Missing or invalid boolean field "$key".',
    );
  }
  return value;
}

DateTime _requireUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _requireString(json, key);
  return _parseUtcTimestamp(raw, key);
}

DateTime? _optionalUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _optionalString(json, key);
  if (raw == null) return null;
  return _parseUtcTimestamp(raw, key);
}

DateTime _parseUtcTimestamp(String raw, String key) {
  if (!_utcIsoPattern.hasMatch(raw)) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid UTC ISO-8601 timestamp for "$key".',
    );
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null || !parsed.isUtc) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid UTC ISO-8601 timestamp for "$key".',
    );
  }
  return parsed;
}

Map<String, Object?> _asStringKeyMap(Object? raw, String label) {
  if (raw is! Map) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Expected object for "$label".',
    );
  }
  return <String, Object?>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}

/// Operation for a `pulse_push` RPC event (ADR 013).
enum PulsePushOperation {
  upsert('upsert'),
  delete('delete');

  const PulsePushOperation(this.wireValue);

  final String wireValue;

  static PulsePushOperation parse(String value) {
    for (final op in values) {
      if (op.wireValue == value) {
        return op;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse_push operation: "$value".',
    );
  }
}

/// Encrypted writing wire payload exchanged by `pulse_push` and `pulse_pull`.
///
/// Never carries plaintext writing bodies.
final class PulseWritingWire {
  final String id;
  final String? authorId;
  final String? questionId;
  final String bodyCiphertext;
  final String bodyNonce;
  final int cipherVersion;
  final String weekKey;
  final int revision;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;
  final int? serverRev;

  const PulseWritingWire({
    required this.id,
    this.authorId,
    this.questionId,
    required this.bodyCiphertext,
    required this.bodyNonce,
    this.cipherVersion = 1,
    required this.weekKey,
    this.revision = 0,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.serverRev,
  });

  factory PulseWritingWire.fromJson(Map<String, Object?> json) {
    final weekKey = _requireString(json, 'week_key');
    if (!isValidMondayWeekKey(weekKey)) {
      throw const PulseException(
        PulseErrorCode.invalidWeekKey,
        'week_key must be a valid Monday YYYY-MM-DD.',
      );
    }

    return PulseWritingWire(
      id: _requireString(json, 'id'),
      authorId: _optionalString(json, 'author_id'),
      questionId: _optionalString(json, 'question_id'),
      bodyCiphertext: _requireString(json, 'body_ciphertext'),
      bodyNonce: _requireString(json, 'body_nonce'),
      cipherVersion: _optionalInt(json, 'cipher_version') ?? 1,
      weekKey: weekKey,
      revision: _optionalInt(json, 'revision') ?? 0,
      createdAt: _requireUtcTimestamp(json, 'created_at'),
      updatedAt: _requireUtcTimestamp(json, 'updated_at'),
      deletedAt: _optionalUtcTimestamp(json, 'deleted_at'),
      serverRev: _optionalInt(json, 'server_rev'),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (authorId != null) 'author_id': authorId,
    'question_id': questionId,
    'body_ciphertext': bodyCiphertext,
    'body_nonce': bodyNonce,
    'cipher_version': cipherVersion,
    'week_key': weekKey,
    'revision': revision,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
    if (serverRev != null) 'server_rev': serverRev,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseWritingWire &&
          other.id == id &&
          other.authorId == authorId &&
          other.questionId == questionId &&
          other.bodyCiphertext == bodyCiphertext &&
          other.bodyNonce == bodyNonce &&
          other.cipherVersion == cipherVersion &&
          other.weekKey == weekKey &&
          other.revision == revision &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt &&
          other.serverRev == serverRev);

  @override
  int get hashCode => Object.hash(
    id,
    authorId,
    questionId,
    bodyCiphertext,
    bodyNonce,
    cipherVersion,
    weekKey,
    revision,
    createdAt,
    updatedAt,
    deletedAt,
    serverRev,
  );
}

/// Single event element transmitted in `pulse_push(p_device_public_key, p_events)`.
final class PulsePushEvent {
  final String eventId;
  final PulsePushOperation operation;
  final PulseWritingWire writing;

  const PulsePushEvent({
    required this.eventId,
    required this.operation,
    required this.writing,
  });

  factory PulsePushEvent.fromJson(Map<String, Object?> json) {
    return PulsePushEvent(
      eventId: _requireString(json, 'event_id'),
      operation: PulsePushOperation.parse(_requireString(json, 'operation')),
      writing: PulseWritingWire.fromJson(
        _asStringKeyMap(json['writing'], 'writing'),
      ),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'event_id': eventId,
    'operation': operation.wireValue,
    'writing': writing.toJson(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulsePushEvent &&
          other.eventId == eventId &&
          other.operation == operation &&
          other.writing == writing);

  @override
  int get hashCode => Object.hash(eventId, operation, writing);
}

/// Per-event outcome returned by `pulse_push`.
final class PulsePushEventResult {
  final String eventId;
  final String status;
  final int? revision;
  final String? errorCode;
  final String? message;

  const PulsePushEventResult({
    required this.eventId,
    required this.status,
    this.revision,
    this.errorCode,
    this.message,
  });

  bool get isApplied => status == 'applied';
  bool get isRejected => status == 'rejected';

  factory PulsePushEventResult.fromJson(Map<String, Object?> json) {
    final status = _requireString(json, 'status');
    if (status != 'applied' && status != 'rejected') {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid pulse_push result status: "$status".',
      );
    }
    return PulsePushEventResult(
      eventId: _requireString(json, 'event_id'),
      status: status,
      revision: _optionalInt(json, 'revision'),
      errorCode: _optionalString(json, 'error_code'),
      message: _optionalString(json, 'message'),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'event_id': eventId,
    'status': status,
    if (revision != null) 'revision': revision,
    if (errorCode != null) 'error_code': errorCode,
    if (message != null) 'message': message,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulsePushEventResult &&
          other.eventId == eventId &&
          other.status == status &&
          other.revision == revision &&
          other.errorCode == errorCode &&
          other.message == message);

  @override
  int get hashCode =>
      Object.hash(eventId, status, revision, errorCode, message);
}

/// Response wrapper for `pulse_push`.
final class PulsePushResponse {
  final List<PulsePushEventResult> results;

  const PulsePushResponse({required this.results});

  factory PulsePushResponse.fromJson(Map<String, Object?> json) {
    final rawResults = json['results'];
    if (rawResults is! List) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Missing or invalid "results" list in pulse_push response.',
      );
    }
    return PulsePushResponse(
      results: List.unmodifiable([
        for (final entry in rawResults)
          PulsePushEventResult.fromJson(_asStringKeyMap(entry, 'results[]')),
      ]),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'results': [for (final r in results) r.toJson()],
  };
}

/// Response wrapper for `pulse_pull(p_device_public_key, p_since_rev, p_limit)`.
final class PulsePullResponse {
  final List<PulseWritingWire> writings;
  final int cursorRev;
  final bool hasMore;

  const PulsePullResponse({
    required this.writings,
    required this.cursorRev,
    required this.hasMore,
  });

  factory PulsePullResponse.fromJson(Map<String, Object?> json) {
    final rawWritings = json['writings'];
    if (rawWritings is! List) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Missing or invalid "writings" list in pulse_pull response.',
      );
    }
    return PulsePullResponse(
      writings: List.unmodifiable([
        for (final entry in rawWritings)
          PulseWritingWire.fromJson(_asStringKeyMap(entry, 'writings[]')),
      ]),
      cursorRev: _requireInt(json, 'cursor_rev'),
      hasMore: _requireBool(json, 'has_more'),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'writings': [for (final w in writings) w.toJson()],
    'cursor_rev': cursorRev,
    'has_more': hasMore,
  };
}

/// Response wrapper for `pulse_catalog(p_questions_since_v, p_topics_since_v)`.
final class PulseCatalogResponse {
  final List<PulseQuestion> questions;
  final List<PulseTopic> topics;
  final int questionsVersion;
  final int topicsVersion;

  const PulseCatalogResponse({
    required this.questions,
    required this.topics,
    required this.questionsVersion,
    required this.topicsVersion,
  });

  factory PulseCatalogResponse.fromJson(Map<String, Object?> json) {
    final rawQuestions = json['questions'];
    final rawTopics = json['topics'];
    if (rawQuestions is! List || rawTopics is! List) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Missing or invalid catalog lists in pulse_catalog response.',
      );
    }
    return PulseCatalogResponse(
      questions: List.unmodifiable([
        for (final entry in rawQuestions)
          PulseQuestion.fromJson(_asStringKeyMap(entry, 'questions[]')),
      ]),
      topics: List.unmodifiable([
        for (final entry in rawTopics)
          PulseTopic.fromJson(_asStringKeyMap(entry, 'topics[]')),
      ]),
      questionsVersion: _requireInt(json, 'questions_version'),
      topicsVersion: _requireInt(json, 'topics_version'),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'questions': [for (final q in questions) q.toJson()],
    'topics': [for (final t in topics) t.toJson()],
    'questions_version': questionsVersion,
    'topics_version': topicsVersion,
  };
}

/// Request payload for `pulse_activity_sync(p_device_public_key, p_dates)`
/// (Spec 006 / ADR 014).
///
/// The RPC accepts a raw `date[]` parameter; [toDateStrings] produces the exact
/// `YYYY-MM-DD` array sent as `p_dates` and [toJson] wraps it for wire tests.
/// At most [maxDatesPerCall] dates may be sent per call (the server rejects
/// larger payloads with `invalid_payload`; the client chunks unsynced dates).
final class PulseActivitySyncRequest {
  static const int maxDatesPerCall = 1000;

  final List<LocalDate> dates;

  /// Creates a validated request and copies [dates] into an unmodifiable list.
  ///
  /// Throws [PulseException] with [PulseErrorCode.invalidPayload] when more
  /// than [maxDatesPerCall] dates are supplied (enforced by the public
  /// constructor as well as [fromJson]).
  PulseActivitySyncRequest({required List<LocalDate> dates})
    : dates = List<LocalDate>.unmodifiable(dates) {
    if (this.dates.length > maxDatesPerCall) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'pulse_activity_sync accepts at most $maxDatesPerCall dates per call.',
      );
    }
  }

  factory PulseActivitySyncRequest.fromJson(Map<String, Object?> json) {
    final raw = json['dates'];
    if (raw is! List) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Missing or invalid "dates" list in pulse_activity_sync request.',
      );
    }
    if (raw.length > maxDatesPerCall) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'pulse_activity_sync accepts at most $maxDatesPerCall dates per call.',
      );
    }
    return PulseActivitySyncRequest(
      dates: <LocalDate>[for (final entry in raw) _parseActivityDate(entry)],
    );
  }

  /// Exact `p_dates` array sent to the RPC (strict `YYYY-MM-DD` strings).
  ///
  /// Also re-checks [maxDatesPerCall] so passing a mutated list can never
  /// bypass the constructor limit.
  List<String> toDateStrings() {
    if (dates.length > maxDatesPerCall) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'pulse_activity_sync accepts at most $maxDatesPerCall dates per call.',
      );
    }
    return [for (final date in dates) date.toIsoString()];
  }

  Map<String, Object?> toJson() => <String, Object?>{'dates': toDateStrings()};
}

/// Response for `pulse_activity_sync(p_device_public_key, p_dates)`
/// (Spec 006 / ADR 014).
///
/// Wire shape: `{"dates": ["YYYY-MM-DD", ...]}` containing ALL of the caller's
/// stored activity dates, sorted ascending and unique. [fromJson] validates
/// every entry strictly, deduplicates, and sorts defensively. No text, writing
/// ID, or topic is ever present.
final class PulseActivitySyncResponse {
  final List<LocalDate> dates;

  const PulseActivitySyncResponse({required this.dates});

  factory PulseActivitySyncResponse.fromJson(Map<String, Object?> json) {
    final raw = json['dates'];
    if (raw is! List) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Missing or invalid "dates" list in pulse_activity_sync response.',
      );
    }
    final parsed = <LocalDate>{
      for (final entry in raw) _parseActivityDate(entry),
    };
    final sorted = parsed.toList()..sort();
    return PulseActivitySyncResponse(dates: List.unmodifiable(sorted));
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'dates': [for (final date in dates) date.toIsoString()],
  };
}

LocalDate _parseActivityDate(Object? raw) {
  if (raw is! String) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Activity dates must be YYYY-MM-DD strings.',
    );
  }
  try {
    return LocalDate.parse(raw);
  } on FormatException {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Activity dates must be valid YYYY-MM-DD calendar dates.',
    );
  }
}

/// Request body signed inside the Ed25519 envelope for
/// `POST /functions/v1/classify-pulse-writing`.
///
/// `bodyText` is processed transiently in-flight by the Edge Function and is
/// never persisted or logged (ADR 008).
final class ClassifyPulseWritingRequest {
  final String writingId;
  final int revision;
  final bool isNew;
  final String? questionId;
  final String weekKey;
  final DateTime createdAt;
  final String bodyText;

  const ClassifyPulseWritingRequest({
    required this.writingId,
    required this.revision,
    required this.isNew,
    this.questionId,
    required this.weekKey,
    required this.createdAt,
    required this.bodyText,
  });

  factory ClassifyPulseWritingRequest.fromJson(Map<String, Object?> json) {
    final revision = _requireInt(json, 'revision');
    final weekKey = _requireString(json, 'week_key');
    final createdAt = _requireUtcTimestamp(json, 'created_at');
    final bodyText = _requireString(json, 'body_text');

    if (revision < 1) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Classify revision must be >= 1.',
      );
    }
    if (!isValidMondayWeekKey(weekKey)) {
      throw const PulseException(
        PulseErrorCode.invalidWeekKey,
        'week_key must be a valid Monday YYYY-MM-DD.',
      );
    }
    if (bodyText.length > kPulseMaxBodyChars) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'body_text exceeds $kPulseMaxBodyChars characters.',
      );
    }

    return ClassifyPulseWritingRequest(
      writingId: _requireString(json, 'writing_id'),
      revision: revision,
      isNew: _requireBool(json, 'is_new'),
      questionId: _optionalString(json, 'question_id'),
      weekKey: weekKey,
      createdAt: createdAt,
      bodyText: bodyText,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'writing_id': writingId,
    'revision': revision,
    'is_new': isNew,
    'question_id': questionId,
    'week_key': weekKey,
    'created_at': createdAt.toUtc().toIso8601String(),
    'body_text': bodyText,
  };
}
