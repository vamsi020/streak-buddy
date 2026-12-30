import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Today header entry point to the Unified Ritual Home (`/ritual`).
///
/// `calendar` icon + `Ritual` label in the primary-container palette with a
/// `>= 48x48dp` touch target. Exposed with a stable **Ritual home** button
/// semantics label and matching tooltip.
class SbRitualEntryPill extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;

  const SbRitualEntryPill({
    super.key,
    required this.onPressed,
    this.label = 'Ritual',
  });

  /// Accessible button label announced by screen readers and used as tooltip.
  static const String semanticsLabel = 'Ritual home';

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      button: true,
      label: semanticsLabel,
      onTap: onPressed,
      child: Tooltip(
        message: semanticsLabel,
        child: ExcludeSemantics(
          child: InkWell(
            onTap: onPressed,
            borderRadius: BorderRadius.circular(radii.pill),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: spacing.touchMin,
                minHeight: spacing.touchMin,
              ),
              child: Container(
                alignment: Alignment.center,
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.md,
                  vertical: spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.brandPrimaryContainer,
                  borderRadius: BorderRadius.circular(radii.pill),
                  border: Border.all(
                    color: colors.brandPrimary.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 18,
                      color: colors.brandOnPrimaryContainer,
                    ),
                    SizedBox(width: spacing.xs),
                    Text(
                      label,
                      style: textTheme.labelLarge?.copyWith(
                        color: colors.brandOnPrimaryContainer,
                        fontWeight: FontWeight.w700,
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
