import 'package:material_ui/material_ui.dart';

import '../../../domain/models/habit_models.dart';
import '../app_theme.dart';

/// Standardized flat card surface (`surfaceCard` fill, `18dp` radius via
/// [StreakBuddyRadii.card], `1dp` `borderHairline`, `elevation: 0`) used across
/// all Streak Buddy screens.
class SbSurfaceCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final Color? borderColor;

  const SbSurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.backgroundColor,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;
    final borderRadius = BorderRadius.circular(radii.card);

    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    return Material(
      color: backgroundColor ?? colors.surfaceCard,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: borderRadius,
        side: BorderSide(color: borderColor ?? colors.borderHairline, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, borderRadius: borderRadius, child: content),
    );
  }
}

/// Pill chip pairing a distinct Material icon and text label for every
/// [StreakStatus] so status is never conveyed by color alone.
class SbStatusChip extends StatelessWidget {
  final StreakStatus status;

  const SbStatusChip({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final palette = context.sbColors.statusPalette(status);
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final labelStyle = Theme.of(context).textTheme.labelMedium
        ?.copyWith(color: palette.foreground, fontWeight: FontWeight.w600);

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: spacing.sm,
        vertical: spacing.xs,
      ),
      decoration: BoxDecoration(
        color: palette.container,
        borderRadius: BorderRadius.circular(radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            palette.icon,
            size: 14,
            color: palette.foreground,
            semanticLabel: null,
          ),
          SizedBox(width: spacing.xs),
          Flexible(
            child: Text(
              palette.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill displaying the remaining streak shield balance (`0..3`) with a shield
/// icon and tabular numerals.
class SbShieldPill extends StatelessWidget {
  final int shieldsRemaining;
  final bool showMax;

  const SbShieldPill({
    super.key,
    required this.shieldsRemaining,
    this.showMax = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final hasShields = shieldsRemaining > 0;
    final fg = hasShields
        ? colors.statusProtected.foreground
        : colors.textSecondary;
    final bg = hasShields
        ? colors.statusProtected.container
        : colors.surfaceSubtle;

    final display = showMax ? '$shieldsRemaining / 3' : '$shieldsRemaining';
    final semanticLabel = shieldsRemaining == 1
        ? '1 shield remaining'
        : '$shieldsRemaining shields remaining';

    return Semantics(
      label: semanticLabel,
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.sm,
            vertical: spacing.xs,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(radii.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.shield_rounded, size: 14, color: fg),
              SizedBox(width: spacing.xs),
              Text(
                display,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// High-contrast inline warning banner used for the Device-Loss Disclosure and
/// persistent local-storage reminder.
class SbWarningBanner extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;

  const SbWarningBanner({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.warning_amber_rounded,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label: 'Warning: $title. $message',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.lg),
        decoration: BoxDecoration(
          color: colors.warningContainer,
          borderRadius: BorderRadius.circular(radii.card),
          border: Border.all(
            color: colors.warning.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: colors.warning, size: 24),
            SizedBox(width: spacing.md),
            Expanded(
              child: ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.onWarningContainer,
                      ),
                    ),
                    SizedBox(height: spacing.xs),
                    Text(
                      message,
                      style: textTheme.bodyMedium?.copyWith(
                        color: colors.onWarningContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Recoverable inline error banner with live-region accessibility announcement
/// and optional Retry action button (`>= 48dp` touch target).
class SbErrorBanner extends StatelessWidget {
  final String title;
  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;
  final FocusNode? retryFocusNode;

  const SbErrorBanner({
    super.key,
    required this.title,
    required this.message,
    this.onRetry,
    this.retryLabel = 'Retry',
    this.retryFocusNode,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.lg),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(radii.card),
          border: Border.all(
            color: colors.error.withValues(alpha: 0.4),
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
                Icon(
                  Icons.error_outline_rounded,
                  color: colors.error,
                  size: 24,
                ),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                      SizedBox(height: spacing.xs),
                      Text(
                        message,
                        style: textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (onRetry != null) ...[
              SizedBox(height: spacing.md),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  focusNode: retryFocusNode,
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(retryLabel),
                  style: FilledButton.styleFrom(
                    backgroundColor: colors.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
