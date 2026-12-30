import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/pulse/pulse_heatmap.dart';
import '../../../../domain/pulse/pulse_models.dart';
import '../../../../domain/sync/sync_contracts.dart';

/// Which collective-trend surface owns an offline/error card (chooses the
/// subject copy without duplicating layout logic).
enum SbPulseTrendSurface { heatmap, drilldown }

/// Suppressed/empty collective-trend card.
///
/// Always renders the exact copy [kPulseHeatmapSuppressedCopy] and a `20+`
/// threshold badge — never a `0` count. Offers a `Try All time` recovery action
/// and a persistent footnote explaining that smaller groups never get a count.
class SbEmptySuppressionCard extends StatelessWidget {
  final VoidCallback? onTryAllTime;
  final String explanation;
  final String footnote;

  const SbEmptySuppressionCard({
    super.key,
    required this.onTryAllTime,
    this.explanation =
        'Regions and topics appear only once at least 20 distinct '
        'contributors have shared in the selected window.',
    this.footnote = 'No count is shown for smaller groups.',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    const title = kPulseHeatmapSuppressedCopy;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            label: 'Minimum 20 distinct contributors. $title. $explanation. '
                '$footnote',
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: spacing.sm,
                      vertical: spacing.xs,
                    ),
                    decoration: BoxDecoration(
                      color: colors.statusProtected.container,
                      borderRadius: BorderRadius.circular(radii.pill),
                      border: Border.all(
                        color: colors.statusProtected.foreground.withValues(
                          alpha: 0.25,
                        ),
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
                            '20+ distinct contributors',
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
                  SizedBox(height: spacing.md),
                  Text(
                    title,
                    style: textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                  SizedBox(height: spacing.xs),
                  Text(
                    explanation,
                    style: textTheme.bodyMedium?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  SizedBox(height: spacing.sm),
                  Text(
                    footnote,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: spacing.md),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: onTryAllTime,
              icon: const Icon(Icons.history_rounded, size: 18),
              label: const Text('Try All time'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Calm offline/unavailable/error placeholder with Retry and explicit
/// no-cached-data copy.
///
/// Never renders cached counts, scores, or a fabricated “last updated”
/// timestamp. The offline variant uses the calm warning palette with a
/// circle-slash icon; true request failures use the error palette.
class SbOfflineErrorCard extends StatelessWidget {
  final bool isOffline;
  final String? errorCode;
  final String? errorMessage;
  final VoidCallback? onRetry;
  final bool isRetrying;
  final SbPulseTrendSurface surface;
  final bool notFound;
  final VoidCallback? onBackToHeatmap;

  const SbOfflineErrorCard({
    super.key,
    required this.isOffline,
    this.errorCode,
    this.errorMessage,
    this.onRetry,
    this.isRetrying = false,
    this.surface = SbPulseTrendSurface.heatmap,
    this.notFound = false,
    this.onBackToHeatmap,
  });

  String get _subject => switch (surface) {
    SbPulseTrendSurface.heatmap => 'Collective trends',
    SbPulseTrendSurface.drilldown => 'Topic trends',
  };

  bool get _isAuthUnavailable =>
      errorCode == SyncErrorCode.authRequired ||
      errorCode == SyncErrorCode.sessionExpired;

  String get _title {
    if (notFound) return 'Topic not found';
    if (isOffline) return "You're offline";
    return "Couldn't load trends";
  }

  String get _message {
    if (notFound) {
      return 'This topic could not be found. It may have been renamed or '
          'retired.';
    }
    if (isOffline) {
      if (_isAuthUnavailable) {
        return '$_subject need a cloud connection. Nothing is saved on this '
            'device.';
      }
      return '$_subject need a connection. Nothing is saved on this device.';
    }
    return '$_subject need a connection. Nothing is saved on this device, so '
        'no scores or counts are shown offline.';
  }

  String? get _detail {
    if (notFound || isOffline) return null;
    final raw = errorMessage?.trim();
    if (raw == null || raw.isEmpty) return null;
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final useErrorPalette = !isOffline;
    final backgroundColor = useErrorPalette
        ? colors.errorContainer
        : colors.warningContainer;
    final foregroundColor = useErrorPalette
        ? colors.onErrorContainer
        : colors.onWarningContainer;
    final accentColor = useErrorPalette ? colors.error : colors.warning;
    final icon = notFound
        ? Icons.search_off_rounded
        : isOffline
        ? Icons.block_rounded
        : Icons.error_outline_rounded;
    final detail = _detail;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.lg),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(radii.card),
          border: Border.all(
            color: accentColor.withValues(alpha: 0.4),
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
                Icon(icon, color: accentColor, size: 24),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _title,
                        style: textTheme.titleMedium?.copyWith(
                          color: foregroundColor,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        _message,
                        style: textTheme.bodyMedium?.copyWith(
                          color: foregroundColor,
                        ),
                      ),
                      if (detail != null) ...[
                        SizedBox(height: spacing.xs),
                        Text(
                          detail,
                          style: textTheme.bodySmall?.copyWith(
                            color: foregroundColor,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (isOffline) ...[
              SizedBox(height: spacing.sm),
              _NoCachedSnapshotPill(foregroundColor: foregroundColor),
            ],
            SizedBox(height: spacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: notFound
                  ? FilledButton.icon(
                      onPressed: onBackToHeatmap,
                      icon: const Icon(Icons.grid_view_rounded, size: 18),
                      label: const Text('Back to heatmap'),
                      style: useErrorPalette
                          ? FilledButton.styleFrom(
                              backgroundColor: colors.error,
                              foregroundColor:
                                  Theme.of(context).colorScheme.onError,
                            )
                          : null,
                    )
                  : FilledButton.icon(
                      onPressed: isRetrying ? null : onRetry,
                      icon: isRetrying
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Theme.of(context).colorScheme.onPrimary,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('Retry'),
                      style: useErrorPalette
                          ? FilledButton.styleFrom(
                              backgroundColor: colors.error,
                              foregroundColor:
                                  Theme.of(context).colorScheme.onError,
                            )
                          : null,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoCachedSnapshotPill extends StatelessWidget {
  final Color foregroundColor;

  const _NoCachedSnapshotPill({required this.foregroundColor});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: spacing.xs,
      ),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radii.pill),
        border: Border.all(
          color: foregroundColor.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_outlined, size: 14, color: foregroundColor),
          SizedBox(width: spacing.xs),
          Flexible(
            child: Text(
              'No cached snapshot on this device',
              style: textTheme.labelMedium?.copyWith(
                color: foregroundColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `Collective pulse` entry card rendered below the Weekly Quota card on
/// `/pulse`, stating the privacy posture up front and linking to the global
/// heatmap and methodology routes.
class SbPulseCollectiveEntryCard extends StatelessWidget {
  final VoidCallback? onHeatmap;
  final VoidCallback? onMethodology;

  const SbPulseCollectiveEntryCard({
    super.key,
    this.onHeatmap,
    this.onMethodology,
  });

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
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.public_rounded,
                size: 22,
                color: colors.statusProtected.foreground,
              ),
              SizedBox(width: spacing.sm),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    'Collective pulse',
                    style: textTheme.titleMedium?.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.xs),
          Text(
            'Aggregate trends · 20+ distinct contributors · rounded to 5',
            style: textTheme.bodySmall?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          SizedBox(height: spacing.md),
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.sm,
            children: [
              FilledButton.icon(
                onPressed: onHeatmap,
                icon: const Icon(Icons.grid_view_rounded, size: 18),
                label: const Text('Heatmap'),
              ),
              OutlinedButton(
                onPressed: onMethodology,
                child: const Text('Methodology'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Edge Function `get-pulse-heatmap` machine error code returned with HTTP 400
/// when a `topic_id` is unknown, cyclic, or dangling after alias resolution.
const String _kInvalidTopicErrorCode = 'invalid_topic';

/// Convenience predicate used by the heatmap/drill-down screens to classify a
/// controller error as a missing topic (renders `Back to heatmap`).
///
/// The heatmap Edge Function returns `invalid_topic` for unknown deep links;
/// [PulseErrorCode.writingNotFound] is kept for the existing not-found mapping.
bool isPulseTopicNotFoundError(String? errorCode) {
  return errorCode == PulseErrorCode.writingNotFound ||
      errorCode == _kInvalidTopicErrorCode;
}
