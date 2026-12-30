import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../application/pulse_index_providers.dart';
import 'widgets/sb_methodology_widgets.dart';

/// Collective Wellbeing Index & Methodology (`/pulse/methodology`).
///
/// Shows the latest published snapshot week, GLOBAL and qualifying-country
/// snapshot cards with scores and explicit 95% confidence bands, the published
/// method, the four named dimensions, and non-diagnostic caveats.
///
/// When snapshots cannot be loaded (offline or unavailable), the screen keeps
/// the bundled `v1` method mirror and caveats readable and never claims cached
/// scores or bands. No individual or sub-threshold region rows are rendered.
class PulseMethodologyScreen extends ConsumerStatefulWidget {
  const PulseMethodologyScreen({super.key});

  @override
  ConsumerState<PulseMethodologyScreen> createState() =>
      _PulseMethodologyScreenState();
}

class _PulseMethodologyScreenState
    extends ConsumerState<PulseMethodologyScreen> {
  @override
  void initState() {
    super.initState();
    // Refresh on every route mount/remount while `load()` dedupes any fresh
    // in-flight request (initial cold mount stays a single request).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(ref.read(pulseIndexControllerProvider.notifier).load());
    });
  }

  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.pulse);
    }
  }

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final state = ref.watch(pulseIndexControllerProvider);

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => _goBack(context),
          tooltip: 'Back',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        title: Semantics(header: true, child: const Text('Wellbeing Index')),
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
                ? 720.0
                : double.infinity;

            final indexSection = _buildIndexSection(context, ref, state);
            final methodologySection = _buildMethodologySection(context, state);

            if (isWide) {
              // One scroll owner; logical reading order is index then methods.
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  spacing.lg,
                  spacing.md,
                  spacing.lg,
                  spacing.xl,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 3, child: indexSection),
                        SizedBox(width: spacing.lg),
                        Expanded(flex: 2, child: methodologySection),
                      ],
                    ),
                  ),
                ),
              );
            }

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                spacing.lg,
                spacing.md,
                spacing.lg,
                spacing.xl,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: maxWidth),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      indexSection,
                      SizedBox(height: spacing.xl),
                      methodologySection,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildIndexSection(
    BuildContext context,
    WidgetRef ref,
    PulseIndexDataState state,
  ) {
    final spacing = context.sbSpacing;
    final controller = ref.read(pulseIndexControllerProvider.notifier);
    void retry() => unawaited(controller.retry());

    if (state.isLoading) {
      return const _IndexLoadingSkeleton();
    }

    if (state.isOffline) {
      return _MethodologyUnavailableCard(
        methodVersion: state.method.version,
        onRetry: retry,
      );
    }

    if (state.hasError) {
      return SbErrorBanner(
        title: kPulseIndexErrorTitle,
        message: kPulseIndexErrorSafeMessage,
        onRetry: retry,
      );
    }

    final snapshots = _visibleSnapshots(state.snapshots);
    if (snapshots.isEmpty) {
      return _EmptyIndexCard(onRetry: retry);
    }

    final latest = _latestSnapshot(snapshots);
    final sorted = _sortSnapshots(snapshots);
    final latestVersion = latest.weightsVersion.trim().isEmpty
        ? state.method.version
        : latest.weightsVersion;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LatestSnapshotHeaderCard(
          latest: latest,
          weightsVersion: latestVersion,
        ),
        SizedBox(height: spacing.md),
        for (var i = 0; i < sorted.length; i++) ...[
          if (i > 0) SizedBox(height: spacing.md),
          SbSnapshotRegionCard(
            key: ValueKey<String>(
              'pulse-index-snapshot-${sorted[i].regionCode}-'
              '${sorted[i].periodKey}',
            ),
            snapshot: sorted[i],
            method: state.method,
          ),
        ],
      ],
    );
  }

  Widget _buildMethodologySection(
    BuildContext context,
    PulseIndexDataState state,
  ) {
    final method = state.method;
    if (state.isOffline) {
      return SbMethodologyCaveatsCard(
        method: method,
        title: pulseIndexBundledMethodTitle(method.version),
        dimensionNames: <String>[
          for (final dimension in PulseIndexDimension.values)
            method.dimensions[dimension]?.label ?? dimension.label,
        ],
        footnote: kPulseIndexOfflineFootnote,
      );
    }
    return _MethodologyBody(method: method);
  }
}

/// Filters out any snapshot row below the privacy floor or with a suppressed
/// `ZZ` region code so the UI can never render a sub-threshold row.
List<PulseIndexSnapshot> _visibleSnapshots(List<PulseIndexSnapshot> snapshots) {
  return snapshots
      .where(
        (snapshot) =>
            snapshot.regionCode != 'ZZ' &&
            snapshot.contributorCountRounded >= kPulseIndexMinK,
      )
      .toList(growable: false);
}

PulseIndexSnapshot _latestSnapshot(List<PulseIndexSnapshot> snapshots) {
  var latest = snapshots.first;
  for (final snapshot in snapshots.skip(1)) {
    final periodComparison = snapshot.periodKey.compareTo(latest.periodKey);
    if (periodComparison > 0) {
      latest = snapshot;
    } else if (periodComparison == 0 &&
        snapshot.publishedAt.isAfter(latest.publishedAt)) {
      latest = snapshot;
    }
  }
  return latest;
}

/// Orders `GLOBAL` first, then qualifying countries by human label/code.
List<PulseIndexSnapshot> _sortSnapshots(List<PulseIndexSnapshot> snapshots) {
  final sorted = List<PulseIndexSnapshot>.of(snapshots);
  sorted.sort((a, b) {
    final aGlobal = a.regionCode == 'GLOBAL';
    final bGlobal = b.regionCode == 'GLOBAL';
    if (aGlobal != bGlobal) return aGlobal ? -1 : 1;

    final byName = pulseIndexRegionDisplayLabel(a.regionCode)
        .toLowerCase()
        .compareTo(pulseIndexRegionDisplayLabel(b.regionCode).toLowerCase());
    if (byName != 0) return byName;

    final byCode = a.regionCode.compareTo(b.regionCode);
    if (byCode != 0) return byCode;

    return b.periodKey.compareTo(a.periodKey);
  });
  return sorted;
}

class _LatestSnapshotHeaderCard extends StatelessWidget {
  final PulseIndexSnapshot latest;
  final String weightsVersion;

  const _LatestSnapshotHeaderCard({
    required this.latest,
    required this.weightsVersion,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'COLLECTIVE WELLBEING INDEX',
            style: pulseIndexEyebrowStyle(textTheme, colors.textSecondary),
          ),
          SizedBox(height: spacing.xs),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Week ${latest.periodKey}',
                  style: textTheme.titleLarge?.copyWith(
                    color: colors.textPrimary,
                    fontFeatures: AppTheme.tabularFigures,
                  ),
                ),
              ),
              SbWeightsVersionPill(version: weightsVersion),
            ],
          ),
          SizedBox(height: spacing.xs),
          Text(
            'Complete UTC ISO week \u00b7 '
            '${formatPulseIndexWeekRange(latest.periodKey)}',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodologyBody extends StatelessWidget {
  final PulseIndexMethod method;

  const _MethodologyBody({required this.method});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _MethodologyHeaderCard(method: method),
        SizedBox(height: spacing.lg),
        _NamedDimensionsSection(method: method),
        SizedBox(height: spacing.lg),
        const _ConfidenceBandsCard(),
        SizedBox(height: spacing.lg),
        SbMethodologyCaveatsCard(method: method),
      ],
    );
  }
}

class _MethodologyHeaderCard extends StatelessWidget {
  final PulseIndexMethod method;

  const _MethodologyHeaderCard({required this.method});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'PUBLISHED METHOD',
            style: pulseIndexEyebrowStyle(textTheme, colors.textSecondary),
          ),
          SizedBox(height: spacing.xs),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Collective Wellbeing Index',
                  style: textTheme.titleLarge?.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              SbWeightsVersionPill(version: method.version),
            ],
          ),
          SizedBox(height: spacing.xs),
          Text(
            'Contributor-equal \u00b7 weekly UTC ISO week',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _NamedDimensionsSection extends StatelessWidget {
  final PulseIndexMethod method;

  const _NamedDimensionsSection({required this.method});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Named dimensions',
            style: textTheme.titleMedium?.copyWith(color: colors.textPrimary),
          ),
        ),
        SizedBox(height: spacing.sm),
        for (var i = 0; i < PulseIndexDimension.values.length; i++) ...[
          if (i > 0) SizedBox(height: spacing.sm),
          _DimensionDefinitionCard(
            label:
                method.dimensions[PulseIndexDimension.values[i]]?.label ??
                PulseIndexDimension.values[i].label,
            description:
                method.dimensions[PulseIndexDimension.values[i]]?.description ??
                PulseIndexDimension.values[i].description,
          ),
        ],
      ],
    );
  }
}

class _DimensionDefinitionCard extends StatelessWidget {
  final String label;
  final String description;

  const _DimensionDefinitionCard({
    required this.label,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: textTheme.titleMedium?.copyWith(color: colors.textPrimary),
          ),
          SizedBox(height: spacing.xs),
          Text(
            description,
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _ConfidenceBandsCard extends StatelessWidget {
  const _ConfidenceBandsCard();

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
          Semantics(
            header: true,
            child: Text(
              'Confidence bands',
              style: textTheme.titleMedium?.copyWith(color: colors.textPrimary),
            ),
          ),
          SizedBox(height: spacing.sm),
          Text(
            '95% contributor-level interval, minimum 5 points wide.',
            style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.xs),
          Text(
            'Scores and endpoints are rounded to nearest 5.',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.md),
          Text(
            'example: 65 [45\u201385]',
            style: textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          SizedBox(height: spacing.xs),
          const SbConfidenceBandBar(
            score: 65,
            band: PulseIndexBand(low: 45, high: 85),
          ),
        ],
      ),
    );
  }
}

class _EmptyIndexCard extends StatelessWidget {
  final VoidCallback onRetry;

  const _EmptyIndexCard({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.hourglass_empty_rounded,
              size: 28,
              color: colors.textSecondary,
            ),
            SizedBox(height: spacing.sm),
            Semantics(
              header: true,
              child: Text(
                kPulseIndexEmptyTitle,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            SizedBox(height: spacing.xs),
            Text(
              kPulseIndexEmptyExplanation,
              style: textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
            SizedBox(height: spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MethodologyUnavailableCard extends StatelessWidget {
  final String methodVersion;
  final VoidCallback onRetry;

  const _MethodologyUnavailableCard({
    required this.methodVersion,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final foreground = colors.onWarningContainer;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.lg),
        decoration: BoxDecoration(
          color: colors.warningContainer,
          borderRadius: BorderRadius.circular(radii.card),
          border: Border.all(
            color: colors.warning.withValues(alpha: 0.4),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.block_rounded, color: colors.warning, size: 24),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        kPulseIndexOfflineTitle,
                        style: textTheme.titleMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        pulseIndexOfflineMessage(methodVersion),
                        style: textTheme.bodyMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: spacing.sm),
            Container(
              padding: EdgeInsets.symmetric(
                horizontal: spacing.sm,
                vertical: spacing.xs,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radii.pill),
                border: Border.all(
                  color: foreground.withValues(alpha: 0.35),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_outlined, size: 14, color: foreground),
                  SizedBox(width: spacing.xs),
                  Flexible(
                    child: Text(
                      kPulseIndexNoCachedSnapshotsPill,
                      style: textTheme.labelMedium?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Retry'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IndexLoadingSkeleton extends StatelessWidget {
  const _IndexLoadingSkeleton();

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    Widget bar({double widthFactor = 1}) {
      return FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: widthFactor,
        child: Container(
          height: spacing.sm,
          decoration: BoxDecoration(
            color: colors.surfaceSubtle,
            borderRadius: BorderRadius.circular(radii.pill),
          ),
        ),
      );
    }

    Widget regionSkeleton() {
      return SbSurfaceCard(
        padding: EdgeInsets.all(spacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            bar(widthFactor: 0.35),
            SizedBox(height: spacing.xs),
            bar(widthFactor: 0.55),
            SizedBox(height: spacing.xs),
            bar(widthFactor: 0.25),
            SizedBox(height: spacing.md),
            for (
              var row = 0;
              row < PulseIndexDimension.values.length;
              row++
            ) ...[
              if (row > 0) SizedBox(height: spacing.md),
              Row(
                children: [
                  Expanded(child: bar(widthFactor: 0.55)),
                  SizedBox(width: spacing.sm),
                  Container(
                    width: spacing.xxl,
                    height: spacing.lg,
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(radii.control),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.xs),
              bar(widthFactor: 0.3),
              SizedBox(height: spacing.xs),
              Container(
                height: spacing.sm,
                decoration: BoxDecoration(
                  color: colors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(radii.pill),
                ),
              ),
            ],
          ],
        ),
      );
    }

    return Column(
      key: const ValueKey<String>('pulse-index-loading-skeleton'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            'Loading the Wellbeing Index\u2026',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ),
        SizedBox(height: spacing.sm),
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              bar(widthFactor: 0.45),
              SizedBox(height: spacing.sm),
              bar(widthFactor: 0.6),
              SizedBox(height: spacing.xs),
              bar(widthFactor: 0.8),
            ],
          ),
        ),
        SizedBox(height: spacing.md),
        regionSkeleton(),
        SizedBox(height: spacing.md),
        regionSkeleton(),
      ],
    );
  }
}
