import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Compact privacy assurance pill (`"Only you can ever read this"`) pairing a
/// lock icon with the verified WCAG AA `statusActive` token palette.
class SbPrivacyBadge extends StatelessWidget {
  final String label;

  const SbPrivacyBadge({
    super.key,
    this.label = 'Only you can ever read this',
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: spacing.md,
            vertical: spacing.xs,
          ),
          decoration: BoxDecoration(
            color: colors.statusActive.container,
            borderRadius: BorderRadius.circular(radii.pill),
            border: Border.all(
              color: colors.statusActive.foreground.withValues(alpha: 0.25),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 14,
                color: colors.statusActive.foreground,
              ),
              SizedBox(width: spacing.xs),
              Flexible(
                child: Text(
                  label,
                  style: textTheme.labelMedium?.copyWith(
                    color: colors.statusActive.foreground,
                    fontWeight: FontWeight.w600,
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
