import 'dart:math' as math;

import 'pulse_models.dart';

/// Minimum number of distinct contributors required before a
/// `pulse_index_snapshots` row may be emitted for `GLOBAL` or a country.
const int kPulseIndexMinK = 20;

/// Scores, confidence-band endpoints, and rounded contributor counts step by 5.
const int kPulseIndexRoundingStep = 5;

/// Minimum confidence-band width in points (ADR 016).
const int kPulseIndexMinBandWidth = 5;

/// 95% contributor-level confidence-interval z-score (ADR 016).
const double kPulseIndexConfidenceZ = 1.96;

/// Published v1 method version identifier.
const String kPulseIndexMethodV1Version = 'v1';

/// Published v1 confidence method identifier.
const String kPulseIndexConfidenceMethodV1 = 'contributor_mean_95ci_min5';

final RegExp _utcTimestampPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]00:00)$',
);
final RegExp _isoWeekPattern = RegExp(r'^([0-9]{4})-W([0-9]{2})$');
final RegExp _countryCodePattern = RegExp(r'^[A-Z]{2}$');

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

String _requireNonEmptyString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String || value.trim().isEmpty) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Missing or invalid string field "$key".',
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

DateTime _requireUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = json[key];
  if (raw is! String || !_utcTimestampPattern.hasMatch(raw)) {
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

bool _isValidIsoWeekKey(String value) {
  final match = _isoWeekPattern.firstMatch(value);
  if (match == null) return false;
  final year = int.parse(match.group(1)!);
  final week = int.parse(match.group(2)!);
  if (year < 1 || week < 1) return false;

  // December 28 is always in the last ISO week of its ISO year.
  final dec28 = DateTime.utc(year, 12, 28);
  final dayOfYear = dec28.difference(DateTime.utc(year, 1, 1)).inDays + 1;
  final isoWeeksInYear = (dayOfYear - dec28.weekday + 10) ~/ 7;
  return week <= isoWeeksInYear;
}

bool _isValidRegionCode(String value) {
  if (value == 'GLOBAL') return true;
  return _countryCodePattern.hasMatch(value) && value != 'ZZ';
}

/// The four named Collective Wellbeing Index dimensions (ADR 016).
enum PulseIndexDimension {
  consistency(
    wireKey: 'consistency',
    label: 'Consistency',
    description:
        "Share of the week's contributors who also wrote in the same region "
        '(any region for GLOBAL) during at least one of the prior three '
        'complete ISO weeks.',
    isTopicDriven: false,
  ),
  connection(
    wireKey: 'connection',
    label: 'Connection',
    description:
        'Contributor-equal average of topic-mapped connection weights for '
        'the week.',
    isTopicDriven: true,
  ),
  expressedStrain(
    wireKey: 'expressed_strain',
    label: 'Expressed strain',
    description:
        'Contributor-equal average of topic-mapped expressed-strain weights '
        'for the week.',
    isTopicDriven: true,
  ),
  agencyHopefulness(
    wireKey: 'agency_hopefulness',
    label: 'Agency & hopefulness',
    description:
        'Contributor-equal average of topic-mapped agency-and-hopefulness '
        'weights for the week.',
    isTopicDriven: true,
  );

  const PulseIndexDimension({
    required this.wireKey,
    required this.label,
    required this.description,
    required this.isTopicDriven,
  });

  final String wireKey;
  final String label;
  final String description;
  final bool isTopicDriven;

  /// Dimensions driven by published topic weights (all except consistency).
  static const List<PulseIndexDimension> topicDriven = <PulseIndexDimension>[
    connection,
    expressedStrain,
    agencyHopefulness,
  ];

  static PulseIndexDimension parse(String value) {
    for (final dimension in values) {
      if (dimension.wireKey == value) {
        return dimension;
      }
    }
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Invalid pulse index dimension: "$value".',
    );
  }
}

/// Human-readable label/description for one dimension as published in a
/// `pulse_index_methods` version.
final class PulseIndexDimensionDefinition {
  final String label;
  final String description;

  const PulseIndexDimensionDefinition({
    required this.label,
    required this.description,
  });

  factory PulseIndexDimensionDefinition.fromJson(Map<String, Object?> json) {
    final label = _requireNonEmptyString(json, 'label');
    final description = _requireNonEmptyString(json, 'description');
    return PulseIndexDimensionDefinition(
      label: label,
      description: description,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'label': label,
    'description': description,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseIndexDimensionDefinition &&
          other.label == label &&
          other.description == description);

  @override
  int get hashCode => Object.hash(label, description);
}

/// Confidence band `[low, high]` for one dimension, both endpoints 0..100 and
/// rounded to the nearest 5 with a minimum width of 5 points.
final class PulseIndexBand {
  final int low;
  final int high;

  const PulseIndexBand({required this.low, required this.high});

  /// Compact range label using an en dash, e.g. `"45–65"`.
  String format() => '$low\u2013$high';

  /// Accessibility-friendly spoken/semantics label.
  String formatSemantics() => '$low to $high out of 100';

  Map<String, Object?> toJson() => <String, Object?>{'low': low, 'high': high};

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseIndexBand && other.low == low && other.high == high);

  @override
  int get hashCode => Object.hash(low, high);

  @override
  String toString() => 'PulseIndexBand($low, $high)';
}

/// Published topic -> dimension weights plus the unknown-topic fallback vector.
///
/// Vectors only carry the three topic-driven dimensions; omitted dimensions
/// have weight 0. Every topic and fallback vector must contain non-negative
/// weights summing to 1.0 within [kPulseIndexWeightSumTolerance].
final class PulseIndexWeights {
  static const double sumTolerance = 1e-6;

  /// Fallback vector used for unknown/unmapped canonical topics.
  final Map<PulseIndexDimension, double> fallback;

  /// Per-topic weight vectors keyed by canonical topic ID.
  final Map<String, Map<PulseIndexDimension, double>> topics;

  PulseIndexWeights({
    required Map<PulseIndexDimension, double> fallback,
    required Map<String, Map<PulseIndexDimension, double>> topics,
  }) : fallback = Map<PulseIndexDimension, double>.unmodifiable(fallback),
       topics = Map<String, Map<PulseIndexDimension, double>>.unmodifiable({
         for (final entry in topics.entries)
           entry.key: Map<PulseIndexDimension, double>.unmodifiable(
             entry.value,
           ),
       });

  factory PulseIndexWeights.fromJson(Map<String, Object?> json) {
    final allowedTopLevel = <String>{'fallback', 'topics'};
    for (final key in json.keys) {
      if (!allowedTopLevel.contains(key)) {
        throw PulseException(
          PulseErrorCode.invalidPayload,
          'Unknown pulse index weights field "$key".',
        );
      }
    }
    if (!json.containsKey('fallback') || !json.containsKey('topics')) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Pulse index weights require "fallback" and "topics" objects.',
      );
    }

    final fallback = _parseWeightVector(
      json['fallback'],
      'weights.fallback',
      requireAllTopicDriven: true,
    );
    final rawTopics = _asStringKeyMap(json['topics'], 'weights.topics');
    final topics = <String, Map<PulseIndexDimension, double>>{};
    for (final entry in rawTopics.entries) {
      if (entry.key.trim().isEmpty) {
        throw const PulseException(
          PulseErrorCode.invalidPayload,
          'Pulse index topic weight keys must not be empty.',
        );
      }
      topics[entry.key] = _parseWeightVector(
        entry.value,
        'weights.topics.${entry.key}',
      );
    }

    return PulseIndexWeights(fallback: fallback, topics: topics);
  }

  /// Returns the weight vector for canonical [topicId], falling back to the
  /// equal-split fallback vector for unknown topics.
  Map<PulseIndexDimension, double> weightForTopic(String topicId) {
    return topics[topicId] ?? fallback;
  }

  /// Weight of [dimension] for [topicId] (0 when omitted from the vector).
  double weightFor(String topicId, PulseIndexDimension dimension) {
    return weightForTopic(topicId)[dimension] ?? 0.0;
  }

  Map<String, Object?> toJson() {
    Map<String, Object?> vectorToJson(Map<PulseIndexDimension, double> vector) {
      return <String, Object?>{
        for (final dimension in PulseIndexDimension.topicDriven)
          if (vector.containsKey(dimension))
            dimension.wireKey: vector[dimension],
      };
    }

    return <String, Object?>{
      'fallback': vectorToJson(fallback),
      'topics': <String, Object?>{
        for (final entry in topics.entries)
          entry.key: vectorToJson(entry.value),
      },
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseIndexWeights &&
          _weightVectorEquals(other.fallback, fallback) &&
          _stringKeyedVectorsEqual(other.topics, topics));

  @override
  int get hashCode {
    final sortedTopicKeys = topics.keys.toList(growable: false)..sort();
    return Object.hash(
      _weightVectorHash(fallback),
      Object.hashAll(
        sortedTopicKeys.map(
          (key) => Object.hash(key, _weightVectorHash(topics[key]!)),
        ),
      ),
    );
  }
}

Map<PulseIndexDimension, double> _parseWeightVector(
  Object? raw,
  String label, {
  bool requireAllTopicDriven = false,
}) {
  final map = _asStringKeyMap(raw, label);
  if (map.isEmpty) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Weight vector "$label" must not be empty.',
    );
  }

  final allowedKeys = <String>{
    for (final dimension in PulseIndexDimension.topicDriven) dimension.wireKey,
  };
  final parsed = <PulseIndexDimension, double>{};
  var sum = 0.0;
  for (final entry in map.entries) {
    if (!allowedKeys.contains(entry.key)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Unknown or non-topic-driven dimension "${entry.key}" in "$label".',
      );
    }
    final value = entry.value;
    if (value is! num || !value.isFinite || value < 0) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Invalid weight for "${entry.key}" in "$label".',
      );
    }
    final doubleValue = value.toDouble();
    parsed[PulseIndexDimension.parse(entry.key)] = doubleValue;
    sum += doubleValue;
  }

  // SQL `pulse_index_weights_valid` requires the fallback vector to carry
  // exactly the three topic-driven keys; topic vectors may be sparse.
  if (requireAllTopicDriven &&
      map.length != PulseIndexDimension.topicDriven.length) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Weight vector "$label" must contain exactly connection, '
      'expressed_strain, and agency_hopefulness.',
    );
  }

  if ((sum - 1.0).abs() > PulseIndexWeights.sumTolerance) {
    throw PulseException(
      PulseErrorCode.invalidPayload,
      'Weight vector "$label" must sum to 1.0 within '
      '${PulseIndexWeights.sumTolerance} (got $sum).',
    );
  }
  return parsed;
}

bool _weightVectorEquals(
  Map<PulseIndexDimension, double> left,
  Map<PulseIndexDimension, double> right,
) {
  if (left.length != right.length) return false;
  for (final entry in left.entries) {
    if (!right.containsKey(entry.key) || right[entry.key] != entry.value) {
      return false;
    }
  }
  return true;
}

bool _stringKeyedVectorsEqual(
  Map<String, Map<PulseIndexDimension, double>> left,
  Map<String, Map<PulseIndexDimension, double>> right,
) {
  if (left.length != right.length) return false;
  for (final entry in left.entries) {
    final other = right[entry.key];
    if (other == null || !_weightVectorEquals(entry.value, other)) {
      return false;
    }
  }
  return true;
}

int _weightVectorHash(Map<PulseIndexDimension, double> vector) =>
    Object.hashAll(
      PulseIndexDimension.topicDriven.map(
        (dimension) => Object.hash(dimension, vector[dimension]),
      ),
    );

/// Normalizes a non-negative weight map to sum to 1.0.
///
/// Rejects empty maps, negative/NaN/infinite values, and zero-sum maps with
/// [PulseErrorCode.invalidPayload].
Map<String, double> pulseIndexNormalizeWeights(Map<String, double> weights) {
  if (weights.isEmpty) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Weights must not be empty.',
    );
  }
  var total = 0.0;
  for (final entry in weights.entries) {
    final value = entry.value;
    if (!value.isFinite || value < 0) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Weight for "${entry.key}" must be finite and non-negative.',
      );
    }
    total += value;
  }
  if (total <= 0) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Weight sum must be greater than zero.',
    );
  }
  return Map<String, double>.unmodifiable(<String, double>{
    for (final entry in weights.entries) entry.key: entry.value / total,
  });
}

/// Returns the weight vector for canonical [topicId], falling back to the
/// published fallback vector for unknown/unmapped topics.
Map<PulseIndexDimension, double> pulseIndexWeightForTopic(
  PulseIndexWeights weights,
  String topicId,
) {
  return weights.weightForTopic(topicId);
}

/// Rounds [value] to the nearest multiple of 5.
///
/// By default the value is clamped to the 0..100 score range first. Pass
/// `clampToScoreRange: false` for unclamped counts such as contributor counts.
int pulseIndexRoundNearest5(num value, {bool clampToScoreRange = true}) {
  if (!value.isFinite) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'Cannot round a non-finite value.',
    );
  }
  var working = value.toDouble();
  if (clampToScoreRange) {
    working = working.clamp(0.0, 100.0).toDouble();
  }
  return (working / kPulseIndexRoundingStep).round() * kPulseIndexRoundingStep;
}

/// Rounded mean of contributor 0..100 dimension scores (empty -> 0).
int pulseIndexRoundedMeanScore(Iterable<double> scores) {
  final list = scores.toList(growable: false);
  if (list.isEmpty) return 0;
  var sum = 0.0;
  for (final score in list) {
    if (!score.isFinite) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Contributor scores must be finite.',
      );
    }
    sum += score;
  }
  return pulseIndexRoundNearest5(sum / list.length);
}

/// Computes the 95% contributor-level confidence band per ADR 016:
/// `mean ± 1.96 * stddev_samp(scores) / sqrt(k)`, clipped to `[0, 100]`,
/// endpoints rounded to the nearest 5, and minimum band width 5 expanding the
/// high endpoint first then the low endpoint within `[0, 100]`.
///
/// Deterministic edge handling: an empty score list uses mean 0, and a single
/// score uses that score with zero standard deviation; both then take the
/// minimum-width expansion.
PulseIndexBand pulseIndexConfidenceBand(Iterable<double> scores) {
  final list = scores.toList(growable: false);
  for (final score in list) {
    if (!score.isFinite) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Contributor scores must be finite.',
      );
    }
  }
  final k = list.length;

  final double mean;
  final double standardDeviation;
  if (k == 0) {
    mean = 0.0;
    standardDeviation = 0.0;
  } else {
    var sum = 0.0;
    for (final score in list) {
      sum += score;
    }
    mean = sum / k;
    if (k < 2) {
      standardDeviation = 0.0;
    } else {
      var squaredDeviations = 0.0;
      for (final score in list) {
        final deviation = score - mean;
        squaredDeviations += deviation * deviation;
      }
      standardDeviation = math.sqrt(squaredDeviations / (k - 1));
    }
  }

  final halfWidth = k < 2
      ? 0.0
      : kPulseIndexConfidenceZ * standardDeviation / math.sqrt(k);
  final lowRaw = (mean - halfWidth).clamp(0.0, 100.0).toDouble();
  final highRaw = (mean + halfWidth).clamp(0.0, 100.0).toDouble();

  var low = pulseIndexRoundNearest5(lowRaw);
  var high = pulseIndexRoundNearest5(highRaw);
  if (high - low < kPulseIndexMinBandWidth) {
    final deficit = kPulseIndexMinBandWidth - (high - low);
    final expandedHigh = math.min(100, high + deficit);
    final usedByHigh = expandedHigh - high;
    final remaining = deficit - usedByHigh;
    final expandedLow = math.max(0, low - remaining);
    low = expandedLow;
    high = expandedHigh;
  }
  return PulseIndexBand(low: low, high: high);
}

/// Versioned Collective Wellbeing Index method definition
/// (`public.pulse_index_methods` row).
final class PulseIndexMethod {
  final String version;
  final Map<PulseIndexDimension, PulseIndexDimensionDefinition> dimensions;
  final PulseIndexWeights weights;
  final String confidenceMethod;
  final String rationale;
  final bool active;
  final DateTime publishedAt;

  const PulseIndexMethod({
    required this.version,
    required this.dimensions,
    required this.weights,
    required this.confidenceMethod,
    required this.rationale,
    required this.active,
    required this.publishedAt,
  });

  factory PulseIndexMethod.fromJson(Map<String, Object?> json) {
    final version = _requireNonEmptyString(json, 'version');
    final dimensions = _parseDimensionDefinitions(json['dimensions_json']);
    final rawWeights = _asStringKeyMap(json['weights_json'], 'weights_json');
    final weights = PulseIndexWeights.fromJson(rawWeights);
    final confidenceMethod = _requireNonEmptyString(json, 'confidence_method');
    final rationale = _requireNonEmptyString(json, 'rationale');
    final active = _requireBool(json, 'active');
    final publishedAt = _requireUtcTimestamp(json, 'published_at');
    return PulseIndexMethod(
      version: version,
      dimensions:
          Map<PulseIndexDimension, PulseIndexDimensionDefinition>.unmodifiable(
            dimensions,
          ),
      weights: weights,
      confidenceMethod: confidenceMethod,
      rationale: rationale,
      active: active,
      publishedAt: publishedAt,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'dimensions_json': <String, Object?>{
      for (final dimension in PulseIndexDimension.values)
        dimension.wireKey: dimensions[dimension]!.toJson(),
    },
    'weights_json': weights.toJson(),
    'confidence_method': confidenceMethod,
    'rationale': rationale,
    'active': active,
    'published_at': publishedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PulseIndexMethod) return false;
    if (other.version != version ||
        other.weights != weights ||
        other.confidenceMethod != confidenceMethod ||
        other.rationale != rationale ||
        other.active != active ||
        other.publishedAt != publishedAt ||
        other.dimensions.length != dimensions.length) {
      return false;
    }
    for (final dimension in PulseIndexDimension.values) {
      if (other.dimensions[dimension] != dimensions[dimension]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    version,
    Object.hashAll(
      PulseIndexDimension.values.map((d) => Object.hash(d, dimensions[d])),
    ),
    weights,
    confidenceMethod,
    rationale,
    active,
    publishedAt,
  );
}

/// One published Collective Wellbeing Index snapshot row
/// (`public.pulse_index_snapshots` row).
final class PulseIndexSnapshot {
  final String id;
  final String periodKey;
  final String regionCode;
  final Map<PulseIndexDimension, int> dimensions;
  final String weightsVersion;
  final PulseIndexWeights weights;
  final Map<PulseIndexDimension, PulseIndexBand> confidenceBands;
  final int contributorCountRounded;
  final DateTime publishedAt;

  const PulseIndexSnapshot({
    required this.id,
    required this.periodKey,
    required this.regionCode,
    required this.dimensions,
    required this.weightsVersion,
    required this.weights,
    required this.confidenceBands,
    required this.contributorCountRounded,
    required this.publishedAt,
  });

  factory PulseIndexSnapshot.fromJson(Map<String, Object?> json) {
    final id = _requireNonEmptyString(json, 'id');
    final periodKey = _requireNonEmptyString(json, 'period_key');
    if (!_isValidIsoWeekKey(periodKey)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Snapshot period_key must be a valid ISO week YYYY-Www: "$periodKey".',
      );
    }
    final regionCode = _requireNonEmptyString(json, 'region_code');
    if (!_isValidRegionCode(regionCode)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Snapshot region_code must be GLOBAL or a non-ZZ two-letter '
        'country code: "$regionCode".',
      );
    }
    final dimensions = _parseDimensionScores(json['dimensions_json']);
    final weightsVersion = _requireNonEmptyString(json, 'weights_version');
    final rawWeights = _asStringKeyMap(json['weights_json'], 'weights_json');
    final weights = PulseIndexWeights.fromJson(rawWeights);
    final confidenceBands = _parseConfidenceBands(
      json['confidence_bands_json'],
    );
    final contributorCountRounded = _requireInt(
      json,
      'contributor_count_rounded',
    );
    if (contributorCountRounded < kPulseIndexMinK ||
        contributorCountRounded % kPulseIndexRoundingStep != 0) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'contributor_count_rounded must be >= $kPulseIndexMinK and a multiple '
        'of $kPulseIndexRoundingStep (got $contributorCountRounded).',
      );
    }
    final publishedAt = _requireUtcTimestamp(json, 'published_at');

    return PulseIndexSnapshot(
      id: id,
      periodKey: periodKey,
      regionCode: regionCode,
      dimensions: dimensions,
      weightsVersion: weightsVersion,
      weights: weights,
      confidenceBands: confidenceBands,
      contributorCountRounded: contributorCountRounded,
      publishedAt: publishedAt,
    );
  }

  /// Convenience accessor for the echoed weights JSON structure.
  Map<String, Object?> get weightsJson => weights.toJson();

  int dimensionScore(PulseIndexDimension dimension) => dimensions[dimension]!;

  PulseIndexBand bandFor(PulseIndexDimension dimension) =>
      confidenceBands[dimension]!;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'period_key': periodKey,
    'region_code': regionCode,
    'dimensions_json': <String, Object?>{
      for (final dimension in PulseIndexDimension.values)
        dimension.wireKey: dimensions[dimension],
    },
    'weights_version': weightsVersion,
    'weights_json': weights.toJson(),
    'confidence_bands_json': <String, Object?>{
      for (final dimension in PulseIndexDimension.values)
        dimension.wireKey: confidenceBands[dimension]!.toJson(),
    },
    'contributor_count_rounded': contributorCountRounded,
    'published_at': publishedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! PulseIndexSnapshot) return false;
    if (other.id != id ||
        other.periodKey != periodKey ||
        other.regionCode != regionCode ||
        other.weightsVersion != weightsVersion ||
        other.weights != weights ||
        other.contributorCountRounded != contributorCountRounded ||
        other.publishedAt != publishedAt ||
        other.dimensions.length != dimensions.length ||
        other.confidenceBands.length != confidenceBands.length) {
      return false;
    }
    for (final dimension in PulseIndexDimension.values) {
      if (other.dimensions[dimension] != dimensions[dimension]) return false;
      if (other.confidenceBands[dimension] != confidenceBands[dimension]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    id,
    periodKey,
    regionCode,
    Object.hashAll(
      PulseIndexDimension.values.map((d) => Object.hash(d, dimensions[d])),
    ),
    weightsVersion,
    weights,
    Object.hashAll(
      PulseIndexDimension.values.map((d) => Object.hash(d, confidenceBands[d])),
    ),
    contributorCountRounded,
    publishedAt,
  );
}

Map<PulseIndexDimension, PulseIndexDimensionDefinition>
_parseDimensionDefinitions(Object? raw) {
  final map = _asStringKeyMap(raw, 'dimensions_json');
  if (map.length != PulseIndexDimension.values.length) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'dimensions_json must contain exactly the four index dimensions.',
    );
  }
  final parsed = <PulseIndexDimension, PulseIndexDimensionDefinition>{};
  for (final dimension in PulseIndexDimension.values) {
    final entry = map[dimension.wireKey];
    if (entry == null) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'dimensions_json is missing "${dimension.wireKey}".',
      );
    }
    parsed[dimension] = PulseIndexDimensionDefinition.fromJson(
      _asStringKeyMap(entry, 'dimensions_json.${dimension.wireKey}'),
    );
  }
  return parsed;
}

Map<PulseIndexDimension, int> _parseDimensionScores(Object? raw) {
  final map = _asStringKeyMap(raw, 'dimensions_json');
  if (map.length != PulseIndexDimension.values.length) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'dimensions_json must contain exactly the four index dimensions.',
    );
  }
  final parsed = <PulseIndexDimension, int>{};
  for (final dimension in PulseIndexDimension.values) {
    if (!map.containsKey(dimension.wireKey)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'dimensions_json is missing "${dimension.wireKey}".',
      );
    }
    final value = map[dimension.wireKey];
    if (value is! int ||
        value < 0 ||
        value > 100 ||
        value % kPulseIndexRoundingStep != 0) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'dimensions_json.${dimension.wireKey} must be an integer multiple of '
        '$kPulseIndexRoundingStep in 0..100.',
      );
    }
    parsed[dimension] = value;
  }
  return Map<PulseIndexDimension, int>.unmodifiable(parsed);
}

Map<PulseIndexDimension, PulseIndexBand> _parseConfidenceBands(Object? raw) {
  final map = _asStringKeyMap(raw, 'confidence_bands_json');
  if (map.length != PulseIndexDimension.values.length) {
    throw const PulseException(
      PulseErrorCode.invalidPayload,
      'confidence_bands_json must contain exactly the four index dimensions.',
    );
  }
  final parsed = <PulseIndexDimension, PulseIndexBand>{};
  for (final dimension in PulseIndexDimension.values) {
    if (!map.containsKey(dimension.wireKey)) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'confidence_bands_json is missing "${dimension.wireKey}".',
      );
    }
    final bandMap = _asStringKeyMap(
      map[dimension.wireKey],
      'confidence_bands_json.${dimension.wireKey}',
    );
    if (bandMap.length != 2 ||
        !bandMap.containsKey('low') ||
        !bandMap.containsKey('high')) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'confidence_bands_json.${dimension.wireKey} must have low and high.',
      );
    }
    final low = bandMap['low'];
    final high = bandMap['high'];
    if (low is! int ||
        high is! int ||
        low < 0 ||
        low > 100 ||
        high < 0 ||
        high > 100 ||
        low % kPulseIndexRoundingStep != 0 ||
        high % kPulseIndexRoundingStep != 0 ||
        low > high ||
        high - low < kPulseIndexMinBandWidth) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'confidence_bands_json.${dimension.wireKey} must be multiples of '
        '$kPulseIndexRoundingStep in 0..100 with low <= high and width >= '
        '$kPulseIndexMinBandWidth.',
      );
    }
    parsed[dimension] = PulseIndexBand(low: low, high: high);
  }
  return Map<PulseIndexDimension, PulseIndexBand>.unmodifiable(parsed);
}

/// Bundled v1 Collective Wellbeing Index method mirroring the SQL seed in
/// `supabase/migrations/20261231000002_pulse_index.sql`. Used offline or when
/// the remote method row is unavailable/erroring.
final PulseIndexMethod kPulseIndexMethodV1 = PulseIndexMethod(
  version: kPulseIndexMethodV1Version,
  dimensions:
      Map<PulseIndexDimension, PulseIndexDimensionDefinition>.unmodifiable(
        <PulseIndexDimension, PulseIndexDimensionDefinition>{
          for (final dimension in PulseIndexDimension.values)
            dimension: PulseIndexDimensionDefinition(
              label: dimension.label,
              description: dimension.description,
            ),
        },
      ),
  weights: PulseIndexWeights(
    fallback: const <PulseIndexDimension, double>{
      PulseIndexDimension.connection: 0.3333333333,
      PulseIndexDimension.expressedStrain: 0.3333333333,
      PulseIndexDimension.agencyHopefulness: 0.3333333334,
    },
    topics: const <String, Map<PulseIndexDimension, double>>{
      'relationships': <PulseIndexDimension, double>{
        PulseIndexDimension.connection: 1.0,
      },
      'community': <PulseIndexDimension, double>{
        PulseIndexDimension.connection: 0.7,
        PulseIndexDimension.agencyHopefulness: 0.3,
      },
      'mental-health': <PulseIndexDimension, double>{
        PulseIndexDimension.expressedStrain: 0.6,
        PulseIndexDimension.agencyHopefulness: 0.4,
      },
      'work-purpose': <PulseIndexDimension, double>{
        PulseIndexDimension.agencyHopefulness: 0.6,
        PulseIndexDimension.expressedStrain: 0.4,
      },
      'habits-growth': <PulseIndexDimension, double>{
        PulseIndexDimension.agencyHopefulness: 0.8,
        PulseIndexDimension.connection: 0.2,
      },
      'rest-balance': <PulseIndexDimension, double>{
        PulseIndexDimension.agencyHopefulness: 0.5,
        PulseIndexDimension.expressedStrain: 0.5,
      },
      'health': <PulseIndexDimension, double>{
        PulseIndexDimension.expressedStrain: 0.5,
        PulseIndexDimension.agencyHopefulness: 0.5,
      },
      'identity': <PulseIndexDimension, double>{
        PulseIndexDimension.agencyHopefulness: 0.6,
        PulseIndexDimension.connection: 0.4,
      },
      'society-culture': <PulseIndexDimension, double>{
        PulseIndexDimension.connection: 0.6,
        PulseIndexDimension.agencyHopefulness: 0.4,
      },
      'economy': <PulseIndexDimension, double>{
        PulseIndexDimension.expressedStrain: 0.7,
        PulseIndexDimension.agencyHopefulness: 0.3,
      },
      'climate': <PulseIndexDimension, double>{
        PulseIndexDimension.expressedStrain: 0.5,
        PulseIndexDimension.agencyHopefulness: 0.5,
      },
      'technology': <PulseIndexDimension, double>{
        PulseIndexDimension.expressedStrain: 0.4,
        PulseIndexDimension.connection: 0.3,
        PulseIndexDimension.agencyHopefulness: 0.3,
      },
    },
  ),
  confidenceMethod: kPulseIndexConfidenceMethodV1,
  rationale:
      'Self-selected sample of app users; not prevalence, diagnosis, or '
      'clinical advice. Scores are contributor-equal aggregates over complete '
      'UTC ISO weeks, published only for GLOBAL and countries with at least '
      '20 distinct contributors, rounded to the nearest 5, with 95% '
      'contributor-level confidence bands.',
  active: true,
  publishedAt: DateTime.utc(2026, 12, 30),
);
