import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/pulse/pulse_heatmap.dart';
import 'pulse_formatters.dart';
import 'pulse_heatmap_formatters.dart';

/// Resolved fill / foreground / border pair for one [SbHeatLevel], derived
/// exclusively from existing Slate Kinetic tokens (no raw hex literals).
@immutable
final class SbHeatRampColors {
  final Color fill;
  final Color foreground;
  final Color border;

  const SbHeatRampColors({
    required this.fill,
    required this.foreground,
    required this.border,
  });

  /// WCAG-AA-safe color pair for [level] in the active Light/Dark theme.
  static SbHeatRampColors of(BuildContext context, SbHeatLevel level) {
    final colors = context.sbColors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ocean = colors.habitAccent('ocean');
    final shieldBorder = Color.lerp(
      colors.surfaceCard,
      ocean.accent,
      isDark ? 0.30 : 0.26,
    )!;

    return switch (level) {
      // Neutral slate.
      SbHeatLevel.l1 => SbHeatRampColors(
        fill: colors.surfaceSubtle,
        foreground: colors.textPrimary,
        border: colors.borderStrong,
      ),
      // Ocean / shield blue ramp.
      SbHeatLevel.l2 => SbHeatRampColors(
        fill: ocean.container,
        foreground: isDark ? colors.textPrimary : ocean.onContainer,
        border: shieldBorder,
      ),
      SbHeatLevel.l3 => SbHeatRampColors(
        fill: shieldBorder,
        foreground: colors.textPrimary,
        border: ocean.accent,
      ),
      SbHeatLevel.l4 => SbHeatRampColors(
        fill: ocean.accent,
        foreground: ocean.onAccent,
        border: ocean.accent,
      ),
      // Ember peak.
      SbHeatLevel.l5 => SbHeatRampColors(
        fill: colors.brandPrimary,
        foreground: colors.brandOnPrimary,
        border: colors.brandPrimary,
      ),
    };
  }
}

/// Draws the redundant dot/crosshatch pattern behind a heat tile or scale
/// swatch so intensity is never communicated by color alone.
///
/// Density follows [SbHeatLevel.dotCount] (`2..10`); levels `L4`/`L5` add a
/// subtle crosshatch. The painter is purely decorative and carries no
/// semantics.
class SbHeatPatternPainter extends CustomPainter {
  final int dotCount;
  final Color color;
  final bool crosshatch;

  const SbHeatPatternPainter({
    required this.dotCount,
    required this.color,
    this.crosshatch = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()..color = color;
    final columns = 5;
    final rows = 2;
    final cellWidth = size.width / columns;
    final cellHeight = size.height / rows;
    final dotRadius = math.max(1.0, math.min(size.width, size.height) * 0.045);

    var drawn = 0;
    for (var row = 0; row < rows && drawn < dotCount; row++) {
      for (var col = 0; col < columns && drawn < dotCount; col++) {
        final center = Offset(
          cellWidth * (col + 0.5),
          cellHeight * (row + 0.5),
        );
        canvas.drawCircle(center, dotRadius, paint);
        drawn++;
      }
    }

    if (crosshatch) {
      final linePaint = Paint()
        ..color = color
        ..strokeWidth = math.max(0.75, size.shortestSide * 0.025);
      final step = size.shortestSide * 0.35;
      for (var x = -size.height; x < size.width + size.height; x += step) {
        canvas.drawLine(
          Offset(x, 0),
          Offset(x + size.height, size.height),
          linePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant SbHeatPatternPainter oldDelegate) {
    return oldDelegate.dotCount != dotCount ||
        oldDelegate.color != color ||
        oldDelegate.crosshatch != crosshatch;
  }
}

/// Compact heat-level tile pairing ramp fill/border + pattern + `L#` code +
/// level name (`Low`..`Peak`). Minimum 48dp box so it grows instead of clipping
/// at `2.0x` text scaling.
class SbHeatLevelBadge extends StatelessWidget {
  final SbHeatLevel level;
  final bool showPattern;

  const SbHeatLevelBadge({
    super.key,
    required this.level,
    this.showPattern = true,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final ramp = SbHeatRampColors.of(context, level);
    final patternColor = ramp.foreground.withValues(alpha: 0.28);

    return Semantics(
      label: level.semanticLabel,
      child: ExcludeSemantics(
        child: Container(
          constraints: BoxConstraints(
            minWidth: spacing.touchMin,
            minHeight: spacing.touchMin,
          ),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: ramp.fill,
            borderRadius: BorderRadius.circular(radii.iconBox),
            border: Border.all(color: ramp.border, width: 1),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (showPattern)
                Positioned.fill(
                  child: CustomPaint(
                    painter: SbHeatPatternPainter(
                      dotCount: level.dotCount,
                      color: patternColor,
                      crosshatch: level.number >= 4,
                    ),
                  ),
                ),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.sm,
                  vertical: spacing.xs,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      level.code,
                      style: textTheme.labelLarge?.copyWith(
                        color: ramp.foreground,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    Text(
                      level.label,
                      textAlign: TextAlign.center,
                      style: textTheme.labelSmall?.copyWith(
                        color: ramp.foreground,
                        fontWeight: FontWeight.w600,
                        height: 1.15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Five-level sequential heat scale (`L1`→`L5`) with pattern swatches, numeric
/// codes, and the caption *`Higher = more rounded writings`*.
class SbHeatScaleLegend extends StatelessWidget {
  const SbHeatScaleLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label: 'Heat scale. Higher = more rounded writings.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(
              'Heat scale',
              style: textTheme.labelLarge?.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.xs),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.sm,
            children: [
              for (final level in SbHeatLevel.values)
                Semantics(
                  key: ValueKey<String>('heat-scale-${level.code}'),
                  container: true,
                  label: level.semanticLabel,
                  excludeSemantics: true,
                  child: _SbHeatScaleSwatch(level: level),
                ),
            ],
          ),
          SizedBox(height: spacing.xs),
          ExcludeSemantics(
            child: Text(
              'Higher = more rounded writings',
              style: textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SbHeatScaleSwatch extends StatelessWidget {
  final SbHeatLevel level;

  const _SbHeatScaleSwatch({required this.level});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final ramp = SbHeatRampColors.of(context, level);

    return Container(
      constraints: BoxConstraints(
        minWidth: spacing.touchMin,
        minHeight: spacing.touchMin,
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: ramp.fill,
        borderRadius: BorderRadius.circular(radii.control),
        border: Border.all(color: ramp.border, width: 1),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: SbHeatPatternPainter(
                dotCount: level.dotCount,
                color: ramp.foreground.withValues(alpha: 0.28),
                crosshatch: level.number >= 4,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: spacing.sm,
              vertical: spacing.xs,
            ),
            child: Text(
              level.code,
              style: textTheme.labelLarge?.copyWith(
                color: ramp.foreground,
                fontWeight: FontWeight.w700,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Persistent **Approximate location & privacy** card shared by the heatmap
/// and topic drill-down in every state (loading, loaded, suppressed, offline,
/// error).
class SbPrivacyLegendCard extends StatelessWidget {
  const SbPrivacyLegendCard({super.key});

  static const List<(IconData, String)> _facts = <(IconData, String)>[
    (Icons.location_on_outlined, 'Approximate location from your IP region'),
    (Icons.public_rounded, 'VPN or proxy may shift your region'),
    (Icons.groups_rounded, 'Only regions with 20+ distinct contributors'),
    (Icons.calculate_outlined, 'Counts rounded to the nearest 5'),
    (Icons.lock_outline_rounded, 'No raw IP is stored or logged'),
  ];

  static String get _semanticLabel {
    final facts = _facts.map((entry) => entry.$2).join('. ');
    return 'Approximate location and privacy. $facts.';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label: _semanticLabel,
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          padding: EdgeInsets.all(spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.shield_rounded,
                    size: 18,
                    color: colors.statusProtected.foreground,
                  ),
                  SizedBox(width: spacing.xs),
                  Expanded(
                    child: Text(
                      'Approximate location & privacy',
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.xs),
              for (var i = 0; i < _facts.length; i++) ...[
                if (i > 0) SizedBox(height: spacing.xs),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: spacing.xs / 2),
                      child: Icon(
                        _facts[i].$1,
                        size: 14,
                        color: colors.textSecondary,
                      ),
                    ),
                    SizedBox(width: spacing.sm),
                    Expanded(
                      child: Text(
                        _facts[i].$2,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Ranked regional heatmap cell: rank, heat-level tile, human-readable region
/// or `Other areas in <country>` remainder label, topic/region descriptor,
/// rounded counts, and drill-down chevron.
class SbHeatmapCellCard extends StatelessWidget {
  final PulseHeatmapCell cell;
  final int rank;
  final SbHeatLevel level;
  final String regionLabel;
  final String descriptor;
  final String topicLabel;
  final VoidCallback onTap;

  const SbHeatmapCellCard({
    super.key,
    required this.cell,
    required this.rank,
    required this.level,
    required this.regionLabel,
    required this.descriptor,
    required this.topicLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final counts = formatPulseApproxCounts(
      cell.contributorsRounded,
      cell.writingsRounded,
    );
    final semanticLabel =
        'Rank $rank. $regionLabel, $descriptor, $topicLabel. '
        'Intensity level ${level.number} of 5, ${level.label}. '
        'About ${formatPulseCount(cell.contributorsRounded)} contributors, '
        'about ${formatPulseCount(cell.writingsRounded)} writings. '
        'Double tap to open $topicLabel trends.';

    return Semantics(
      button: true,
      enabled: true,
      label: semanticLabel,
      child: SbSurfaceCard(
        onTap: onTap,
        padding: EdgeInsets.all(spacing.md),
        child: ExcludeSemantics(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: spacing.touchMin),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      '#$rank',
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    SizedBox(height: spacing.xs),
                    SbHeatLevelBadge(level: level),
                  ],
                ),
                SizedBox(width: spacing.md),
                Expanded(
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
                        '$descriptor · $topicLabel',
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        counts,
                        style: textTheme.bodySmall?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: spacing.xs),
                Padding(
                  padding: EdgeInsets.only(top: spacing.xs),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 22,
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Informational top-region row used by the topic drill-down.
///
/// Intentionally not tappable and carries no dead chevron.
class SbTopRegionRow extends StatelessWidget {
  final String regionLabel;
  final String descriptor;
  final SbHeatLevel level;
  final int contributorsRounded;
  final int writingsRounded;

  const SbTopRegionRow({
    super.key,
    required this.regionLabel,
    required this.descriptor,
    required this.level,
    required this.contributorsRounded,
    required this.writingsRounded,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final counts = formatPulseApproxCounts(
      contributorsRounded,
      writingsRounded,
    );
    final semanticLabel =
        '$regionLabel, $descriptor, '
        'intensity level ${level.number} of 5, ${level.label}. '
        'About ${formatPulseCount(contributorsRounded)} contributors, '
        'about ${formatPulseCount(writingsRounded)} writings.';

    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          padding: EdgeInsets.all(spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SbHeatLevelBadge(level: level),
              SizedBox(width: spacing.md),
              Expanded(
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
                      '$descriptor · $counts',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Up-to-12 complete ISO-week writings trend.
///
/// Every bar carries a numeric value label above it and a week label below it.
/// When text scaling or available width would squeeze those labels, the same
/// points switch to an accessible two-column numeric list/grid instead.
class SbTrendBars extends StatelessWidget {
  final List<PulseHeatmapTrendPoint> trend;

  const SbTrendBars({super.key, required this.trend});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final safeScale = textScale < 1 ? 1.0 : textScale;

    return Semantics(
      container: true,
      label: pulseTrendGroupSemanticLabel(trend),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = trend.isEmpty
              ? 0.0
              : constraints.maxWidth / trend.length;
          // At large text scales (`>= 1.75x`) the bar labels can no longer fit
          // all 12 points comfortably regardless of width, so switch to the
          // accessible numeric list/grid instead of squeezing/clipping labels.
          final useNumericFallback =
              safeScale >= 1.75 || slotWidth < 22 * safeScale;
          if (useNumericFallback) {
            return _TrendNumericFallback(
              trend: trend,
              spacing: spacing,
              radii: radii,
              textTheme: textTheme,
              colors: colors,
              maxWidth: constraints.maxWidth,
            );
          }
          return _TrendBarChart(
            trend: trend,
            spacing: spacing,
            radii: radii,
            textTheme: textTheme,
            colors: colors,
          );
        },
      ),
    );
  }
}

class _TrendBarChart extends StatelessWidget {
  final List<PulseHeatmapTrendPoint> trend;
  final StreakBuddySpacing spacing;
  final StreakBuddyRadii radii;
  final TextTheme textTheme;
  final StreakBuddyColors colors;

  const _TrendBarChart({
    required this.trend,
    required this.spacing,
    required this.radii,
    required this.textTheme,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    final s = spacing;
    final r = radii;
    final tt = textTheme;
    final c = colors;
    final maxWritings = trend.fold<int>(
      0,
      (current, point) => math.max(current, point.writingsRounded),
    );
    final maxBarHeight = s.xxxl * 2;
    final minBarHeight = s.xs;
    final duration = context.sbDuration(const Duration(milliseconds: 180));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < trend.length; i++) ...[
          if (i > 0) SizedBox(width: s.xs),
          Expanded(
            child: Semantics(
              label: pulseTrendPointSemanticLabel(
                trend[i].periodKey,
                trend[i].writingsRounded,
              ),
              excludeSemantics: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${trend[i].writingsRounded}',
                      maxLines: 1,
                      style: tt.labelSmall?.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                  SizedBox(height: s.xs),
                  AnimatedContainer(
                    duration: duration,
                    curve: Curves.easeOutCubic,
                    width: double.infinity,
                    height: maxWritings <= 0
                        ? minBarHeight
                        : math.max(
                            minBarHeight,
                            (trend[i].writingsRounded / maxWritings) *
                                maxBarHeight,
                          ),
                    decoration: BoxDecoration(
                      color: c.habitAccent('ocean').accent,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(r.control / 2),
                      ),
                    ),
                  ),
                  SizedBox(height: s.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      pulseTrendWeekCode(trend[i].periodKey),
                      maxLines: 1,
                      style: tt.labelSmall?.copyWith(
                        color: c.textSecondary,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TrendNumericFallback extends StatelessWidget {
  final List<PulseHeatmapTrendPoint> trend;
  final StreakBuddySpacing spacing;
  final StreakBuddyRadii radii;
  final TextTheme textTheme;
  final StreakBuddyColors colors;
  final double maxWidth;

  const _TrendNumericFallback({
    required this.trend,
    required this.spacing,
    required this.radii,
    required this.textTheme,
    required this.colors,
    required this.maxWidth,
  });

  @override
  Widget build(BuildContext context) {
    final s = spacing;
    final r = radii;
    final tt = textTheme;
    final c = colors;
    final twoColumns = maxWidth >= s.xxxl * 8;
    final columnWidth = twoColumns
        ? (maxWidth - s.sm) / 2
        : maxWidth;

    return Wrap(
      spacing: s.sm,
      runSpacing: s.xs,
      children: [
        for (final point in trend)
          SizedBox(
            width: columnWidth,
            child: Semantics(
              label: pulseTrendPointSemanticLabel(
                point.periodKey,
                point.writingsRounded,
              ),
              excludeSemantics: true,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: s.sm,
                  vertical: s.xs,
                ),
                decoration: BoxDecoration(
                  color: c.surfaceSubtle,
                  borderRadius: BorderRadius.circular(r.control),
                  border: Border.all(color: c.borderHairline, width: 1),
                ),
                child: Text(
                  '${point.periodKey} · ${point.writingsRounded}',
                  style: tt.labelMedium?.copyWith(
                    color: c.textPrimary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
