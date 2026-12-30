import '../models/local_date.dart';
import 'pulse_models.dart';

/// Maximum number of newly created writings permitted per local Monday–Sunday
/// calendar week (D4).
const int kPulseWeeklyQuotaLimit = 3;

/// Maximum transient plaintext body length accepted by `classify-pulse-writing`.
const int kPulseMaxBodyChars = 10000;

/// Maximum absolute timezone offset window (`[-14h, +14h]`) used when
/// validating that a submitted `week_key` is plausible for `created_at` UTC.
const Duration kPulseWeekKeyShiftBound = Duration(hours: 14);

/// Returns the immutable Monday `YYYY-MM-DD` week key for [localDate].
///
/// Always uses pure Gregorian calendar math via [LocalDate.isoWeekMonday] so
/// DST transitions never shift the week boundary.
LocalDate weekKeyForLocalDate(LocalDate localDate) => localDate.isoWeekMonday();

/// Returns the ISO `YYYY-MM-DD` string for [localDate]'s Monday week key.
String weekKeyStringForLocalDate(LocalDate localDate) =>
    localDate.isoWeekMonday().toIsoString();

/// Returns `true` iff [weekKey] is a strict valid `YYYY-MM-DD` calendar date
/// falling on a Monday.
bool isValidMondayWeekKey(String weekKey) {
  try {
    final parsed = LocalDate.parse(weekKey);
    return parsed.weekday == DateTime.monday;
  } on FormatException {
    return false;
  }
}

/// Returns `true` iff [weekKey] is a valid Monday date matching the ISO week
/// Monday of [createdAtUtc] shifted by any offset within `[-14h, +14h]`.
///
/// Matches the `classify-pulse-writing` and `pulse_push` server validation
/// contract without requiring the client to reveal its exact timezone.
bool isWeekKeyPlausibleForCreatedAt(String weekKey, DateTime createdAtUtc) {
  if (!isValidMondayWeekKey(weekKey)) return false;

  final utc = createdAtUtc.toUtc();
  final minMonday = LocalDate.fromDateTime(
    utc.subtract(kPulseWeekKeyShiftBound),
  ).isoWeekMonday();
  final centerMonday = LocalDate.fromDateTime(utc).isoWeekMonday();
  final maxMonday = LocalDate.fromDateTime(
    utc.add(kPulseWeekKeyShiftBound),
  ).isoWeekMonday();

  final submitted = LocalDate.parse(weekKey);
  return submitted == minMonday ||
      submitted == centerMonday ||
      submitted == maxMonday;
}

/// Immutable weekly quota evaluation snapshot for a single local calendar week.
final class PulseQuotaSnapshot {
  /// Monday `YYYY-MM-DD` week key evaluated.
  final String weekKey;

  /// Active (non-deleted) writings assigned to [weekKey].
  final int used;

  /// Weekly cap (`3` per D4).
  final int limit;

  /// Remaining creation slots (`0..limit`).
  final int remaining;

  /// Whether a new writing may be created in [weekKey].
  final bool canCreate;

  /// Whether an existing writing may be edited/extended (always `true`, D4).
  final bool canExtend;

  /// IDs of active writings counting toward [used].
  final List<String> activeWritingIds;

  const PulseQuotaSnapshot({
    required this.weekKey,
    required this.used,
    required this.limit,
    required this.remaining,
    required this.canCreate,
    required this.canExtend,
    required this.activeWritingIds,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PulseQuotaSnapshot) return false;
    if (other.weekKey != weekKey ||
        other.used != used ||
        other.limit != limit ||
        other.remaining != remaining ||
        other.canCreate != canCreate ||
        other.canExtend != canExtend ||
        other.activeWritingIds.length != activeWritingIds.length) {
      return false;
    }
    for (var i = 0; i < activeWritingIds.length; i++) {
      if (other.activeWritingIds[i] != activeWritingIds[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    weekKey,
    used,
    limit,
    remaining,
    canCreate,
    canExtend,
    Object.hashAll(activeWritingIds),
  );
}

/// Evaluates the weekly creation quota (D4) for [currentLocalWeekKey].
///
/// Only non-deleted writings whose immutable stored `weekKey` equals the
/// normalized Monday of [currentLocalWeekKey] count toward the cap of
/// [limit] (`3`). Editing or extending existing writings is always permitted,
/// and soft-deleting an active writing in the current week immediately refills
/// its slot.
PulseQuotaSnapshot evaluateWeeklyQuota(
  Iterable<PulseWritingMetadata> writings,
  LocalDate currentLocalWeekKey, {
  int limit = kPulseWeeklyQuotaLimit,
}) {
  final normalizedWeekKey = weekKeyStringForLocalDate(currentLocalWeekKey);
  final activeIds = <String>[
    for (final writing in writings)
      if (writing.isActive && writing.weekKey == normalizedWeekKey) writing.id,
  ]..sort();

  final used = activeIds.length;
  final rawRemaining = limit - used;
  final remaining = rawRemaining < 0 ? 0 : rawRemaining;

  return PulseQuotaSnapshot(
    weekKey: normalizedWeekKey,
    used: used,
    limit: limit,
    remaining: remaining,
    canCreate: used < limit,
    canExtend: true,
    activeWritingIds: List.unmodifiable(activeIds),
  );
}
