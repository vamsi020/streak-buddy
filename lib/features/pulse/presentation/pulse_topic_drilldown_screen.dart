import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/pulse/pulse_heatmap.dart';
import '../application/pulse_heatmap_providers.dart';
import 'widgets/pulse_heatmap_formatters.dart';
import 'widgets/sb_heat_state_widgets.dart';
import 'widgets/sb_heat_widgets.dart';

/// Parses the `/pulse/heatmap/:topicId?window=...` query value.
///
/// Defaults to [kPulseHeatmapDefaultWindow] (`30d`) when the parameter is
/// absent or unrecognized so deep links stay truthful and safe.
PulseHeatmapWindow pulseHeatmapWindowFromQuery(String? raw) {
  if (raw == null) return kPulseHeatmapDefaultWindow;
  final trimmed = raw.trim();
  for (final window in PulseHeatmapWindow.values) {
    if (window.wireValue == trimmed) {
      return window;
    }
  }
  return kPulseHeatmapDefaultWindow;
}

/// Social Pulse topic drill-down (`/pulse/heatmap/:topicId`).
///
/// Shows the canonical topic header from the cached catalog, a 12-week
/// complete-UTC-ISO-week trend with numeric labels on every bar (switching to
/// a numeric list/grid when labels cannot fit), top regions obeying the same
/// `k >= 20` + nearest-5 rules, and the persistent Approximate location &
/// privacy legend in every state.
///
/// The selected level `30d` window is passed from the heatmap; `Try All time`
/// re-requests the topic for the `all` window while the trend remains the last
/// up to 12 complete ISO weeks.
class PulseTopicDrilldownScreen extends ConsumerStatefulWidget {
  final String topicId;
  final PulseHeatmapWindow initialWindow;

  const PulseTopicDrilldownScreen({
    super.key,
    required this.topicId,
    this.initialWindow = kPulseHeatmapDefaultWindow,
  });

  @override
  ConsumerState<PulseTopicDrilldownScreen> createState() =>
      _PulseTopicDrilldownScreenState();
}

class _PulseTopicDrilldownScreenState
    extends ConsumerState<PulseTopicDrilldownScreen> {
  late PulseHeatmapWindow _selectedWindow;

  @override
  void initState() {
    super.initState();
    _selectedWindow = widget.initialWindow;
    Future.microtask(() async {
      if (!mounted) return;
      // Force a fresh topic request on route mount so re-entering a drill-down
      // never shows stale in-memory data from a previous visit.
      await ref
          .read(pulseHeatmapControllerProvider.notifier)
          .setQuery(
            window: _selectedWindow,
            topicId: widget.topicId,
            force: true,
          );
    });
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.pulseHeatmap);
    }
  }

  void _tryAllTime() {
    if (_selectedWindow != PulseHeatmapWindow.all) {
      setState(() => _selectedWindow = PulseHeatmapWindow.all);
    }
    unawaited(
      ref
          .read(pulseHeatmapControllerProvider.notifier)
          .setQuery(
            window: PulseHeatmapWindow.all,
            topicId: widget.topicId,
            force: true,
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;

    final rawState = ref.watch(pulseHeatmapControllerProvider);
    final matchesQuery =
        rawState.topicId == widget.topicId &&
        rawState.window == _selectedWindow;
    final state = matchesQuery
        ? rawState
        : PulseHeatmapControllerState.loading(
            window: _selectedWindow,
            topicId: widget.topicId,
          );

    final resolvedLabel = ref.watch(
      pulseHeatmapTopicLabelProvider(widget.topicId),
    );
    final topicLabel = resolvedLabel.trim().isEmpty
        ? widget.topicId
        : resolvedLabel;
    final usesIdFallback = topicLabel == widget.topicId;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _goBack,
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Semantics(header: true, child: const Text('Topic trends')),
        actions: [
          TextButton(
            onPressed: () => context.push(AppRoutes.pulseMethodology),
            child: const Text('Methodology'),
          ),
          SizedBox(width: spacing.xs),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isWide = width >= 840;
            final isMedium = width >= 600 && width < 840;
            final maxWidth = isWide
                ? 1040.0
                : isMedium
                ? 760.0
                : double.infinity;

            final mainColumn = _buildMainColumn(
              context,
              state,
              topicLabel: topicLabel,
              usesIdFallback: usesIdFallback,
            );

            if (isWide) {
              return Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            spacing.lg,
                            spacing.md,
                            spacing.lg,
                            spacing.xl,
                          ),
                          child: mainColumn,
                        ),
                      ),
                      SizedBox(width: spacing.lg),
                      SizedBox(
                        width: 320,
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            0,
                            spacing.md,
                            spacing.lg,
                            spacing.xl,
                          ),
                          child: const SbPrivacyLegendCard(),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }

            return Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          spacing.lg,
                          spacing.md,
                          spacing.lg,
                          spacing.xl,
                        ),
                        child: mainColumn,
                      ),
                    ),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: constraints.maxHeight * 0.42,
                      ),
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: colors.surfaceCanvas,
                          border: Border(
                            top: BorderSide(
                              color: colors.borderHairline,
                              width: 1,
                            ),
                          ),
                        ),
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            spacing.lg,
                            spacing.sm,
                            spacing.lg,
                            spacing.sm,
                          ),
                          child: const SbPrivacyLegendCard(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMainColumn(
    BuildContext context,
    PulseHeatmapControllerState state, {
    required String topicLabel,
    required bool usesIdFallback,
  }) {
    final spacing = context.sbSpacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _TopicHeaderCard(
          topicLabel: topicLabel,
          usesIdFallback: usesIdFallback,
        ),
        SizedBox(height: spacing.md),
        _buildStateBody(context, state),
      ],
    );
  }

  Widget _buildStateBody(
    BuildContext context,
    PulseHeatmapControllerState state,
  ) {
    final spacing = context.sbSpacing;
    final controller = ref.read(pulseHeatmapControllerProvider.notifier);

    if (state.isLoading) {
      return _DrilldownLoadingSkeleton(spacing: spacing);
    }

    if (state.isOffline || state.isError) {
      final notFound = isPulseTopicNotFoundError(state.errorCode);
      return SbOfflineErrorCard(
        isOffline: state.isOffline,
        errorCode: state.errorCode,
        errorMessage: state.errorMessage,
        surface: SbPulseTrendSurface.drilldown,
        notFound: notFound,
        onBackToHeatmap: () => context.go(AppRoutes.pulseHeatmap),
        onRetry: notFound ? null : () => unawaited(controller.retry()),
      );
    }

    final response = state.response;
    if (response == null) {
      return _DrilldownLoadingSkeleton(spacing: spacing);
    }

    final hasData =
        response.trend.isNotEmpty || response.topRegions.isNotEmpty;
    if (!hasData) {
      return SbEmptySuppressionCard(
        onTryAllTime: _tryAllTime,
        explanation:
            'Topic trends appear only once at least 20 distinct contributors '
            'have shared in a region for the selected window.',
      );
    }

    final topRegionBuckets = SbHeatLevelBuckets.fromValues(
      response.topRegions.map((region) => region.writingsRounded),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _DrilldownFreshnessCue(generatedAt: response.generatedAt),
        if (response.suppressedNotice) ...[
          SizedBox(height: spacing.sm),
          const SbInfoBanner(
            neutral: true,
            icon: Icons.info_outline_rounded,
            title: kPulseHeatmapSuppressedCopy,
            message:
                'Regions for other areas are shown below. Smaller groups are '
                'never shown as a zero row.',
          ),
        ],
        SizedBox(height: spacing.md),
        _TrendCard(response: response),
        SizedBox(height: spacing.lg),
        _TopRegionsSection(
          response: response,
          window: _selectedWindow,
          buckets: topRegionBuckets,
          topicId: widget.topicId,
        ),
      ],
    );
  }
}

class _TopicHeaderCard extends StatelessWidget {
  final String topicLabel;
  final bool usesIdFallback;

  const _TopicHeaderCard({
    required this.topicLabel,
    required this.usesIdFallback,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final labelStyle = usesIdFallback
        ? AppTheme.codeMono(textTheme, color: colors.textPrimary)
        : textTheme.titleLarge?.copyWith(color: colors.textPrimary);

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                label: topicLabel,
                child: ExcludeSemantics(
                  child: Text(
                    topicLabel,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: labelStyle,
                  ),
                ),
              ),
              const _MinKPill(),
            ],
          ),
          SizedBox(height: spacing.xs),
          Text(
            'Canonical topic · last 12 complete ISO weeks',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MinKPill extends StatelessWidget {
  const _MinKPill();

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      label: 'Minimum 20 distinct contributors',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.sm,
            vertical: spacing.xs,
          ),
          decoration: BoxDecoration(
            color: colors.statusProtected.container,
            borderRadius: BorderRadius.circular(radii.pill),
            border: Border.all(
              color: colors.statusProtected.foreground.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.groups_rounded,
                size: 14,
                color: colors.statusProtected.foreground,
              ),
              SizedBox(width: spacing.xs),
              Flexible(
                child: Text(
                  'k ≥ 20',
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.statusProtected.foreground,
                    fontWeight: FontWeight.w600,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrendCard extends StatelessWidget {
  final PulseHeatmapResponse response;

  const _TrendCard({required this.response});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Writings trend',
                  style: textTheme.titleMedium?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Text(
                pulseTrendMetaLabel(response.trend),
                style: textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.md),
          if (response.trend.isEmpty)
            Text(
              'No complete weekly trend yet.',
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            )
          else
            SbTrendBars(trend: response.trend),
          SizedBox(height: spacing.sm),
          Text(
            'Complete UTC ISO weeks · k ≥ 20 every week',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopRegionsSection extends StatelessWidget {
  final PulseHeatmapResponse response;
  final PulseHeatmapWindow window;
  final SbHeatLevelBuckets buckets;
  final String topicId;

  const _TopRegionsSection({
    required this.response,
    required this.window,
    required this.buckets,
    required this.topicId,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final windowLabel = pulseHeatmapWindowShortLabel(window);
    final meta = '$windowLabel · k ≥ 20 · rounded to 5';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: spacing.sm,
          runSpacing: spacing.xs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Top regions',
                style: textTheme.titleMedium?.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            Text(
              meta,
              style: textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
                fontFeatures: AppTheme.tabularFigures,
              ),
            ),
          ],
        ),
        SizedBox(height: spacing.sm),
        if (response.topRegions.isEmpty)
          Text(
            'No regions meet the 20+ threshold for this window.',
            style: textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
          )
        else
          for (var i = 0; i < response.topRegions.length; i++) ...[
            if (i > 0) SizedBox(height: spacing.sm),
            _buildRow(response.topRegions[i]),
          ],
      ],
    );
  }

  Widget _buildRow(PulseHeatmapTopRegion region) {
    // Scope the sibling-cell remainder check to this drill-down's topic so
    // unrelated topic cells can never relabel a country as a remainder.
    final topicCells = response.cells
        .where((cell) => cell.topicId == topicId)
        .toList(growable: false);
    final rawLabel = pulseHeatmapTopRegionDisplayLabel(
      regionCode: region.regionCode,
      regionLevel: region.regionLevel.wireValue,
      topRegions: response.topRegions,
      cells: topicCells,
    );
    final isRemainder = rawLabel.startsWith('Other areas in ');
    return SbTopRegionRow(
      key: ValueKey<String>('top-region-${region.regionCode}'),
      regionLabel: pulseHeatmapTopRegionLabel(
        regionCode: region.regionCode,
        regionLevel: region.regionLevel,
        isCountryRemainder: isRemainder,
      ),
      descriptor: pulseHeatmapTopRegionDescriptor(
        regionLevel: region.regionLevel,
        isCountryRemainder: isRemainder,
      ),
      level: buckets.levelFor(region.writingsRounded),
      contributorsRounded: region.contributorsRounded,
      writingsRounded: region.writingsRounded,
    );
  }
}

class _DrilldownFreshnessCue extends StatelessWidget {
  final DateTime generatedAt;

  const _DrilldownFreshnessCue({required this.generatedAt});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          formatPulseUpdatedUtc(generatedAt),
          style: AppTheme.codeMono(
            textTheme,
            color: colors.textSecondary,
          ).copyWith(fontFeatures: AppTheme.tabularFigures),
        ),
      ),
    );
  }
}

class _DrilldownLoadingSkeleton extends StatelessWidget {
  final StreakBuddySpacing spacing;

  const _DrilldownLoadingSkeleton({required this.spacing});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    Widget line({required double height, double widthFactor = 1}) {
      return FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: widthFactor,
        child: Container(
          height: height,
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(radii.pill),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            'Loading trend…',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        SizedBox(height: spacing.sm),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              line(height: spacing.md, widthFactor: 0.45),
              SizedBox(height: spacing.lg),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 12; i++) ...[
                    if (i > 0) SizedBox(width: spacing.xs),
                    Expanded(
                      child: Container(
                        height: i.isEven ? spacing.xxxl : spacing.xxl,
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(radii.pill),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        SizedBox(height: spacing.lg),
        for (var i = 0; i < 4; i++) ...[
          if (i > 0) SizedBox(height: spacing.sm),
          SbSurfaceCard(
            padding: EdgeInsets.all(spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: spacing.touchMin,
                  height: spacing.touchMin,
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(radii.iconBox),
                  ),
                ),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      line(height: spacing.md, widthFactor: 0.55),
                      SizedBox(height: spacing.sm),
                      line(height: spacing.sm, widthFactor: 0.8),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
