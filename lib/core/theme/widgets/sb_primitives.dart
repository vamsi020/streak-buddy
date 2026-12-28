import 'package:go_router/go_router.dart';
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
  final double? borderRadius;
  final List<BoxShadow>? boxShadow;

  const SbSurfaceCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.backgroundColor,
    this.borderColor,
    this.borderRadius,
    this.boxShadow,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;
    final resolvedRadius = BorderRadius.circular(borderRadius ?? radii.card);

    final content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    final card = Material(
      color: backgroundColor ?? colors.surfaceCard,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: resolvedRadius,
        side: BorderSide(color: borderColor ?? colors.borderHairline, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(onTap: onTap, borderRadius: resolvedRadius, child: content),
    );

    if (boxShadow == null || boxShadow!.isEmpty) {
      return card;
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: resolvedRadius,
        boxShadow: boxShadow,
      ),
      child: card,
    );
  }
}

/// Elevated Slate Kinetic hero card (`22dp` radius via
/// [StreakBuddyRadii.heroCard], `1dp` hairline border, and subtle theme-aware
/// ambient glow/shadow).
class SbHeroCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final VoidCallback? onTap;
  final Color? borderColor;

  const SbHeroCard({
    super.key,
    required this.child,
    this.padding,
    this.onTap,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Matches Slate Kinetic elevation tokens: subtle warm streak glow in dark
    // mode and crisp ambient drop shadow in light mode.
    final shadows = isDark
        ? [
            BoxShadow(
              color: colors.warning.withValues(alpha: 0.08),
              blurRadius: 24,
              offset: const Offset(0, 4),
            ),
          ]
        : [
            BoxShadow(
              color: colors.textPrimary.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ];

    return SbSurfaceCard(
      padding: padding,
      onTap: onTap,
      borderColor: borderColor,
      borderRadius: radii.heroCard,
      boxShadow: shadows,
      child: child,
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
    final border = hasShields
        ? colors.statusProtected.foreground.withValues(alpha: 0.25)
        : colors.borderHairline;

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
            border: Border.all(color: border, width: 1),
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

/// Calm informational banner sibling of [SbWarningBanner] using the
/// `statusActive` palette (no `"Warning: "` semantic prefix), or neutral
/// `surfaceSubtle` styling when [neutral] is `true`.
class SbInfoBanner extends StatelessWidget {
  final String title;
  final String message;
  final IconData icon;
  final bool neutral;
  final Widget? action;

  const SbInfoBanner({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.verified_user_outlined,
    this.neutral = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final backgroundColor =
        neutral ? colors.surfaceSubtle : colors.statusActive.container;
    final borderColor = neutral
        ? colors.borderHairline
        : colors.statusActive.foreground.withValues(alpha: 0.25);
    final iconColor =
        neutral ? colors.textSecondary : colors.statusActive.foreground;
    final titleColor =
        neutral ? colors.textPrimary : colors.statusActive.foreground;
    final bodyColor =
        neutral ? colors.textSecondary : colors.statusActive.foreground;

    return Semantics(
      container: true,
      label: '$title. $message',
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.all(spacing.lg),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(radii.card),
          border: Border.all(color: borderColor, width: 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: iconColor, size: 24),
                SizedBox(width: spacing.md),
                Expanded(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: textTheme.titleMedium?.copyWith(
                            color: titleColor,
                          ),
                        ),
                        SizedBox(height: spacing.xs),
                        Text(
                          message,
                          style: textTheme.bodyMedium?.copyWith(
                            color: bodyColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (action != null) ...[
              SizedBox(height: spacing.sm),
              Align(alignment: Alignment.centerRight, child: action),
            ],
          ],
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
  final Widget? action;

  const SbWarningBanner({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.warning_amber_rounded,
    this.action,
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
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
            if (action != null) ...[
              SizedBox(height: spacing.sm),
              Align(alignment: Alignment.centerRight, child: action),
            ],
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

/// Floating rounded-pill bottom navigation bar for Slice 1.
///
/// Intentionally exposes only the three implemented Slice 1 destinations:
/// - `0`: Today (`/`)
/// - `1`: Badges (`/badges`)
/// - `2`: Profile (`/profile`)
///
/// Never renders dead placeholder tabs for future slices.
class SbBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int>? onDestinationSelected;

  const SbBottomNav({
    super.key,
    required this.currentIndex,
    this.onDestinationSelected,
  });

  static const _destinations = [
    (
      label: 'Today',
      route: '/',
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
    ),
    (
      label: 'Badges',
      route: '/badges',
      icon: Icons.star_outline_rounded,
      activeIcon: Icons.star_rounded,
    ),
    (
      label: 'Profile',
      route: '/profile',
      icon: Icons.person_outline_rounded,
      activeIcon: Icons.person_rounded,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          spacing.lg,
          spacing.xs,
          spacing.lg,
          spacing.sm,
        ),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceCard,
                borderRadius: BorderRadius.circular(radii.navBar),
                border: Border.all(color: colors.borderHairline, width: 1),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: colors.textPrimary.withValues(alpha: 0.06),
                          blurRadius: 16,
                          offset: const Offset(0, 4),
                        ),
                      ],
              ),
              child: Padding(
                padding: EdgeInsets.all(spacing.xs),
                child: Row(
                  children: [
                    for (var i = 0; i < _destinations.length; i++)
                      Expanded(
                        child: _SbBottomNavItem(
                          label: _destinations[i].label,
                          icon: _destinations[i].icon,
                          activeIcon: _destinations[i].activeIcon,
                          selected: i == currentIndex,
                          onTap: () {
                            if (i == currentIndex) return;
                            if (onDestinationSelected != null) {
                              onDestinationSelected!(i);
                            } else {
                              context.go(_destinations[i].route);
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SbBottomNavItem extends StatelessWidget {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final bool selected;
  final VoidCallback onTap;

  const _SbBottomNavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final duration = context.sbDuration(const Duration(milliseconds: 140));

    final iconColor = selected ? colors.brandPrimary : colors.textSecondary;
    final labelColor = selected
        ? colors.brandOnPrimaryContainer
        : colors.textSecondary;

    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(radii.control),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: spacing.touchMin,
              minHeight: spacing.touchMin,
            ),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.symmetric(
                horizontal: spacing.sm,
                vertical: spacing.xs,
              ),
              decoration: BoxDecoration(
                color: selected
                    ? colors.brandPrimaryContainer
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(radii.control),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(selected ? activeIcon : icon, size: 22, color: iconColor),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: textTheme.labelSmall?.copyWith(
                      color: labelColor,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
