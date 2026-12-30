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

/// Smallest content width that fits two ranked heatmap cells side-by-side at
/// `>= 320dp` each (wide and roomy medium layouts only).
const double _kMinCellColumnWidth = 320;

/// Global Social Pulse heatmap (`/pulse/heatmap`).
///
/// Shows an accessible ranked regional grid/list (no map package) over the
/// selected `7d` / `30d` / `All` window, a colorblind-safe `L1`–`L5` heat scale
/// paired with pattern + `L#` + level name + numeric counts, and a persistent
/// **Approximate location & privacy** legend in every state.
///
/// Privacy invariants:
/// - Suppressed/empty views render the exact copy
///   [kPulseHeatmapSuppressedCopy] and never show `0` or a suppressed row.
/// - No client heatmap cache exists in this spec; offline/error states are
///   truthful placeholders with Retry and no cached timestamp or counts.
class PulseHeatmapScreen extends ConsumerStatefulWidget {
  const PulseHeatmapScreen({super.key});

  @override
  ConsumerState<PulseHeatmapScreen> createState() => _PulseHeatmapScreenState();
}

class _PulseHeatmapScreenState extends ConsumerState<PulseHeatmapScreen> {
  PulseHeatmapWindow _selectedWindow = kPulseHeatmapDefaultWindow;

  @override
  void initState() {
    super.initState();
    _selectedWindow = kPulseHeatmapDefaultWindow;
    Future.microtask(() async {
      if (!mounted) return;
      final controller = ref.read(pulseHeatmapControllerProvider.notifier);
      final state = ref.read(pulseHeatmapControllerProvider);
      final matchesQuery =
          state.window == _selectedWindow && state.topicId == null;
      // Avoid cancelling the controller's fresh in-flight initial load, but
      // force a reload when re-entering the route with stale in-memory data.
      if (matchesQuery && state.isLoading) return;
      await controller.setQuery(
        window: _selectedWindow,
        topicId: null,
        force: matchesQuery,
      );
    });
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.pulse);
    }
  }

  void _selectWindow(PulseHeatmapWindow window) {
    if (_selectedWindow != window) {
      setState(() => _selectedWindow = window);
    }
    unawaited(
      ref
          .read(pulseHeatmapControllerProvider.notifier)
          .setQuery(window: window, topicId: null),
    );
  }

  /// Recovery action from the suppressed/empty card.
  ///
  /// Switching from `7d`/`30d` to `all` requests the new window; tapping it
  /// while `all` is already selected still forces a fresh request instead of
  /// leaving a dead control.
  void _tryAllTime() {
    if (_selectedWindow != PulseHeatmapWindow.all) {
      setState(() => _selectedWindow = PulseHeatmapWindow.all);
    }
    unawaited(
      ref
          .read(pulseHeatmapControllerProvider.notifier)
          .setQuery(
            window: PulseHeatmapWindow.all,
            topicId: null,
            force: true,
          ),
    );
  }

  Future<void> _openTopic(PulseHeatmapCell cell) async {
    final location = Uri(
      path: '${AppRoutes.pulseHeatmap}/${cell.topicId}',
      queryParameters: <String, String>{
        'window': _selectedWindow.wireValue,
      },
    ).toString();
    await context.push(location);
    if (!mounted) return;
    // Returning from a drill-down restores the global heatmap query for the
    // selected window without leaking the drill-down topic filter.
    unawaited(
      ref
          .read(pulseHeatmapControllerProvider.notifier)
          .setQuery(window: _selectedWindow, topicId: null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;

    final rawState = ref.watch(pulseHeatmapControllerProvider);
    // While a topic drill-down owns the shared controller, the offstage
    // heatmap shows its own loading skeleton instead of the drill-down data.
    final state = rawState.topicId == null
        ? rawState
        : PulseHeatmapControllerState.loading(window: _selectedWindow);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: _goBack,
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Semantics(header: true, child: const Text('Global heatmap')),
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
              _selectedWindow,
              onSelectWindow: _selectWindow,
              onOpenTopic: _openTopic,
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
    PulseHeatmapControllerState state,
    PulseHeatmapWindow selectedWindow, {
    required ValueChanged<PulseHeatmapWindow> onSelectWindow,
    required Future<void> Function(PulseHeatmapCell cell) onOpenTopic,
  }) {
    final spacing = context.sbSpacing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _WindowSelector(
          selectedWindow: selectedWindow,
          onSelectWindow: onSelectWindow,
        ),
        SizedBox(height: spacing.md),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.md),
          child: const SbHeatScaleLegend(),
        ),
        SizedBox(height: spacing.md),
        _buildStateBody(context, state, onOpenTopic),
      ],
    );
  }

  Widget _buildStateBody(
    BuildContext context,
    PulseHeatmapControllerState state,
    Future<void> Function(PulseHeatmapCell cell) onOpenTopic,
  ) {
    final spacing = context.sbSpacing;
    final controller = ref.read(pulseHeatmapControllerProvider.notifier);

    if (state.isLoading) {
      return _HeatmapLoadingSkeleton(spacing: spacing);
    }

    if (state.isOffline || state.isError) {
      return SbOfflineErrorCard(
        isOffline: state.isOffline,
        errorCode: state.errorCode,
        errorMessage: state.errorMessage,
        surface: SbPulseTrendSurface.heatmap,
        onRetry: () => unawaited(controller.retry()),
      );
    }

    final response = state.response;
    if (response == null) {
      return _HeatmapLoadingSkeleton(spacing: spacing);
    }

    if (response.cells.isEmpty) {
      return SbEmptySuppressionCard(onTryAllTime: _tryAllTime);
    }

    final sortedCells = [...response.cells]..sort((a, b) {
      final byContributors = b.contributorsRounded.compareTo(
        a.contributorsRounded,
      );
      if (byContributors != 0) return byContributors;
      final byWritings = b.writingsRounded.compareTo(a.writingsRounded);
      if (byWritings != 0) return byWritings;
      final byRegion = a.regionCode.compareTo(b.regionCode);
      if (byRegion != 0) return byRegion;
      return a.topicId.compareTo(b.topicId);
    });

    final buckets = SbHeatLevelBuckets.fromValues(
      response.cells.map((cell) => cell.writingsRounded),
    );
    final topicLabels = <String, String>{
      for (final cell in response.cells)
        cell.topicId: ref.watch(
          pulseHeatmapTopicLabelProvider(cell.topicId),
        ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FreshnessCue(generatedAt: response.generatedAt),
        if (response.suppressedNotice) ...[
          SizedBox(height: spacing.sm),
          const SbInfoBanner(
            neutral: true,
            icon: Icons.info_outline_rounded,
            title: kPulseHeatmapSuppressedCopy,
            message:
                'Cells for other regions are shown below. Smaller groups are '
                'never shown as a zero row.',
          ),
        ],
        SizedBox(height: spacing.md),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns =
                constraints.maxWidth >= (_kMinCellColumnWidth * 2) + spacing.md;
            final cards = <Widget>[];
            for (var i = 0; i < sortedCells.length; i++) {
              final cell = sortedCells[i];
              final sameTopicCells = response.cells
                  .where(
                    (other) =>
                        other.topicId == cell.topicId &&
                        other.periodKey == cell.periodKey,
                  )
                  .toList(growable: false);
              final isRemainder = _isCountryRemainder(
                cell.regionCode,
                cell.regionLevel,
                sameTopicCells,
              );
              final topicLabel = topicLabels[cell.topicId] ?? cell.topicId;
              cards.add(
                SbHeatmapCellCard(
                  key: ValueKey<String>(
                    'heatmap-cell-${cell.topicId}-${cell.regionCode}',
                  ),
                  cell: cell,
                  rank: i + 1,
                  level: buckets.levelFor(cell.writingsRounded),
                  regionLabel: pulseHeatmapCellRegionLabel(
                    regionCode: cell.regionCode,
                    regionLevel: cell.regionLevel,
                    isCountryRemainder: isRemainder,
                  ),
                  descriptor: pulseHeatmapCellDescriptor(
                    regionLevel: cell.regionLevel,
                    isCountryRemainder: isRemainder,
                  ),
                  topicLabel: topicLabel,
                  onTap: () => unawaited(onOpenTopic(cell)),
                ),
              );
            }

            if (twoColumns) {
              final columnWidth = (constraints.maxWidth - spacing.md) / 2;
              return Wrap(
                spacing: spacing.md,
                runSpacing: spacing.md,
                children: [
                  for (final card in cards)
                    SizedBox(width: columnWidth, child: card),
                ],
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  if (i > 0) SizedBox(height: spacing.md),
                  cards[i],
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  bool _isCountryRemainder(
    String regionCode,
    PulseHeatmapRegionLevel regionLevel,
    List<PulseHeatmapCell> cells,
  ) {
    if (regionLevel != PulseHeatmapRegionLevel.country) return false;
    // The caller passes only cells of the same topic and period so a country
    // remainder is never inferred from another topic's emitted regions.
    return pulseHeatmapRegionDisplayLabel(
          regionCode: regionCode,
          regionLevel: regionLevel.wireValue,
          cells: cells,
        ) !=
        regionCode;
  }
}

class _WindowSelector extends StatelessWidget {
  final PulseHeatmapWindow selectedWindow;
  final ValueChanged<PulseHeatmapWindow> onSelectWindow;

  const _WindowSelector({
    required this.selectedWindow,
    required this.onSelectWindow,
  });

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<PulseHeatmapWindow>(
      showSelectedIcon: true,
      segments: [
        for (final window in const [
          PulseHeatmapWindow.sevenDays,
          PulseHeatmapWindow.thirtyDays,
          PulseHeatmapWindow.all,
        ])
          ButtonSegment<PulseHeatmapWindow>(
            value: window,
            label: Text(
              pulseHeatmapWindowShortLabel(window),
              semanticsLabel: pulseHeatmapWindowSemanticLabel(window),
            ),
          ),
      ],
      selected: <PulseHeatmapWindow>{selectedWindow},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          onSelectWindow(selection.first);
        }
      },
    );
  }
}

class _FreshnessCue extends StatelessWidget {
  final DateTime generatedAt;

  const _FreshnessCue({required this.generatedAt});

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

class _HeatmapLoadingSkeleton extends StatelessWidget {
  final StreakBuddySpacing spacing;

  const _HeatmapLoadingSkeleton({required this.spacing});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    Widget bar({required double height, double widthFactor = 1}) {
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
            'Loading collective trends…',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
        ),
        SizedBox(height: spacing.sm),
        for (var i = 0; i < 5; i++) ...[
          if (i > 0) SizedBox(height: spacing.md),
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
                      bar(height: spacing.md, widthFactor: 0.6),
                      SizedBox(height: spacing.sm),
                      bar(height: spacing.sm, widthFactor: 0.8),
                      SizedBox(height: spacing.sm),
                      bar(height: spacing.sm, widthFactor: 0.5),
                    ],
                  ),
                ),
                SizedBox(width: spacing.sm),
                Container(
                  width: spacing.md,
                  height: spacing.md,
                  decoration: BoxDecoration(
                    color: colors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(radii.pill),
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
