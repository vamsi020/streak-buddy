import '../../../../domain/pulse/pulse_heatmap.dart';
import '../../../../domain/pulse/pulse_regions.dart';
import 'pulse_formatters.dart';

/// Presentation-only five-level heat scale (`L1`–`L5`) used by the Social
/// Pulse global heatmap and topic drill-down.
///
/// The scale never alters server data: it merely maps already-rounded
/// `writings_rounded` values within the current response onto five accessible
/// tiles, each paired with a pattern, `L#` code, level name, and numeric counts
/// so intensity is never conveyed by color alone.
enum SbHeatLevel {
  l1(number: 1, label: 'Low', dotCount: 2),
  l2(number: 2, label: 'Light', dotCount: 4),
  l3(number: 3, label: 'Moderate', dotCount: 6),
  l4(number: 4, label: 'High', dotCount: 8),
  l5(number: 5, label: 'Peak', dotCount: 10);

  const SbHeatLevel({
    required this.number,
    required this.label,
    required this.dotCount,
  });

  /// 1-based level index (`1`..`5`).
  final int number;

  /// Human-readable level name (`Low`, `Light`, `Moderate`, `High`, `Peak`).
  final String label;

  /// Redundant pattern dot density (2/4/6/8/10) drawn behind the badge text.
  final int dotCount;

  /// Short numeric code rendered on the tile (`L1`..`L5`).
  String get code => 'L$number';

  /// Screen-reader label, e.g. `Level 4 of 5, High`.
  String get semanticLabel => 'Level $number of 5, $label';

  static SbHeatLevel fromNumber(int number) {
    final clamped = number.clamp(1, 5);
    return SbHeatLevel.values[clamped - 1];
  }
}

/// Deterministic monotonic mapping from rounded `writings_rounded` values in
/// one response to [SbHeatLevel] buckets.
///
/// Algorithm (documented invariant):
/// 1. Collect the distinct sorted `writings_rounded` values.
/// 2. Use `levels = min(5, distinctCount)` buckets, so fewer than five
///    distinct values collapse the ramp to `L1..L<distinctCount>` instead of
///    inventing empty levels.
/// 3. Map each value by its ascending rank: `level = 1 + (rank * levels) ~/
///    distinctCount`. Equal values always share a level; higher values never
///    receive a lower level.
///
/// An empty response yields an empty map and [levelFor] falls back to `L1`.
final class SbHeatLevelBuckets {
  final Map<int, SbHeatLevel> _byValue;

  const SbHeatLevelBuckets._(this._byValue);

  factory SbHeatLevelBuckets.fromValues(Iterable<int> values) {
    final distinct = values.toSet().toList()..sort();
    if (distinct.isEmpty) {
      return const SbHeatLevelBuckets._(<int, SbHeatLevel>{});
    }
    final levelsUsed = distinct.length < 5 ? distinct.length : 5;
    final mapping = <int, SbHeatLevel>{};
    for (var rank = 0; rank < distinct.length; rank++) {
      final bucket = 1 + (rank * levelsUsed ~/ distinct.length);
      mapping[distinct[rank]] = SbHeatLevel.fromNumber(bucket);
    }
    return SbHeatLevelBuckets._(mapping);
  }

  /// Resolves [writingCount] to its bucket, defaulting to `L1` when absent.
  SbHeatLevel levelFor(int writingCount) {
    return _byValue[writingCount] ?? SbHeatLevel.l1;
  }

  /// Whether [writingCount] participates in this response's bucket map.
  bool contains(int writingCount) => _byValue.containsKey(writingCount);
}

/// Compact window label used in headings and the selector (`7d`, `30d`, `All`).
String pulseHeatmapWindowShortLabel(PulseHeatmapWindow window) {
  return switch (window) {
    PulseHeatmapWindow.sevenDays => '7d',
    PulseHeatmapWindow.thirtyDays => '30d',
    PulseHeatmapWindow.all => 'All',
  };
}

/// Screen-reader time window description (`7 days`, `30 days`, `All time`).
String pulseHeatmapWindowSemanticLabel(PulseHeatmapWindow window) {
  return switch (window) {
    PulseHeatmapWindow.sevenDays => 'Time window: 7 days',
    PulseHeatmapWindow.thirtyDays => 'Time window: 30 days',
    PulseHeatmapWindow.all => 'Time window: All time',
  };
}

/// Formats a server `generated_at` UTC instant as a freshness cue derived from
/// the server clock only (never the device clock): `Updated HH:MM UTC`.
String formatPulseUpdatedUtc(DateTime generatedAt) {
  final utc = generatedAt.toUtc();
  final hour = utc.hour.toString().padLeft(2, '0');
  final minute = utc.minute.toString().padLeft(2, '0');
  return 'Updated $hour:$minute UTC';
}

/// Formats approximate rounded counts, e.g.
/// `~160 contributors · ~420 writings`.
String formatPulseApproxCounts(int contributorsRounded, int writingsRounded) {
  return '~${formatPulseCount(contributorsRounded)} contributors · '
      '~${formatPulseCount(writingsRounded)} writings';
}

/// Resolves the human-readable region label for a heatmap cell.
String pulseHeatmapCellRegionLabel({
  required String regionCode,
  required PulseHeatmapRegionLevel regionLevel,
  required bool isCountryRemainder,
}) {
  if (regionLevel == PulseHeatmapRegionLevel.region) {
    return pulseRegionDisplayName(regionCode);
  }
  if (isCountryRemainder) {
    return pulseRegionRemainderDisplayLabel(regionCode);
  }
  return pulseCountryDisplayName(regionCode);
}

/// Descriptor shown beside a heatmap cell's topic label.
String pulseHeatmapCellDescriptor({
  required PulseHeatmapRegionLevel regionLevel,
  required bool isCountryRemainder,
}) {
  if (regionLevel == PulseHeatmapRegionLevel.region) return 'Region';
  return isCountryRemainder ? 'Country remainder' : 'Country';
}

/// Resolves the human-readable label for a top-region drill-down row.
String pulseHeatmapTopRegionLabel({
  required String regionCode,
  required PulseHeatmapRegionLevel regionLevel,
  required bool isCountryRemainder,
}) {
  if (regionLevel == PulseHeatmapRegionLevel.region) {
    return pulseRegionDisplayName(regionCode);
  }
  if (isCountryRemainder) {
    return pulseRegionRemainderDisplayLabel(regionCode);
  }
  return pulseCountryDisplayName(regionCode);
}

/// Descriptor used on a top-region row (`Region`, `Country`, `Remainder`).
String pulseHeatmapTopRegionDescriptor({
  required PulseHeatmapRegionLevel regionLevel,
  required bool isCountryRemainder,
}) {
  if (regionLevel == PulseHeatmapRegionLevel.region) return 'Region';
  return isCountryRemainder ? 'Remainder' : 'Country';
}

/// Short week code (`W43`) from an ISO week key (`2026-W43`).
String pulseTrendWeekCode(String periodKey) {
  final separator = periodKey.indexOf('-W');
  if (separator == -1) return periodKey;
  return periodKey.substring(separator + 1);
}

/// Parses the ISO week year prefix (`2026`) from `2026-W43`.
String pulseTrendWeekYear(String periodKey) {
  final separator = periodKey.indexOf('-');
  if (separator <= 0) return '';
  return periodKey.substring(0, separator);
}

/// Header meta for the 12-week trend card: a single shared year renders as
/// `2026 · rounded to 5`; cross-year or empty data uses
/// `Latest 12 weeks · rounded to 5`.
String pulseTrendMetaLabel(Iterable<PulseHeatmapTrendPoint> trend) {
  final years = trend.map((point) => pulseTrendWeekYear(point.periodKey))
      .where((year) => year.isNotEmpty)
      .toSet();
  if (years.length == 1) {
    return '${years.single} · rounded to 5';
  }
  return 'Latest 12 weeks · rounded to 5';
}

/// Semantic label for one trend point bar/list row.
String pulseTrendPointSemanticLabel(
  String periodKey,
  int writingsRounded,
) {
  return 'Week $periodKey: about ${formatPulseCount(writingsRounded)} writings';
}

/// Summary semantic label announced once for the trend group.
String pulseTrendGroupSemanticLabel(List<PulseHeatmapTrendPoint> trend) {
  if (trend.isEmpty) {
    return 'Writings trend: no weekly data.';
  }
  final first = trend.first.periodKey;
  final last = trend.last.periodKey;
  return 'Writings trend, weeks $first to $last. Rounded to the nearest 5. '
      'Values are labeled on every bar.';
}
