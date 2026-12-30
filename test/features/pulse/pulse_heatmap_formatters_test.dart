import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/pulse/pulse_heatmap.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/pulse_heatmap_formatters.dart';

void main() {
  group('SbHeatLevelBuckets', () {
    test('empty response yields no buckets and falls back to L1', () {
      final buckets = SbHeatLevelBuckets.fromValues(const <int>[]);
      expect(buckets.contains(20), isFalse);
      expect(buckets.levelFor(20), SbHeatLevel.l1);
    });

    test('collapses to L1..Ln when fewer than 5 distinct values exist', () {
      final two = SbHeatLevelBuckets.fromValues([20, 20, 30]);
      expect(two.levelFor(20), SbHeatLevel.l1);
      expect(two.levelFor(30), SbHeatLevel.l2);
      expect(two.contains(25), isFalse);

      final three = SbHeatLevelBuckets.fromValues([20, 25, 30, 20]);
      expect(three.levelFor(20), SbHeatLevel.l1);
      expect(three.levelFor(25), SbHeatLevel.l2);
      expect(three.levelFor(30), SbHeatLevel.l3);

      final one = SbHeatLevelBuckets.fromValues([40, 40]);
      expect(one.levelFor(40), SbHeatLevel.l1);
    });

    test('spans L1..L5 monotonically for five or more distinct values', () {
      final five = SbHeatLevelBuckets.fromValues([5, 10, 15, 20, 25]);
      expect(five.levelFor(5), SbHeatLevel.l1);
      expect(five.levelFor(10), SbHeatLevel.l2);
      expect(five.levelFor(15), SbHeatLevel.l3);
      expect(five.levelFor(20), SbHeatLevel.l4);
      expect(five.levelFor(25), SbHeatLevel.l5);

      final values = <int>[5, 5, 15, 20, 20, 30, 40, 60, 80, 100];
      final buckets = SbHeatLevelBuckets.fromValues(values);
      final sorted = values.toSet().toList()..sort();
      var previous = 0;
      for (final value in sorted) {
        final level = buckets.levelFor(value);
        expect(level.number, greaterThanOrEqualTo(previous));
        previous = level.number;
      }
      expect(buckets.levelFor(sorted.first), SbHeatLevel.l1);
      expect(buckets.levelFor(sorted.last), SbHeatLevel.l5);
      expect(buckets.levelFor(5), buckets.levelFor(5));
    });

    test('level codes, names, and semantic labels match the approved ramp', () {
      expect(SbHeatLevel.l1.code, 'L1');
      expect(SbHeatLevel.l1.label, 'Low');
      expect(SbHeatLevel.l2.label, 'Light');
      expect(SbHeatLevel.l3.label, 'Moderate');
      expect(SbHeatLevel.l4.label, 'High');
      expect(SbHeatLevel.l5.code, 'L5');
      expect(SbHeatLevel.l5.label, 'Peak');
      expect(SbHeatLevel.l4.semanticLabel, 'Level 4 of 5, High');
      expect(
        SbHeatLevel.values.map((level) => level.dotCount).toList(),
        const <int>[2, 4, 6, 8, 10],
      );
    });
  });

  group('heatmap formatters', () {
    test('window labels', () {
      expect(
        pulseHeatmapWindowShortLabel(PulseHeatmapWindow.sevenDays),
        '7d',
      );
      expect(
        pulseHeatmapWindowShortLabel(PulseHeatmapWindow.thirtyDays),
        '30d',
      );
      expect(pulseHeatmapWindowShortLabel(PulseHeatmapWindow.all), 'All');
      expect(
        pulseHeatmapWindowSemanticLabel(PulseHeatmapWindow.thirtyDays),
        'Time window: 30 days',
      );
      expect(
        pulseHeatmapWindowSemanticLabel(PulseHeatmapWindow.all),
        'Time window: All time',
      );
    });

    test('freshness cue uses UTC server time only', () {
      expect(
        formatPulseUpdatedUtc(DateTime.utc(2026, 12, 30, 9, 5, 59)),
        'Updated 09:05 UTC',
      );
      expect(
        formatPulseUpdatedUtc(DateTime.utc(2026, 12, 30, 0, 0)),
        'Updated 00:00 UTC',
      );
    });

    test('approximate rounded counts use grouping and tildes', () {
      expect(
        formatPulseApproxCounts(160, 420),
        '~160 contributors · ~420 writings',
      );
      expect(
        formatPulseApproxCounts(1000, 2500),
        '~1,000 contributors · ~2,500 writings',
      );
    });

    test('region labels and remainder descriptors resolve human names', () {
      expect(
        pulseHeatmapCellRegionLabel(
          regionCode: 'IN-MH',
          regionLevel: PulseHeatmapRegionLevel.region,
          isCountryRemainder: false,
        ),
        'Maharashtra',
      );
      expect(
        pulseHeatmapCellRegionLabel(
          regionCode: 'IN',
          regionLevel: PulseHeatmapRegionLevel.country,
          isCountryRemainder: true,
        ),
        'Other areas in India',
      );
      expect(
        pulseHeatmapCellRegionLabel(
          regionCode: 'IN',
          regionLevel: PulseHeatmapRegionLevel.country,
          isCountryRemainder: false,
        ),
        'India',
      );
      expect(
        pulseHeatmapCellDescriptor(
          regionLevel: PulseHeatmapRegionLevel.region,
          isCountryRemainder: false,
        ),
        'Region',
      );
      expect(
        pulseHeatmapCellDescriptor(
          regionLevel: PulseHeatmapRegionLevel.country,
          isCountryRemainder: true,
        ),
        'Country remainder',
      );
      expect(
        pulseHeatmapTopRegionLabel(
          regionCode: 'US',
          regionLevel: PulseHeatmapRegionLevel.country,
          isCountryRemainder: true,
        ),
        'Other areas in United States',
      );
      expect(
        pulseHeatmapTopRegionDescriptor(
          regionLevel: PulseHeatmapRegionLevel.country,
          isCountryRemainder: true,
        ),
        'Remainder',
      );
    });

    test('trend labels handle single year, cross-year, and point semantics', () {
      const singleYear = <PulseHeatmapTrendPoint>[
        PulseHeatmapTrendPoint(
          periodKey: '2026-W51',
          contributorsRounded: 20,
          writingsRounded: 20,
        ),
        PulseHeatmapTrendPoint(
          periodKey: '2026-W52',
          contributorsRounded: 20,
          writingsRounded: 25,
        ),
      ];
      expect(pulseTrendMetaLabel(singleYear), '2026 · rounded to 5');
      expect(pulseTrendWeekCode('2026-W51'), 'W51');
      expect(pulseTrendWeekYear('2026-W51'), '2026');
      expect(
        pulseTrendPointSemanticLabel('2026-W51', 65),
        'Week 2026-W51: about 65 writings',
      );
      expect(
        pulseTrendGroupSemanticLabel(singleYear),
        'Writings trend, weeks 2026-W51 to 2026-W52. Rounded to the nearest 5. '
        'Values are labeled on every bar.',
      );

      const crossYear = <PulseHeatmapTrendPoint>[
        PulseHeatmapTrendPoint(
          periodKey: '2025-W52',
          contributorsRounded: 20,
          writingsRounded: 20,
        ),
        PulseHeatmapTrendPoint(
          periodKey: '2026-W01',
          contributorsRounded: 20,
          writingsRounded: 20,
        ),
      ];
      expect(
        pulseTrendMetaLabel(crossYear),
        'Latest 12 weeks · rounded to 5',
      );
      expect(pulseTrendMetaLabel(const <PulseHeatmapTrendPoint>[]),
          'Latest 12 weeks · rounded to 5');
    });
  });
}
