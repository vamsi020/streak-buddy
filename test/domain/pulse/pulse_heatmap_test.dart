import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';

Map<String, Object?> _loadFixture(String relativePath) {
  final file = File(relativePath);
  final decoded = jsonDecode(file.readAsStringSync());
  return (decoded as Map).cast<String, Object?>();
}

void main() {
  group('PulseHeatmapWindow', () {
    test('wire values, parse, and display labels are frozen', () {
      expect(PulseHeatmapWindow.sevenDays.wireValue, '7d');
      expect(PulseHeatmapWindow.thirtyDays.wireValue, '30d');
      expect(PulseHeatmapWindow.all.wireValue, 'all');

      expect(PulseHeatmapWindow.sevenDays.displayLabel, '7 days');
      expect(PulseHeatmapWindow.thirtyDays.displayLabel, '30 days');
      expect(PulseHeatmapWindow.all.displayLabel, 'All');
      expect(PulseHeatmapWindow.all.label, 'All');

      expect(PulseHeatmapWindow.parse('7d'), PulseHeatmapWindow.sevenDays);
      expect(PulseHeatmapWindow.parse('30d'), PulseHeatmapWindow.thirtyDays);
      expect(PulseHeatmapWindow.parse('all'), PulseHeatmapWindow.all);

      expect(
        () => PulseHeatmapWindow.parse('90d'),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
    });
  });

  group('pulse_heatmap_response_vectors.json parity', () {
    final fixture = _loadFixture(
      'test/fixtures/pulse_heatmap_response_vectors.json',
    );
    final contract = (fixture['contract'] as Map).cast<String, Object?>();

    test('frozen contract constants match the fixture', () {
      expect(kPulseHeatmapMinK, contract['min_k']);
      expect(kPulseHeatmapRoundingStep, contract['rounding_step']);
      expect(kPulseHeatmapRollupOrder, contract['rollup_order']);
      expect(kPulseHeatmapMaxTrendWeeks, contract['max_trend_weeks']);
      expect(kPulseHeatmapMaxTopRegions, contract['max_top_regions']);
      expect(kPulseHeatmapSuppressedCopy, contract['suppressed_copy']);
    });

    test('parses every valid response vector and preserves order', () {
      final validList = (fixture['valid_responses'] as List).cast<Map>();
      expect(validList, isNotEmpty);

      final seenValidNames = <String>{};
      for (final raw in validList) {
        final name = raw['name'] as String;
        seenValidNames.add(name);
        final request = (raw['request'] as Map).cast<String, Object?>();
        final responseJson = (raw['response'] as Map).cast<String, Object?>();
        final response = PulseHeatmapResponse.fromJson(responseJson);

        expect(
          raw['caller_country'],
          'IN',
          reason: 'valid response "$name" caller_country',
        );
        expect(
          response.window,
          PulseHeatmapWindow.parse(request['window'] as String),
          reason: 'valid response "$name" window',
        );
        expect(response.minK, kPulseHeatmapMinK, reason: name);
        expect(response.roundingStep, kPulseHeatmapRoundingStep, reason: name);
        expect(response.rollupOrder, kPulseHeatmapRollupOrder, reason: name);
        expect(response.approximateLocationDisclaimer, isTrue, reason: name);
        expect(response.generatedAt.isUtc, isTrue, reason: name);
        expect(
          response.hasDrilldown,
          responseJson.containsKey('trend') ||
              responseJson.containsKey('top_regions'),
          reason: 'valid response "$name" hasDrilldown',
        );
        expect(
          response.cells.every(
            (cell) => cell.periodKey == response.window.wireValue,
          ),
          isTrue,
          reason: 'valid response "$name" cell period keys match window',
        );

        final encoded = (jsonDecode(jsonEncode(response.toJson())) as Map)
            .cast<String, Object?>();
        final roundTripped = PulseHeatmapResponse.fromJson(encoded);
        expect(roundTripped, response, reason: 'round-trip "$name"');

        switch (name) {
          case 'heatmap_7d_base':
            expect(response.cells, hasLength(3));
            expect(response.suppressedNotice, isFalse);
            expect(response.trend, isEmpty);
            expect(response.topRegions, isEmpty);
            expect(response.hasDrilldown, isFalse);
            expect(encoded.containsKey('trend'), isFalse);
            expect(encoded.containsKey('top_regions'), isFalse);
          case 'heatmap_30d_topic_drilldown':
            expect(response.cells, hasLength(5));
            expect(response.suppressedNotice, isFalse);
            expect(response.trend, hasLength(12));
            expect(response.topRegions, hasLength(5));
            expect(response.hasDrilldown, isTrue);
            // Cells: caller country (IN region then IN country) first, then
            // remaining regions, region level before country, code ascending.
            expect(
              response.cells.map((cell) => cell.regionCode).toList(),
              <String>['IN-MH', 'IN', 'GB-LND', 'US-CA', 'US'],
            );
            expect(
              response.cells.map((cell) => cell.regionLevel).toList(),
              <PulseHeatmapRegionLevel>[
                PulseHeatmapRegionLevel.region,
                PulseHeatmapRegionLevel.country,
                PulseHeatmapRegionLevel.region,
                PulseHeatmapRegionLevel.region,
                PulseHeatmapRegionLevel.country,
              ],
            );
            expect(
              response.cells
                  .map(
                    (cell) =>
                        '${cell.contributorsRounded}/${cell.writingsRounded}',
                  )
                  .toList(),
              <String>['25/30', '20/20', '30/30', '20/20', '20/25'],
            );
            // Trend ordering from the wire is preserved.
            expect(response.trend.map((point) => point.periodKey).toList(), [
              for (var week = 39; week <= 50; week++)
                '2026-W${week.toString().padLeft(2, '0')}',
            ]);
            expect(response.trend.first.contributorsRounded, 20);
            expect(response.trend.last.writingsRounded, 20);
            // Top regions: contributors desc, region level before country,
            // region_code asc.
            expect(
              response.topRegions.map((region) => region.regionCode).toList(),
              <String>['GB-LND', 'IN-MH', 'US-CA', 'IN', 'US'],
            );
            expect(
              response.topRegions.map((region) => region.regionLevel).toList(),
              <PulseHeatmapRegionLevel>[
                PulseHeatmapRegionLevel.region,
                PulseHeatmapRegionLevel.region,
                PulseHeatmapRegionLevel.region,
                PulseHeatmapRegionLevel.country,
                PulseHeatmapRegionLevel.country,
              ],
            );
            expect(
              response.topRegions
                  .map(
                    (region) =>
                        '${region.contributorsRounded}/${region.writingsRounded}',
                  )
                  .toList(),
              <String>['30/30', '25/30', '20/20', '20/20', '20/25'],
            );
            for (final topRegion in response.topRegions) {
              final cell = response.cells.singleWhere(
                (cell) => cell.regionCode == topRegion.regionCode,
              );
              expect(cell.regionLevel, topRegion.regionLevel);
              expect(cell.contributorsRounded, topRegion.contributorsRounded);
              expect(cell.writingsRounded, topRegion.writingsRounded);
            }
            expect(encoded.containsKey('trend'), isTrue);
            expect(encoded.containsKey('top_regions'), isTrue);
          case 'heatmap_all_suppressed_empty':
            expect(response.cells, isEmpty);
            expect(response.suppressedNotice, isTrue);
            expect(response.trend, isEmpty);
            expect(response.topRegions, isEmpty);
            expect(response.hasDrilldown, isFalse);
            expect(encoded.containsKey('trend'), isFalse);
            expect(encoded.containsKey('top_regions'), isFalse);
          case 'heatmap_all_topic_suppressed_empty':
            expect(response.cells, isEmpty);
            expect(response.suppressedNotice, isTrue);
            expect(response.trend, isEmpty);
            expect(response.topRegions, isEmpty);
            expect(response.hasDrilldown, isTrue);
            expect(encoded.containsKey('trend'), isTrue);
            expect(encoded.containsKey('top_regions'), isTrue);
            expect(encoded['trend'], responseJson['trend']);
            expect(encoded['top_regions'], responseJson['top_regions']);
            expect(encoded['trend'], isEmpty);
            expect(encoded['top_regions'], isEmpty);
        }
      }

      expect(
        seenValidNames,
        containsAll(<String>[
          'heatmap_7d_base',
          'heatmap_30d_topic_drilldown',
          'heatmap_all_suppressed_empty',
          'heatmap_all_topic_suppressed_empty',
        ]),
      );
    });

    test('rejects every invalid response vector with invalid_payload', () {
      final invalidList = (fixture['invalid_responses'] as List).cast<Map>();
      expect(invalidList, isNotEmpty);

      final coveredNames = <String>{};
      for (final raw in invalidList) {
        final name = raw['name'] as String;
        coveredNames.add(name);
        final expectedCode = raw['expected_error_code'] as String;
        final responseJson = (raw['response'] as Map).cast<String, Object?>();
        expect(
          () => PulseHeatmapResponse.fromJson(responseJson),
          throwsA(
            isA<PulseException>().having((e) => e.code, 'code', expectedCode),
          ),
          reason: 'invalid response "$name"',
        );
      }

      expect(
        coveredNames,
        equals(<String>{
          'min_k_not_20',
          'rounding_step_not_5',
          'unrounded_contributors',
          'sub_threshold_contributors',
          'unrounded_writings',
          'wrong_rollup_order',
          'disclaimer_false',
          'invalid_region_level',
          'empty_topic_id',
          'empty_region_code',
          'non_utc_generated_at',
          'invalid_generated_at',
          'cell_period_mismatch',
          'too_many_trend_points',
          'too_many_top_regions',
          'duplicate_trend_period_key',
          'duplicate_top_region',
          'invalid_trend_period_key_format',
          'invalid_trend_period_key_week53_in_52_week_year',
          'sub_threshold_trend_contributors',
          'unrounded_trend_contributors',
          'sub_threshold_top_region',
          'sub_threshold_writings',
          'writings_below_contributors',
          'trend_writings_below_contributors',
          'top_region_writings_below_contributors',
        }),
      );
    });
  });

  group('pulse_suppression_vectors.json parity', () {
    final fixture = _loadFixture(
      'test/fixtures/pulse_suppression_vectors.json',
    );
    final contract = (fixture['contract'] as Map).cast<String, Object?>();

    test('contract constants and case invariants match ADR 011', () {
      expect(contract['min_k'], kPulseHeatmapMinK);
      expect(contract['rounding_step'], kPulseHeatmapRoundingStep);
      expect(contract['rollup_order'], kPulseHeatmapRollupOrder);

      final cases = (fixture['cases'] as List).cast<Map>();
      expect(cases, isNotEmpty);

      for (final raw in cases) {
        final name = raw['name'] as String;
        final contributors = raw['contributors'] as int;
        final writings = raw['writings'] as int;
        final expectedEmitted = raw['expected_emitted'] as bool;
        final expectedContributors =
            raw['expected_contributors_rounded'] as int?;
        final expectedWritings = raw['expected_writings_rounded'] as int?;

        expect(
          writings >= contributors,
          isTrue,
          reason: 'case "$name" writings >= contributors',
        );
        expect(
          contributors >= kPulseHeatmapMinK,
          expectedEmitted,
          reason: 'case "$name" threshold',
        );

        if (expectedEmitted) {
          expect(
            expectedContributors,
            _roundToNearestStep(contributors),
            reason: 'case "$name" contributor rounding',
          );
          expect(
            expectedWritings,
            _roundToNearestStep(writings),
            reason: 'case "$name" writing rounding',
          );
          expect(
            expectedWritings!,
            greaterThanOrEqualTo(expectedContributors!),
            reason: 'case "$name" rounded writings >= rounded contributors',
          );
        } else {
          expect(expectedContributors, isNull, reason: name);
          expect(expectedWritings, isNull, reason: name);
        }

        final rollupRaw = raw['rollup_from'];
        if (rollupRaw != null) {
          final rollupFrom = (rollupRaw as List).cast<Map>();
          final excluded =
              ((raw['excluded_emitted_regions'] as List?) ?? const <Object?>[])
                  .cast<Map>();
          expect(rollupFrom, isNotEmpty, reason: 'case "$name" rollup_from');
          expect(
            excluded,
            isNotEmpty,
            reason: 'case "$name" excluded_emitted_regions',
          );
          expect(
            _sumField(rollupFrom, 'contributors'),
            contributors,
            reason: 'case "$name" rollup_from contributors sum',
          );
          expect(
            _sumField(rollupFrom, 'writings'),
            writings,
            reason: 'case "$name" rollup_from writings sum',
          );
          final rollupCodes = rollupFrom
              .map((row) => row['region_code'] as String)
              .toSet();
          final excludedCodes = excluded
              .map((row) => row['region_code'] as String)
              .toSet();
          expect(
            rollupCodes.intersection(excludedCodes),
            isEmpty,
            reason: 'case "$name" emitted regions excluded from remainder',
          );
          final countryCode = raw['region_code'] as String;
          for (final code in <String>{...rollupCodes, ...excludedCodes}) {
            expect(
              code.startsWith('$countryCode-'),
              isTrue,
              reason: 'case "$name" region "$code" belongs to "$countryCode"',
            );
          }
          for (final row in excluded) {
            expect(
              row['contributors'] as int,
              greaterThanOrEqualTo(kPulseHeatmapMinK),
              reason: 'case "$name" excluded region would emit at k >= 20',
            );
          }
        }

        final aliasChainRaw = raw['alias_chain'];
        if (aliasChainRaw != null) {
          final chain = (aliasChainRaw as List).cast<String>();
          final canonicalId = raw['topic_id'] as String;
          expect(
            chain.length,
            greaterThanOrEqualTo(2),
            reason: 'case "$name" alias_chain length',
          );
          expect(
            chain.last,
            canonicalId,
            reason: 'case "$name" alias_chain ends at canonical topic_id',
          );
          final syncedAt = DateTime.utc(2026, 12, 30);
          final topics = <PulseTopic>[
            for (var i = 0; i < chain.length; i++)
              PulseTopic(
                id: chain[i],
                label: chain[i],
                active: i == chain.length - 1,
                aliasOf: i == chain.length - 1 ? null : chain[i + 1],
                version: i + 1,
                syncedAt: syncedAt,
              ),
          ];
          for (final id in chain) {
            expect(
              resolveCanonicalTopicId(id, topics),
              canonicalId,
              reason: 'case "$name" alias "$id" resolves to "$canonicalId"',
            );
          }
        }

        final breakdownRaw = raw['region_breakdown'];
        if (breakdownRaw != null) {
          final breakdown = (breakdownRaw as List).cast<Map>();
          final overlap = raw['overlap_contributors'] as int?;
          expect(breakdown, isNotEmpty, reason: 'case "$name" breakdown');
          expect(
            overlap,
            isNotNull,
            reason: 'case "$name" overlap_contributors',
          );
          final overlapCount = overlap!;
          expect(overlapCount, greaterThanOrEqualTo(0), reason: name);
          expect(
            _sumField(breakdown, 'contributors') - overlapCount,
            contributors,
            reason: 'case "$name" global distinct = breakdown sum - overlap',
          );
          expect(
            _sumField(breakdown, 'writings'),
            writings,
            reason: 'case "$name" global writings = breakdown writings sum',
          );
          for (final row in breakdown) {
            expect(
              overlapCount,
              lessThanOrEqualTo(row['contributors'] as int),
              reason: 'case "$name" overlap fits each region',
            );
          }
        }
      }

      final names = cases.map((c) => c['name'] as String).toSet();
      expect(
        names,
        containsAll(<String>[
          'subregion_k19_50_writings_suppressed',
          'region_k20_emitted',
          'region_k23_rounds_to_25',
          'country_remainder_12_plus_10_rounds_to_20',
          'merged_alias_contributor_counted_once',
          'global_trend_same_contributor_two_regions_counted_once',
        ]),
      );
    });
  });

  group('PulseHeatmap models', () {
    test('cell rejects invalid counts and window mismatch', () {
      Map<String, Object?> validCell() => <String, Object?>{
        'topic_id': 'climate',
        'region_code': 'IN-MH',
        'region_level': 'region',
        'period_key': '7d',
        'contributors_rounded': 20,
        'writings_rounded': 20,
      };

      final cell = PulseHeatmapCell.fromJson(
        validCell(),
        expectedPeriodKey: '7d',
      );
      expect(cell.regionLevel, PulseHeatmapRegionLevel.region);
      expect(cell.toJson(), validCell());

      expect(
        () => PulseHeatmapCell.fromJson(validCell(), expectedPeriodKey: '30d'),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );

      expect(
        () => PulseHeatmapCell.fromJson(
          validCell()..['region_level'] = 'subregion',
        ),
        throwsA(isA<PulseException>()),
      );
    });

    test('trend point requires a real ISO week key', () {
      Map<String, Object?> point(String periodKey) => <String, Object?>{
        'period_key': periodKey,
        'contributors_rounded': 20,
        'writings_rounded': 20,
      };

      expect(
        PulseHeatmapTrendPoint.fromJson(point('2026-W53')).periodKey,
        '2026-W53',
      );
      expect(
        PulseHeatmapTrendPoint.fromJson(point('2026-W01')).periodKey,
        '2026-W01',
      );
      for (final invalid in <String>[
        '2026-W00',
        '2025-W53',
        '2026-52',
        '2026-W99',
        '0000-W01',
      ]) {
        expect(
          () => PulseHeatmapTrendPoint.fromJson(point(invalid)),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
          reason: 'invalid ISO week "$invalid"',
        );
      }
    });

    test('cell rejects writings_rounded below contributors_rounded', () {
      final json = <String, Object?>{
        'topic_id': 'climate',
        'region_code': 'IN-MH',
        'region_level': 'region',
        'period_key': '7d',
        'contributors_rounded': 25,
        'writings_rounded': 20,
      };
      expect(
        () => PulseHeatmapCell.fromJson(json),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
    });

    test('rejects nested JSON maps containing non-string keys', () {
      final invalidCell = <Object?, Object?>{
        'topic_id': 'climate',
        'region_code': 'IN-MH',
        'region_level': 'region',
        'period_key': '7d',
        'contributors_rounded': 20,
        'writings_rounded': 20,
        1: 'unexpected integer key',
      };
      final responseJson = <String, Object?>{
        'window': '7d',
        'min_k': 20,
        'rounding_step': 5,
        'rollup_order': <Object?>['region', 'country', 'omit'],
        'approximate_location_disclaimer': true,
        'generated_at': '2026-12-30T12:00:00Z',
        'cells': <Object?>[invalidCell],
        'suppressed_notice': false,
      };
      expect(
        () => PulseHeatmapResponse.fromJson(responseJson),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidPayload,
          ),
        ),
      );
    });
  });

  group('display label helpers', () {
    PulseHeatmapCell cell({
      required String regionCode,
      required PulseHeatmapRegionLevel regionLevel,
    }) {
      return PulseHeatmapCell(
        topicId: 'climate',
        regionCode: regionCode,
        regionLevel: regionLevel,
        periodKey: '7d',
        contributorsRounded: 20,
        writingsRounded: 20,
      );
    }

    PulseHeatmapTopRegion topRegion({
      required String regionCode,
      required PulseHeatmapRegionLevel regionLevel,
    }) {
      return PulseHeatmapTopRegion(
        regionCode: regionCode,
        regionLevel: regionLevel,
        contributorsRounded: 20,
        writingsRounded: 20,
      );
    }

    test(
      'country remainder label only when same-country region is present',
      () {
        final usRegion = cell(
          regionCode: 'US-CA',
          regionLevel: PulseHeatmapRegionLevel.region,
        );
        final usCountry = cell(
          regionCode: 'US',
          regionLevel: PulseHeatmapRegionLevel.country,
        );

        expect(
          pulseHeatmapRegionDisplayLabel(
            regionCode: 'US',
            regionLevel: 'country',
            cells: [usRegion, usCountry],
          ),
          'Other areas in US',
        );
        expect(
          pulseHeatmapRegionDisplayLabel(
            regionCode: 'US',
            regionLevel: 'country',
            cells: [usCountry],
          ),
          'US',
        );
        expect(
          pulseHeatmapRegionDisplayLabel(
            regionCode: 'US',
            regionLevel: 'country',
            cells: [
              cell(
                regionCode: 'GB-LND',
                regionLevel: PulseHeatmapRegionLevel.region,
              ),
            ],
          ),
          'US',
        );
        expect(
          pulseHeatmapRegionDisplayLabel(
            regionCode: 'US-CA',
            regionLevel: 'region',
            cells: [usRegion, usCountry],
          ),
          'US-CA',
        );
      },
    );

    test('top-region variant mirrors remainder labeling', () {
      final usRegion = topRegion(
        regionCode: 'US-CA',
        regionLevel: PulseHeatmapRegionLevel.region,
      );
      final usCountry = topRegion(
        regionCode: 'US',
        regionLevel: PulseHeatmapRegionLevel.country,
      );

      expect(
        pulseHeatmapTopRegionDisplayLabel(
          regionCode: 'US',
          regionLevel: 'country',
          topRegions: [usRegion, usCountry],
        ),
        'Other areas in US',
      );
      expect(
        pulseHeatmapTopRegionDisplayLabel(
          regionCode: 'US',
          regionLevel: 'country',
          topRegions: [usCountry],
        ),
        'US',
      );
      expect(
        pulseHeatmapTopRegionDisplayLabel(
          regionCode: 'US',
          regionLevel: 'country',
          cells: [
            cell(
              regionCode: 'US-CA',
              regionLevel: PulseHeatmapRegionLevel.region,
            ),
          ],
        ),
        'Other areas in US',
      );
    });

    test('topic label resolves alias chains and falls back safely', () {
      final taxonomy = _loadFixture(
        'test/fixtures/pulse_taxonomy_vectors.json',
      );
      final topics = [
        for (final raw in (taxonomy['topics'] as List).cast<Map>())
          PulseTopic.fromJson(raw.cast<String, Object?>()),
      ];

      expect(pulseHeatmapTopicDisplayLabel('work', topics), 'Work');
      expect(pulseHeatmapTopicDisplayLabel('job_stress', topics), 'Work');
      expect(pulseHeatmapTopicDisplayLabel('office_burnout', topics), 'Work');
      expect(
        pulseHeatmapTopicDisplayLabel('does_not_exist', topics),
        'does_not_exist',
      );
      expect(pulseHeatmapTopicDisplayLabel('cycle_a', topics), 'cycle_a');
      expect(pulseHeatmapTopicDisplayLabel('dangling', topics), 'dangling');
    });
  });
}

int _roundToNearestStep(int value) {
  return ((value + 2) ~/ kPulseHeatmapRoundingStep) * kPulseHeatmapRoundingStep;
}

int _sumField(List<Map> rows, String field) {
  return rows.fold<int>(0, (sum, row) => sum + (row[field] as int));
}
