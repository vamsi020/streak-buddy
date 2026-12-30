import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';

Map<String, Object?> _loadFixture() {
  final decoded = jsonDecode(
    File('test/fixtures/pulse_index_vectors.json').readAsStringSync(),
  );
  return (decoded as Map).cast<String, Object?>();
}

Map<String, Object?> _deepCopyMap(Object? value) {
  final decoded = jsonDecode(jsonEncode(value));
  return (decoded as Map).cast<String, Object?>();
}

void _applyMutation(Map<String, Object?> root, Map<Object?, Object?> mutation) {
  final deletePath = mutation['delete'];
  if (deletePath is List) {
    final path = deletePath.cast<String>();
    Object? current = root;
    for (var i = 0; i < path.length - 1; i++) {
      current = (current! as Map)[path[i]];
    }
    ((current! as Map)).remove(path.last);
    return;
  }

  final path = (mutation['path'] as List).cast<String>();
  Object? current = root;
  for (var i = 0; i < path.length - 1; i++) {
    current = (current! as Map)[path[i]];
  }
  ((current! as Map))[path.last] = mutation['value'];
}

void _expectInvalidPayload(void Function() action, String reason) {
  expect(
    action,
    throwsA(
      isA<PulseException>().having(
        (error) => error.code,
        'code',
        PulseErrorCode.invalidPayload,
      ),
    ),
    reason: reason,
  );
}

Map<PulseIndexDimension, double> _writingVectorForTopics(
  PulseIndexWeights weights,
  Iterable<Object?> rawTopics,
) {
  final topics = rawTopics.whereType<String>().toList(growable: false);
  if (topics.isEmpty) {
    return Map<PulseIndexDimension, double>.unmodifiable(weights.fallback);
  }
  final sums = <PulseIndexDimension, double>{
    for (final dimension in PulseIndexDimension.topicDriven) dimension: 0.0,
  };
  for (final topic in topics) {
    final vector = pulseIndexWeightForTopic(weights, topic);
    for (final dimension in PulseIndexDimension.topicDriven) {
      sums[dimension] = sums[dimension]! + (vector[dimension] ?? 0.0);
    }
  }
  return <PulseIndexDimension, double>{
    for (final dimension in PulseIndexDimension.topicDriven)
      dimension: sums[dimension]! / topics.length,
  };
}

List<List<Object?>> _contributorWritings(Map<Object?, Object?> contributor) {
  final rawWritings = contributor['writings'];
  if (rawWritings is List) {
    return <List<Object?>>[
      for (final writing in rawWritings)
        if (writing is List) writing.cast<Object?>() else const <Object?>[],
    ];
  }
  final rawTopics = contributor['topics'];
  if (rawTopics is List) {
    return <List<Object?>>[rawTopics.cast<Object?>()];
  }
  return const <List<Object?>>[];
}

Map<PulseIndexDimension, double> _contributorVectorForWritings(
  PulseIndexWeights weights,
  List<List<Object?>> writings,
) {
  if (writings.isEmpty) {
    return <PulseIndexDimension, double>{
      for (final dimension in PulseIndexDimension.topicDriven) dimension: 0.0,
    };
  }
  final writingVectors = writings
      .map((topics) => _writingVectorForTopics(weights, topics))
      .toList(growable: false);
  return <PulseIndexDimension, double>{
    for (final dimension in PulseIndexDimension.topicDriven)
      dimension:
          writingVectors.fold<double>(
            0.0,
            (sum, vector) => sum + (vector[dimension] ?? 0.0),
          ) /
          writingVectors.length,
  };
}

void main() {
  final fixture = _loadFixture();
  final methodFixture = (fixture['method_v1'] as Map).cast<String, Object?>();
  final weightsFixture = (methodFixture['weights_json'] as Map)
      .cast<String, Object?>();

  group('PulseIndexDimension', () {
    test(
      'wire keys, labels, descriptions, and topic-driven flags are frozen',
      () {
        expect(PulseIndexDimension.values, hasLength(4));
        expect(PulseIndexDimension.consistency.wireKey, 'consistency');
        expect(PulseIndexDimension.connection.wireKey, 'connection');
        expect(PulseIndexDimension.expressedStrain.wireKey, 'expressed_strain');
        expect(
          PulseIndexDimension.agencyHopefulness.wireKey,
          'agency_hopefulness',
        );

        expect(PulseIndexDimension.consistency.label, 'Consistency');
        expect(PulseIndexDimension.connection.label, 'Connection');
        expect(PulseIndexDimension.expressedStrain.label, 'Expressed strain');
        expect(
          PulseIndexDimension.agencyHopefulness.label,
          'Agency & hopefulness',
        );

        expect(PulseIndexDimension.consistency.isTopicDriven, isFalse);
        expect(PulseIndexDimension.connection.isTopicDriven, isTrue);
        expect(PulseIndexDimension.expressedStrain.isTopicDriven, isTrue);
        expect(PulseIndexDimension.agencyHopefulness.isTopicDriven, isTrue);
        expect(PulseIndexDimension.topicDriven, <PulseIndexDimension>[
          PulseIndexDimension.connection,
          PulseIndexDimension.expressedStrain,
          PulseIndexDimension.agencyHopefulness,
        ]);
        for (final dimension in PulseIndexDimension.values) {
          expect(dimension.description, isNotEmpty);
          expect(PulseIndexDimension.parse(dimension.wireKey), dimension);
        }
        _expectInvalidPayload(
          () => PulseIndexDimension.parse('stability'),
          'unknown dimension',
        );
      },
    );
  });

  group('PulseIndexBand', () {
    test('formats compact range and semantics labels', () {
      const band = PulseIndexBand(low: 45, high: 65);
      expect(band.format(), '45\u201365');
      expect(band.formatSemantics(), '45 to 65 out of 100');
      expect(band.toJson(), <String, Object?>{'low': 45, 'high': 65});
    });
  });

  group('PulseIndexMethod v1', () {
    test('bundled constant mirrors the shared fixture and SQL seed', () {
      final parsed = PulseIndexMethod.fromJson(methodFixture);
      expect(kPulseIndexMethodV1, parsed);
      expect(kPulseIndexMethodV1.version, kPulseIndexMethodV1Version);
      expect(kPulseIndexMethodV1.version, 'v1');
      expect(
        kPulseIndexMethodV1.confidenceMethod,
        kPulseIndexConfidenceMethodV1,
      );
      expect(kPulseIndexMethodV1.active, isTrue);
      expect(kPulseIndexMethodV1.publishedAt, DateTime.utc(2026, 12, 30));
      expect(kPulseIndexMethodV1.publishedAt.isUtc, isTrue);
      expect(kPulseIndexMethodV1.rationale, isNotEmpty);
      expect(kPulseIndexMethodV1.dimensions, hasLength(4));
      for (final dimension in PulseIndexDimension.values) {
        final definition = kPulseIndexMethodV1.dimensions[dimension]!;
        expect(definition.label, dimension.label);
        expect(definition.description, dimension.description);
      }

      expect(kPulseIndexMethodV1.weights.toJson(), weightsFixture);
      expect(kPulseIndexMethodV1.weights.topics, hasLength(12));
      for (final entry in kPulseIndexMethodV1.weights.topics.entries) {
        final sum = entry.value.values.fold<double>(0, (a, b) => a + b);
        expect(
          (sum - 1.0).abs(),
          lessThanOrEqualTo(PulseIndexWeights.sumTolerance),
          reason: 'topic ${entry.key} weights sum to 1',
        );
        for (final weight in entry.value.values) {
          expect(weight, greaterThanOrEqualTo(0));
        }
      }
      final fallbackSum = kPulseIndexMethodV1.weights.fallback.values
          .fold<double>(0, (a, b) => a + b);
      expect((fallbackSum - 1.0).abs(), lessThanOrEqualTo(1e-6));
    });

    test('toJson/fromJson round-trips losslessly', () {
      final encoded = kPulseIndexMethodV1.toJson();
      final reencoded = _deepCopyMap(encoded);
      final parsed = PulseIndexMethod.fromJson(reencoded);
      expect(parsed, kPulseIndexMethodV1);
      expect(parsed.dimensions, kPulseIndexMethodV1.dimensions);
      expect(parsed.weights, kPulseIndexMethodV1.weights);
    });

    test(
      'reordered weights_json.topics keys are equal with equal hashCode',
      () {
        final weightsJson = (methodFixture['weights_json'] as Map)
            .cast<String, Object?>();
        final topics = (weightsJson['topics'] as Map).cast<String, Object?>();
        final reorderedWeights = <String, Object?>{
          'topics': <String, Object?>{
            for (final key in topics.keys.toList(growable: false).reversed)
              key: topics[key],
          },
          'fallback': weightsJson['fallback'],
        };

        final parsedWeights = PulseIndexWeights.fromJson(reorderedWeights);
        expect(parsedWeights, kPulseIndexMethodV1.weights);
        expect(parsedWeights.hashCode, kPulseIndexMethodV1.weights.hashCode);

        final methodRow = _deepCopyMap(methodFixture);
        methodRow['weights_json'] = reorderedWeights;
        final parsedMethod = PulseIndexMethod.fromJson(methodRow);
        expect(parsedMethod, kPulseIndexMethodV1);
        expect(parsedMethod.hashCode, kPulseIndexMethodV1.hashCode);
      },
    );

    test('rejects fallback weights missing a topic-driven dimension', () {
      final row = _deepCopyMap(methodFixture);
      final weightsJson = (row['weights_json'] as Map).cast<String, Object?>();
      weightsJson['fallback'] = <String, Object?>{
        'connection': 0.5,
        'expressed_strain': 0.5,
      };
      row['weights_json'] = weightsJson;
      _expectInvalidPayload(
        () => PulseIndexMethod.fromJson(row),
        'fallback must contain exactly the three topic-driven dimensions',
      );
    });

    test('rejects every invalid method vector', () {
      final invalidList = (fixture['invalid_methods'] as List).cast<Map>();
      expect(invalidList, isNotEmpty);
      for (final raw in invalidList) {
        final name = raw['name'] as String;
        final baseName = raw['base'] as String;
        expect(baseName, 'method_v1', reason: name);
        final row = _deepCopyMap(methodFixture);
        for (final mutation in (raw['mutations'] as List)) {
          _applyMutation(row, (mutation as Map).cast<Object?, Object?>());
        }
        _expectInvalidPayload(
          () => PulseIndexMethod.fromJson(row),
          'invalid method "$name"',
        );
      }
    });
  });

  group('weight helpers', () {
    test('pulseIndexNormalizeWeights normalizes valid and rejects invalid', () {
      final vectors = (fixture['normalize_weight_vectors'] as List).cast<Map>();
      expect(vectors, isNotEmpty);
      for (final raw in vectors) {
        final name = raw['name'] as String;
        final weights = <String, double>{
          for (final entry in (raw['weights'] as Map).entries)
            entry.key as String: (entry.value as num).toDouble(),
        };
        if (raw.containsKey('expected_error')) {
          _expectInvalidPayload(
            () => pulseIndexNormalizeWeights(weights),
            'normalize invalid "$name"',
          );
        } else {
          final normalized = pulseIndexNormalizeWeights(weights);
          final expected = (raw['expected'] as Map).cast<String, Object?>();
          expect(normalized.keys.toSet(), expected.keys.toSet(), reason: name);
          for (final entry in expected.entries) {
            expect(
              normalized[entry.key],
              closeTo((entry.value as num).toDouble(), 1e-12),
              reason: '$name/${entry.key}',
            );
          }
          final sum = normalized.values.fold<double>(0, (a, b) => a + b);
          expect(sum, closeTo(1.0, 1e-12), reason: name);
        }
      }
    });

    test('pulseIndexWeightForTopic returns topic vector or fallback', () {
      final weights = kPulseIndexMethodV1.weights;
      expect(
        pulseIndexWeightForTopic(weights, 'relationships'),
        <PulseIndexDimension, double>{PulseIndexDimension.connection: 1.0},
      );
      expect(
        pulseIndexWeightForTopic(weights, 'not-in-taxonomy'),
        weights.fallback,
      );
      expect(
        pulseIndexWeightForTopic(
          weights,
          'not-in-taxonomy',
        ).containsKey(PulseIndexDimension.consistency),
        isFalse,
      );
      expect(
        weights.weightFor('economy', PulseIndexDimension.expressedStrain),
        0.7,
      );
      expect(weights.weightFor('economy', PulseIndexDimension.connection), 0.0);
    });

    test('writing topic vectors match shared write vectors', () {
      final weights = kPulseIndexMethodV1.weights;
      final vectors = (fixture['write_vectors'] as List).cast<Map>();
      expect(vectors, isNotEmpty);
      for (final raw in vectors) {
        final name = raw['name'] as String;
        final topics = (raw['topics'] as List).cast<Object?>();
        final expectedVector = (raw['expected_vector'] as Map)
            .cast<String, Object?>();
        final expectedScores = (raw['expected_scores'] as Map)
            .cast<String, Object?>();

        final vector = _writingVectorForTopics(weights, topics);
        for (final dimension in PulseIndexDimension.topicDriven) {
          final mean = vector[dimension] ?? 0.0;
          expect(
            mean,
            closeTo(
              (expectedVector[dimension.wireKey] as num).toDouble(),
              1e-9,
            ),
            reason: 'write vector "$name" ${dimension.wireKey}',
          );
          expect(
            pulseIndexRoundNearest5(mean * 100),
            expectedScores[dimension.wireKey],
            reason: 'write score "$name" ${dimension.wireKey}',
          );
        }
      }
    });
  });

  group('scoring, rounding and confidence band parity', () {
    test('pulseIndexRoundNearest5 matches fixture and unclamped counts', () {
      final vectors = (fixture['rounding_vectors'] as List).cast<Map>();
      for (final raw in vectors) {
        final value = (raw['value'] as num).toDouble();
        expect(
          pulseIndexRoundNearest5(value),
          raw['expected'],
          reason: 'round score $value',
        );
      }
      expect(pulseIndexRoundNearest5(23, clampToScoreRange: false), 25);
      expect(pulseIndexRoundNearest5(22, clampToScoreRange: false), 20);
      expect(pulseIndexRoundNearest5(125, clampToScoreRange: false), 125);
    });

    test('pulseIndexRoundedMeanScore matches fixture', () {
      final vectors = (fixture['mean_score_vectors'] as List).cast<Map>();
      for (final raw in vectors) {
        final scores = (raw['scores'] as List)
            .map((value) => (value as num).toDouble())
            .toList();
        expect(
          pulseIndexRoundedMeanScore(scores),
          raw['expected'],
          reason: 'mean scores $scores',
        );
      }
    });

    test('pulseIndexConfidenceBand matches every fixture vector', () {
      final vectors = (fixture['band_vectors'] as List).cast<Map>();
      expect(vectors, isNotEmpty);
      for (final raw in vectors) {
        final scores = (raw['scores'] as List)
            .map((value) => (value as num).toDouble())
            .toList();
        final expected = (raw['expected'] as Map).cast<String, Object?>();
        final band = pulseIndexConfidenceBand(scores);
        expect(band.low, expected['low'], reason: '${raw['name']} low');
        expect(band.high, expected['high'], reason: '${raw['name']} high');
        expect(
          band.high - band.low,
          greaterThanOrEqualTo(kPulseIndexMinBandWidth),
          reason: '${raw['name']} minimum width',
        );
      }
    });

    test(
      'scoring cases reproduce expected dimensions, bands and rounded k',
      () {
        final cases = (fixture['scoring_cases'] as List).cast<Map>();
        expect(cases, isNotEmpty);
        for (final raw in cases) {
          final name = raw['name'] as String;
          final contributors = (raw['contributors'] as List).cast<Map>();
          final expected = (raw['expected'] as Map).cast<String, Object?>();
          final expectedDimensions = (expected['dimensions_json'] as Map)
              .cast<String, Object?>();
          final expectedBands = (expected['confidence_bands_json'] as Map)
              .cast<String, Object?>();

          final contributorScores = <PulseIndexDimension, List<double>>{
            for (final dimension in PulseIndexDimension.topicDriven)
              dimension: <double>[],
          };
          final consistencyScores = <double>[];
          for (final contributor in contributors) {
            final contributorVector = _contributorVectorForWritings(
              kPulseIndexMethodV1.weights,
              _contributorWritings(contributor),
            );
            for (final dimension in PulseIndexDimension.topicDriven) {
              contributorScores[dimension]!.add(
                (contributorVector[dimension] ?? 0.0) * 100.0,
              );
            }
            consistencyScores.add(
              contributor['prior_active'] == true ? 100.0 : 0.0,
            );
          }

          expect(
            pulseIndexRoundedMeanScore(consistencyScores),
            expectedDimensions['consistency'],
            reason: '$name consistency score',
          );
          final consistencyBand = pulseIndexConfidenceBand(consistencyScores);
          expect(
            consistencyBand.toJson(),
            expectedBands['consistency'],
            reason: '$name consistency band',
          );
          for (final dimension in PulseIndexDimension.topicDriven) {
            final scores = contributorScores[dimension]!;
            expect(
              pulseIndexRoundedMeanScore(scores),
              expectedDimensions[dimension.wireKey],
              reason: '$name ${dimension.wireKey} score',
            );
            final band = pulseIndexConfidenceBand(scores);
            expect(
              band.toJson(),
              expectedBands[dimension.wireKey],
              reason: '$name ${dimension.wireKey} band',
            );
          }
          expect(
            pulseIndexRoundNearest5(
              contributors.length,
              clampToScoreRange: false,
            ),
            expected['contributor_count_rounded'],
            reason: '$name contributor count rounded',
          );
        }
      },
    );
  });

  group('PulseIndexSnapshot', () {
    test('parses every valid snapshot vector and round-trips', () {
      final snapshotVectors = (fixture['snapshot_vectors'] as Map)
          .cast<String, Object?>();
      final validList = (snapshotVectors['valid'] as List).cast<Map>();
      expect(validList, isNotEmpty);
      for (final raw in validList) {
        final name = raw['name'] as String;
        final row = (raw['row'] as Map).cast<String, Object?>();
        final snapshot = PulseIndexSnapshot.fromJson(row);
        expect(snapshot.publishedAt.isUtc, isTrue, reason: name);
        expect(snapshot.dimensions, hasLength(4), reason: name);
        expect(snapshot.confidenceBands, hasLength(4), reason: name);
        expect(
          snapshot.contributorCountRounded % kPulseIndexRoundingStep,
          0,
          reason: name,
        );
        expect(
          snapshot.contributorCountRounded,
          greaterThanOrEqualTo(kPulseIndexMinK),
          reason: name,
        );
        expect(snapshot.weights, kPulseIndexMethodV1.weights, reason: name);
        expect(snapshot.weightsJson, weightsFixture, reason: name);
        for (final dimension in PulseIndexDimension.values) {
          final band = snapshot.bandFor(dimension);
          expect(band.low, lessThanOrEqualTo(band.high), reason: name);
          expect(
            band.high - band.low,
            greaterThanOrEqualTo(kPulseIndexMinBandWidth),
            reason: name,
          );
        }

        final roundTripped = PulseIndexSnapshot.fromJson(
          _deepCopyMap(snapshot.toJson()),
        );
        expect(roundTripped, snapshot, reason: 'round-trip $name');
      }
    });

    test('rejects every invalid snapshot vector', () {
      final snapshotVectors = (fixture['snapshot_vectors'] as Map)
          .cast<String, Object?>();
      final validList = (snapshotVectors['valid'] as List).cast<Map>();
      final byName = <String, Map<String, Object?>>{
        for (final raw in validList)
          raw['name'] as String: (raw['row'] as Map).cast<String, Object?>(),
      };
      final invalidList = (snapshotVectors['invalid'] as List).cast<Map>();
      expect(invalidList, isNotEmpty);
      for (final raw in invalidList) {
        final name = raw['name'] as String;
        final baseName = raw['base'] as String;
        final row = _deepCopyMap(byName[baseName]);
        for (final mutation in (raw['mutations'] as List)) {
          _applyMutation(row, (mutation as Map).cast<Object?, Object?>());
        }
        _expectInvalidPayload(
          () => PulseIndexSnapshot.fromJson(row),
          'invalid snapshot "$name"',
        );
      }
    });
  });
}
