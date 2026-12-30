import 'pulse_models.dart';
import 'pulse_topics.dart';

/// Minimum number of distinct contributors required before a heatmap cell,
/// trend point, or top-region entry may be emitted (ADR 011).
const int kPulseHeatmapMinK = 20;

/// All exposed counts are rounded to the nearest multiple of this step.
const int kPulseHeatmapRoundingStep = 5;

/// Frozen rollup hierarchy: sub-national region -> parent country -> omit.
const List<String> kPulseHeatmapRollupOrder = <String>[
  'region',
  'country',
  'omit',
];

/// Maximum number of complete ISO-week points returned for a topic trend.
const int kPulseHeatmapMaxTrendWeeks = 12;

/// Maximum number of top-region rows returned for a topic drill-down.
const int kPulseHeatmapMaxTopRegions = 5;

/// Frozen copy shown for suppressed/empty regions (never render `0`).
const String kPulseHeatmapSuppressedCopy =
    'Not enough contributors yet in this region';

final RegExp _utcIsoPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$',
);
final RegExp _isoWeekPattern = RegExp(r'^(\d{4})-W(\d{2})$');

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

String _requireNonEmptyString(Map<String, Object?> json, String key) {
  final value = _requireString(json, key);
  if (value.trim().isEmpty) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Field "$key" must not be empty.',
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

int _requireRoundedCount(
  Map<String, Object?> json,
  String key, {
  required int min,
}) {
  final value = _requireInt(json, key);
  if (value < min || value % kPulseHeatmapRoundingStep != 0) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Field "$key" must be a multiple of $kPulseHeatmapRoundingStep and >= $min.',
    );
  }
  return value;
}

DateTime _requireUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _requireString(json, key);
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
  final result = <String, Object?>{};
  for (final entry in raw.entries) {
    final key = entry.key;
    if (key is! String) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Expected string keys for "$label".',
      );
    }
    result[key] = entry.value;
  }
  return result;
}

void _requireWritingsAtLeastContributors(
  int writingsRounded,
  int contributorsRounded,
) {
  if (writingsRounded < contributorsRounded) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'writings_rounded ($writingsRounded) cannot be less than '
      'contributors_rounded ($contributorsRounded).',
    );
  }
}

bool _isValidIsoWeekKey(String value) {
  final match = _isoWeekPattern.firstMatch(value);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final week = int.parse(match.group(2)!);
  if (year < 1 || week < 1) return false;

  // Dec 28 is always in the last ISO week of its ISO year.
  final dec28 = DateTime.utc(year, 12, 28);
  final dayOfYear = dec28.difference(DateTime.utc(year, 1, 1)).inDays + 1;
  final isoWeeksInYear = (dayOfYear - dec28.weekday + 10) ~/ 7;
  return week <= isoWeeksInYear;
}

bool _listEquals<T>(List<T> left, List<T> right) {
  if (identical(left, right)) return true;
  if (left.length != right.length) return false;
  for (var i = 0; i < left.length; i++) {
    if (left[i] != right[i]) return false;
  }
  return true;
}

/// Requested heatmap time window (`GET /functions/v1/get-pulse-heatmap`).
enum PulseHeatmapWindow {
  sevenDays('7d', '7 days'),
  thirtyDays('30d', '30 days'),
  all('all', 'All');

  const PulseHeatmapWindow(this.wireValue, this.displayLabel);

  final String wireValue;
  final String displayLabel;

  /// Alias for [displayLabel] for callers that prefer a shorter name.
  String get label => displayLabel;

  static PulseHeatmapWindow parse(String value) {
    for (final window in values) {
      if (window.wireValue == value) {
        return window;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse heatmap window: "$value".',
    );
  }
}

/// Rollup level for an emitted heatmap or top-region row.
enum PulseHeatmapRegionLevel {
  region('region'),
  country('country');

  const PulseHeatmapRegionLevel(this.wireValue);

  final String wireValue;

  static PulseHeatmapRegionLevel parse(String value) {
    for (final level in values) {
      if (level.wireValue == value) {
        return level;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse heatmap region_level: "$value".',
    );
  }
}

/// One rounded heatmap cell emitted by `get-pulse-heatmap`.
final class PulseHeatmapCell {
  final String topicId;
  final String regionCode;
  final PulseHeatmapRegionLevel regionLevel;
  final String periodKey;
  final int contributorsRounded;
  final int writingsRounded;

  const PulseHeatmapCell({
    required this.topicId,
    required this.regionCode,
    required this.regionLevel,
    required this.periodKey,
    required this.contributorsRounded,
    required this.writingsRounded,
  });

  factory PulseHeatmapCell.fromJson(
    Map<String, Object?> json, {
    String? expectedPeriodKey,
  }) {
    final topicId = _requireNonEmptyString(json, 'topic_id');
    final regionCode = _requireNonEmptyString(json, 'region_code');
    final regionLevel = PulseHeatmapRegionLevel.parse(
      _requireString(json, 'region_level'),
    );
    final periodKey = _requireNonEmptyString(json, 'period_key');
    if (expectedPeriodKey != null && periodKey != expectedPeriodKey) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Cell period_key "$periodKey" does not match response window '
        '"$expectedPeriodKey".',
      );
    }
    final contributorsRounded = _requireRoundedCount(
      json,
      'contributors_rounded',
      min: kPulseHeatmapMinK,
    );
    final writingsRounded = _requireRoundedCount(
      json,
      'writings_rounded',
      min: kPulseHeatmapRoundingStep,
    );
    _requireWritingsAtLeastContributors(writingsRounded, contributorsRounded);
    return PulseHeatmapCell(
      topicId: topicId,
      regionCode: regionCode,
      regionLevel: regionLevel,
      periodKey: periodKey,
      contributorsRounded: contributorsRounded,
      writingsRounded: writingsRounded,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'topic_id': topicId,
    'region_code': regionCode,
    'region_level': regionLevel.wireValue,
    'period_key': periodKey,
    'contributors_rounded': contributorsRounded,
    'writings_rounded': writingsRounded,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapCell &&
          other.topicId == topicId &&
          other.regionCode == regionCode &&
          other.regionLevel == regionLevel &&
          other.periodKey == periodKey &&
          other.contributorsRounded == contributorsRounded &&
          other.writingsRounded == writingsRounded);

  @override
  int get hashCode => Object.hash(
    topicId,
    regionCode,
    regionLevel,
    periodKey,
    contributorsRounded,
    writingsRounded,
  );
}

/// One complete UTC ISO-week point in a topic trend drill-down.
final class PulseHeatmapTrendPoint {
  final String periodKey;
  final int contributorsRounded;
  final int writingsRounded;

  const PulseHeatmapTrendPoint({
    required this.periodKey,
    required this.contributorsRounded,
    required this.writingsRounded,
  });

  factory PulseHeatmapTrendPoint.fromJson(Map<String, Object?> json) {
    final periodKey = _requireNonEmptyString(json, 'period_key');
    if (!_isValidIsoWeekKey(periodKey)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Trend period_key must be a valid ISO week YYYY-Www: "$periodKey".',
      );
    }
    final contributorsRounded = _requireRoundedCount(
      json,
      'contributors_rounded',
      min: kPulseHeatmapMinK,
    );
    final writingsRounded = _requireRoundedCount(
      json,
      'writings_rounded',
      min: kPulseHeatmapRoundingStep,
    );
    _requireWritingsAtLeastContributors(writingsRounded, contributorsRounded);
    return PulseHeatmapTrendPoint(
      periodKey: periodKey,
      contributorsRounded: contributorsRounded,
      writingsRounded: writingsRounded,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'period_key': periodKey,
    'contributors_rounded': contributorsRounded,
    'writings_rounded': writingsRounded,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapTrendPoint &&
          other.periodKey == periodKey &&
          other.contributorsRounded == contributorsRounded &&
          other.writingsRounded == writingsRounded);

  @override
  int get hashCode =>
      Object.hash(periodKey, contributorsRounded, writingsRounded);
}

/// One rounded top-region row in a topic drill-down.
final class PulseHeatmapTopRegion {
  final String regionCode;
  final PulseHeatmapRegionLevel regionLevel;
  final int contributorsRounded;
  final int writingsRounded;

  const PulseHeatmapTopRegion({
    required this.regionCode,
    required this.regionLevel,
    required this.contributorsRounded,
    required this.writingsRounded,
  });

  factory PulseHeatmapTopRegion.fromJson(Map<String, Object?> json) {
    final regionCode = _requireNonEmptyString(json, 'region_code');
    final regionLevel = PulseHeatmapRegionLevel.parse(
      _requireString(json, 'region_level'),
    );
    final contributorsRounded = _requireRoundedCount(
      json,
      'contributors_rounded',
      min: kPulseHeatmapMinK,
    );
    final writingsRounded = _requireRoundedCount(
      json,
      'writings_rounded',
      min: kPulseHeatmapRoundingStep,
    );
    _requireWritingsAtLeastContributors(writingsRounded, contributorsRounded);
    return PulseHeatmapTopRegion(
      regionCode: regionCode,
      regionLevel: regionLevel,
      contributorsRounded: contributorsRounded,
      writingsRounded: writingsRounded,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'region_code': regionCode,
    'region_level': regionLevel.wireValue,
    'contributors_rounded': contributorsRounded,
    'writings_rounded': writingsRounded,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapTopRegion &&
          other.regionCode == regionCode &&
          other.regionLevel == regionLevel &&
          other.contributorsRounded == contributorsRounded &&
          other.writingsRounded == writingsRounded);

  @override
  int get hashCode => Object.hash(
    regionCode,
    regionLevel,
    contributorsRounded,
    writingsRounded,
  );
}

/// Frozen response contract for `GET /functions/v1/get-pulse-heatmap`.
final class PulseHeatmapResponse {
  final PulseHeatmapWindow window;
  final int minK;
  final int roundingStep;
  final List<String> rollupOrder;
  final bool approximateLocationDisclaimer;
  final DateTime generatedAt;
  final List<PulseHeatmapCell> cells;
  final bool suppressedNotice;
  final List<PulseHeatmapTrendPoint> trend;
  final List<PulseHeatmapTopRegion> topRegions;

  /// Whether the source wire JSON explicitly carried a `trend` and/or
  /// `top_regions` key. Used only to preserve explicit empty drill-down arrays
  /// when re-serializing; not part of semantic equality.
  final bool hasDrilldown;

  const PulseHeatmapResponse({
    required this.window,
    this.minK = kPulseHeatmapMinK,
    this.roundingStep = kPulseHeatmapRoundingStep,
    this.rollupOrder = kPulseHeatmapRollupOrder,
    this.approximateLocationDisclaimer = true,
    required this.generatedAt,
    required this.cells,
    required this.suppressedNotice,
    this.trend = const <PulseHeatmapTrendPoint>[],
    this.topRegions = const <PulseHeatmapTopRegion>[],
    this.hasDrilldown = false,
  });

  factory PulseHeatmapResponse.fromJson(Map<String, Object?> json) {
    final window = PulseHeatmapWindow.parse(_requireString(json, 'window'));

    final minK = _requireInt(json, 'min_k');
    if (minK != kPulseHeatmapMinK) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'min_k must equal $kPulseHeatmapMinK (got $minK).',
      );
    }

    final roundingStep = _requireInt(json, 'rounding_step');
    if (roundingStep != kPulseHeatmapRoundingStep) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'rounding_step must equal $kPulseHeatmapRoundingStep '
        '(got $roundingStep).',
      );
    }

    final rollupOrder = _requireRollupOrder(json);

    final approximateLocationDisclaimer = _requireBool(
      json,
      'approximate_location_disclaimer',
    );
    if (!approximateLocationDisclaimer) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'approximate_location_disclaimer must be true.',
      );
    }

    final generatedAt = _requireUtcTimestamp(json, 'generated_at');

    final rawCells = json['cells'];
    if (rawCells is! List) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Missing or invalid "cells" list in pulse heatmap response.',
      );
    }
    final cells = List<PulseHeatmapCell>.unmodifiable([
      for (final entry in rawCells)
        PulseHeatmapCell.fromJson(
          _asStringKeyMap(entry, 'cells[]'),
          expectedPeriodKey: window.wireValue,
        ),
    ]);

    final suppressedNotice = _requireBool(json, 'suppressed_notice');
    final trend = _parseTrend(json);
    final topRegions = _parseTopRegions(json);
    final hasDrilldown =
        json.containsKey('trend') || json.containsKey('top_regions');

    return PulseHeatmapResponse(
      window: window,
      minK: minK,
      roundingStep: roundingStep,
      rollupOrder: rollupOrder,
      approximateLocationDisclaimer: approximateLocationDisclaimer,
      generatedAt: generatedAt,
      cells: cells,
      suppressedNotice: suppressedNotice,
      trend: trend,
      topRegions: topRegions,
      hasDrilldown: hasDrilldown,
    );
  }

  Map<String, Object?> toJson() {
    final json = <String, Object?>{
      'window': window.wireValue,
      'min_k': minK,
      'rounding_step': roundingStep,
      'rollup_order': rollupOrder,
      'approximate_location_disclaimer': approximateLocationDisclaimer,
      'generated_at': generatedAt.toUtc().toIso8601String(),
      'cells': [for (final cell in cells) cell.toJson()],
      'suppressed_notice': suppressedNotice,
    };
    if (hasDrilldown || trend.isNotEmpty || topRegions.isNotEmpty) {
      json['trend'] = [for (final point in trend) point.toJson()];
      json['top_regions'] = [for (final region in topRegions) region.toJson()];
    }
    return json;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapResponse &&
          other.window == window &&
          other.minK == minK &&
          other.roundingStep == roundingStep &&
          _listEquals(other.rollupOrder, rollupOrder) &&
          other.approximateLocationDisclaimer ==
              approximateLocationDisclaimer &&
          other.generatedAt == generatedAt &&
          _listEquals(other.cells, cells) &&
          other.suppressedNotice == suppressedNotice &&
          _listEquals(other.trend, trend) &&
          _listEquals(other.topRegions, topRegions));

  @override
  int get hashCode => Object.hash(
    window,
    minK,
    roundingStep,
    Object.hashAll(rollupOrder),
    approximateLocationDisclaimer,
    generatedAt,
    Object.hashAll(cells),
    suppressedNotice,
    Object.hashAll(trend),
    Object.hashAll(topRegions),
  );
}

List<String> _requireRollupOrder(Map<String, Object?> json) {
  final raw = json['rollup_order'];
  if (raw is! List || raw.length != kPulseHeatmapRollupOrder.length) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'rollup_order must equal ["region", "country", "omit"].',
    );
  }
  final values = <String>[];
  for (var i = 0; i < raw.length; i++) {
    final value = raw[i];
    if (value is! String || value != kPulseHeatmapRollupOrder[i]) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'rollup_order must equal ["region", "country", "omit"].',
      );
    }
    values.add(value);
  }
  return List<String>.unmodifiable(values);
}

List<PulseHeatmapTrendPoint> _parseTrend(Map<String, Object?> json) {
  if (!json.containsKey('trend')) {
    return const <PulseHeatmapTrendPoint>[];
  }
  final raw = json['trend'];
  if (raw is! List) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid "trend" list in pulse heatmap response.',
    );
  }
  if (raw.length > kPulseHeatmapMaxTrendWeeks) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'trend must contain at most $kPulseHeatmapMaxTrendWeeks points.',
    );
  }
  final seenPeriodKeys = <String>{};
  final points = <PulseHeatmapTrendPoint>[];
  for (final entry in raw) {
    final point = PulseHeatmapTrendPoint.fromJson(
      _asStringKeyMap(entry, 'trend[]'),
    );
    if (!seenPeriodKeys.add(point.periodKey)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Duplicate trend period_key "${point.periodKey}".',
      );
    }
    points.add(point);
  }
  return List<PulseHeatmapTrendPoint>.unmodifiable(points);
}

List<PulseHeatmapTopRegion> _parseTopRegions(Map<String, Object?> json) {
  if (!json.containsKey('top_regions')) {
    return const <PulseHeatmapTopRegion>[];
  }
  final raw = json['top_regions'];
  if (raw is! List) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid "top_regions" list in pulse heatmap response.',
    );
  }
  if (raw.length > kPulseHeatmapMaxTopRegions) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'top_regions must contain at most $kPulseHeatmapMaxTopRegions entries.',
    );
  }
  final seenRegionCodes = <String>{};
  final regions = <PulseHeatmapTopRegion>[];
  for (final entry in raw) {
    final region = PulseHeatmapTopRegion.fromJson(
      _asStringKeyMap(entry, 'top_regions[]'),
    );
    if (!seenRegionCodes.add(region.regionCode)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Duplicate top_regions region_code "${region.regionCode}".',
      );
    }
    regions.add(region);
  }
  return List<PulseHeatmapTopRegion>.unmodifiable(regions);
}

/// Human-readable label for a heatmap cell.
///
/// A country-level remainder cell is labelled `"Other areas in <CC>"` only
/// when that country also has at least one emitted sub-national region cell in
/// [cells]; otherwise the raw [regionCode] is returned. This prevents users
/// from mistaking a residual country bucket for the country's total (ADR 011).
String pulseHeatmapRegionDisplayLabel({
  required String regionCode,
  required String regionLevel,
  required Iterable<PulseHeatmapCell> cells,
}) {
  if (regionLevel != PulseHeatmapRegionLevel.country.wireValue ||
      regionCode.trim().isEmpty) {
    return regionCode;
  }
  final prefix = '$regionCode-';
  final hasEmittedRegion = cells.any(
    (cell) =>
        cell.regionLevel == PulseHeatmapRegionLevel.region &&
        cell.regionCode.startsWith(prefix),
  );
  return hasEmittedRegion ? 'Other areas in $regionCode' : regionCode;
}

/// Human-readable label for a top-region drill-down entry.
///
/// Mirrors [pulseHeatmapRegionDisplayLabel] using either the sibling
/// [topRegions] or the currently displayed [cells] to detect emitted regions
/// for the same country.
String pulseHeatmapTopRegionDisplayLabel({
  required String regionCode,
  required String regionLevel,
  Iterable<PulseHeatmapTopRegion> topRegions = const <PulseHeatmapTopRegion>[],
  Iterable<PulseHeatmapCell> cells = const <PulseHeatmapCell>[],
}) {
  if (regionLevel != PulseHeatmapRegionLevel.country.wireValue ||
      regionCode.trim().isEmpty) {
    return regionCode;
  }
  final prefix = '$regionCode-';
  final hasTopRegion = topRegions.any(
    (entry) =>
        entry.regionLevel == PulseHeatmapRegionLevel.region &&
        entry.regionCode.startsWith(prefix),
  );
  final hasCellRegion = cells.any(
    (cell) =>
        cell.regionLevel == PulseHeatmapRegionLevel.region &&
        cell.regionCode.startsWith(prefix),
  );
  return (hasTopRegion || hasCellRegion)
      ? 'Other areas in $regionCode'
      : regionCode;
}

/// Resolves [topicId] (including retired aliases) to the canonical topic's
/// display label.
///
/// Falls back to the resolved canonical ID when no label is available, or to
/// the raw [topicId] when alias resolution fails (unknown/cycle/dangling).
String pulseHeatmapTopicDisplayLabel(
  String topicId,
  Iterable<PulseTopic> topics,
) {
  final topicList = topics is List<PulseTopic>
      ? topics
      : topics.toList(growable: false);
  final canonicalId = resolveCanonicalTopicId(topicId, topicList);
  if (canonicalId == null) {
    return topicId;
  }
  for (final topic in topicList) {
    if (topic.id == canonicalId && topic.label.trim().isNotEmpty) {
      return topic.label;
    }
  }
  return canonicalId;
}
