import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/pulse/pulse_index.dart';
import '../../../../domain/pulse/pulse_regions.dart';
import 'pulse_formatters.dart';

/// Exact title of the empty Collective Wellbeing Index state.
const String kPulseIndexEmptyTitle =
    'No Wellbeing Index snapshots published yet';

/// Exact explanation of the empty Collective Wellbeing Index state.
const String kPulseIndexEmptyExplanation =
    'Snapshots appear once a complete UTC ISO week reaches at least 20 '
    'distinct contributors.';

/// Exact title of the recoverable Collective Wellbeing Index error state.
const String kPulseIndexErrorTitle = "Couldn't load the Wellbeing Index";

/// Calm, sanitized error copy shown below [kPulseIndexErrorTitle].
///
/// Never surfaces raw server text, stack traces, or error codes.
const String kPulseIndexErrorSafeMessage =
    'The Wellbeing Index could not be loaded right now. Please try again.';

/// Exact title of the offline/unavailable Collective Wellbeing Index state.
const String kPulseIndexOfflineTitle = 'Wellbeing Index unavailable';

/// Exact offline/unavailable message naming the bundled method version.
String pulseIndexOfflineMessage(String methodVersion) {
  return 'Connect to load the latest weekly snapshots. The $methodVersion '
      'method and caveats are bundled on this device.';
}

/// Exact pill copy making clear no index snapshots are cached on-device.
const String kPulseIndexNoCachedSnapshotsPill =
    'No cached snapshots on this device';

/// Exact footnote rendered below the bundled offline methodology card.
const String kPulseIndexOfflineFootnote =
    'Scores and bands load only when online.';

/// Exact heading rendered for the bundled offline methodology card.
String pulseIndexBundledMethodTitle(String methodVersion) {
  return 'Bundled $methodVersion method \u00b7 What this is \u2014 and is not';
}

/// Plain-language, non-diagnostic caveats rendered online and offline.
List<String> pulseIndexCaveats(String weightsVersion) {
  return <String>[
    'Self-selected sample of Streak Buddy users \u2014 not a prevalence '
        'estimate.',
    'Not a diagnosis or clinical advice.',
    'No individual scores. Regions need 20+ distinct contributors.',
    'Scores 0\u2013100, rounded to nearest 5, with 95% bands.',
    'Weights published as version $weightsVersion.',
  ];
}

/// Formats a complete UTC ISO week key (`YYYY-Www`) into a human date range
/// such as `Dec 21\u201327, 2026`.
///
/// Date bounds are computed in UTC from the ISO week definition so they never
/// depend on the device time zone. Malformed keys are returned verbatim.
String formatPulseIndexWeekRange(String periodKey) {
  final match = RegExp(r'^([0-9]{4})-W([0-9]{2})$').firstMatch(periodKey);
  if (match == null) return periodKey;
  final year = int.parse(match.group(1)!);
  final week = int.parse(match.group(2)!);
  if (week < 1) return periodKey;

  // ISO week 1 always contains Jan 4; its Monday anchors every other week.
  final jan4 = DateTime.utc(year, 1, 4);
  final week1Monday = jan4.subtract(Duration(days: jan4.weekday - 1));
  final monday = week1Monday.add(Duration(days: (week - 1) * 7));
  final sunday = monday.add(const Duration(days: 6));

  final startMonth = _kMonthAbbreviations[monday.month - 1];
  final endMonth = _kMonthAbbreviations[sunday.month - 1];
  if (monday.year != sunday.year) {
    return '$startMonth ${monday.day}, ${monday.year} \u2013 '
        '$endMonth ${sunday.day}, ${sunday.year}';
  }
  if (monday.month == sunday.month) {
    return '$startMonth ${monday.day}\u2013${sunday.day}, ${monday.year}';
  }
  return '$startMonth ${monday.day} \u2013 $endMonth ${sunday.day}, '
      '${monday.year}';
}

const List<String> _kMonthAbbreviations = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Small semantic pill showing the published weights version verbatim
/// (for example `Weights v1` or `Weights v2-future`).
class SbWeightsVersionPill extends StatelessWidget {
  /// Published `weights_version`; never relabeled or hard-coded.
  final String version;

  const SbWeightsVersionPill({super.key, required this.version});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final palette = colors.statusProtected;

    return Semantics(
      label: 'Published weights version $version.',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.sm,
            vertical: spacing.xs,
          ),
          decoration: BoxDecoration(
            color: palette.container,
            borderRadius: BorderRadius.circular(radii.pill),
            border: Border.all(
              color: palette.foreground.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.scale_outlined, size: 14, color: palette.foreground),
              SizedBox(width: spacing.xs),
              Flexible(
                child: Text(
                  'Weights $version',
                  style: AppTheme.codeMono(
                    textTheme,
                    color: palette.foreground,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Decorative 0-100 confidence-band track with the band interval and score
/// marker.
///
/// Purely visual reinforcement: the numeric score and explicit
/// `95% band low\u2013high` text carry the same meaning, so this widget is
/// excluded from semantics to avoid duplicate screen-reader readings.
class SbConfidenceBandBar extends StatelessWidget {
  /// Nearest-5 dimension score in `0..100`.
  final int score;

  /// 95% contributor-level confidence band for the dimension.
  final PulseIndexBand band;

  const SbConfidenceBandBar({
    super.key,
    required this.score,
    required this.band,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final shield = colors.habitAccent('ocean').accent;

    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 0.0;
          final trackHeight = spacing.sm;
          final markerWidth = spacing.xs;
          final trackTop = (spacing.lg - trackHeight) / 2;

          final low = band.low.clamp(0, 100) / 100;
          final high = band.high.clamp(0, 100) / 100;
          final scoreFraction = score.clamp(0, 100) / 100;

          final bandLeft = low * width;
          final bandWidth = ((high - low) * width)
              .clamp(0.0, math.max(0.0, width - bandLeft))
              .toDouble();
          final markerLeft = (scoreFraction * width - markerWidth / 2)
              .clamp(0.0, math.max(0.0, width - markerWidth))
              .toDouble();

          return SizedBox(
            height: spacing.lg,
            width: width,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: trackTop,
                  height: trackHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(
                        color: colors.borderHairline,
                        width: 1,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: bandLeft,
                  top: trackTop,
                  width: bandWidth,
                  height: trackHeight,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: shield.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(radii.pill),
                    ),
                  ),
                ),
                Positioned(
                  left: markerLeft,
                  top: 0,
                  width: markerWidth,
                  height: spacing.lg,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.brandPrimary,
                      borderRadius: BorderRadius.circular(radii.pill),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One Collective Wellbeing Index dimension row: dimension label, large
/// nearest-5 score, explicit `95% band low\u2013high` text, and the decorative
/// [SbConfidenceBandBar].
///
/// The row is announced as one merged semantic label, for example
/// `Connection score 65 out of 100. 95% confidence band 55 to 75.`
class SbDimensionScoreRow extends StatelessWidget {
  /// Display label from the published method (for example `Connection`).
  final String label;

  /// Nearest-5 dimension score in `0..100`.
  final int score;

  /// 95% contributor-level confidence band for the dimension.
  final PulseIndexBand band;

  const SbDimensionScoreRow({
    super.key,
    required this.label,
    required this.score,
    required this.band,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final semanticLabel =
        '$label score $score out of 100. 95% confidence band '
        '${band.low} to ${band.high}.';

    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SizedBox(width: spacing.sm),
                Text(
                  '$score',
                  style: textTheme.headlineMedium?.copyWith(
                    color: colors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ],
            ),
            SizedBox(height: spacing.xs),
            Text(
              '95% band ${band.format()}',
              style: textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
            SizedBox(height: spacing.xs),
            SbConfidenceBandBar(score: score, band: band),
          ],
        ),
      ),
    );
  }
}

/// Snapshot card for one `GLOBAL` or qualifying-country Collective Wellbeing
/// Index row.
///
/// Renders the region header (`GLOBAL` upstream form for GLOBAL, otherwise the
/// human-readable country name), rounded contributor count, week context, the
/// exact published `weights_version` pill, and the four fixed-order dimension
/// rows from [PulseIndexDimension.values].
class SbSnapshotRegionCard extends StatelessWidget {
  final PulseIndexSnapshot snapshot;

  /// Published method supplying dimension labels for [snapshot].
  final PulseIndexMethod method;

  const SbSnapshotRegionCard({
    super.key,
    required this.snapshot,
    required this.method,
  });

  /// Header label: `GLOBAL` stays uppercase; country codes use display names.
  String get regionLabel {
    if (snapshot.regionCode == 'GLOBAL') return 'GLOBAL';
    return pulseCountryDisplayName(snapshot.regionCode);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final contributors = formatPulseCount(snapshot.contributorCountRounded);

    final headerSemantics =
        '$regionLabel, about $contributors contributors, '
        'week ${snapshot.periodKey}.';

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                container: true,
                label: headerSemantics,
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        regionLabel,
                        style: textTheme.titleMedium?.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        '~$contributors contributors (rounded)',
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        snapshot.periodKey,
                        style: AppTheme.codeMono(
                          textTheme,
                          color: colors.textSecondary,
                        ).copyWith(fontFeatures: AppTheme.tabularFigures),
                      ),
                    ],
                  ),
                ),
              ),
              SbWeightsVersionPill(version: snapshot.weightsVersion),
            ],
          ),
          SizedBox(height: spacing.md),
          for (var i = 0; i < PulseIndexDimension.values.length; i++) ...[
            if (i > 0) SizedBox(height: spacing.md),
            SbDimensionScoreRow(
              label:
                  method.dimensions[PulseIndexDimension.values[i]]?.label ??
                  PulseIndexDimension.values[i].label,
              score: snapshot.dimensionScore(PulseIndexDimension.values[i]),
              band: snapshot.bandFor(PulseIndexDimension.values[i]),
            ),
          ],
        ],
      ),
    );
  }
}

/// Non-diagnostic caveat card used both online and in the bundled offline
/// methodology rendering.
class SbMethodologyCaveatsCard extends StatelessWidget {
  /// Method whose published weights version is named in the final caveat.
  final PulseIndexMethod method;

  /// Card heading; defaults to `What this is \u2014 and is not`.
  final String title;

  /// Optional dimension names rendered above the caveats (used offline).
  final List<String>? dimensionNames;

  /// Optional footnote rendered below the caveats (used offline).
  final String? footnote;

  const SbMethodologyCaveatsCard({
    super.key,
    required this.method,
    this.title = 'What this is \u2014 and is not',
    this.dimensionNames,
    this.footnote,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final caveats = pulseIndexCaveats(method.version);
    final names = dimensionNames;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: colors.textSecondary,
              ),
              SizedBox(width: spacing.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (names != null && names.isNotEmpty) ...[
            SizedBox(height: spacing.sm),
            Text(
              names.join(' \u00b7 '),
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          SizedBox(height: spacing.sm),
          for (var i = 0; i < caveats.length; i++) ...[
            if (i > 0) SizedBox(height: spacing.xs),
            Text(
              caveats[i],
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          if (footnote != null) ...[
            SizedBox(height: spacing.sm),
            Text(
              footnote!,
              style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// Convenience helper resolving the header label for a snapshot region code.
///
/// `GLOBAL` stays uppercase while country codes use [pulseCountryDisplayName].
String pulseIndexRegionDisplayLabel(String regionCode) {
  if (regionCode == 'GLOBAL') return 'GLOBAL';
  return pulseCountryDisplayName(regionCode);
}

/// Uppercase section eyebrow style used by methodology cards.
TextStyle pulseIndexEyebrowStyle(TextTheme textTheme, Color color) {
  return (textTheme.labelMedium ?? const TextStyle()).copyWith(
    color: color,
    fontWeight: FontWeight.w700,
  );
}
