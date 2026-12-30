import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/pulse/pulse_contracts.dart';

/// Calm Weekly Quota Indicator card displaying `0 / 3` .. `3 / 3 used this week`
/// with tabular numerals, a 3-segment visual progress bar, helper copy, and a
/// conditional neutral explainer pointing to **"Extend an existing writing"**
/// when the weekly cap is full.
class SbPulseQuotaCard extends StatelessWidget {
  final PulseQuotaSnapshot quota;
  final bool compact;
  final VoidCallback? onExtendPressed;

  const SbPulseQuotaCard({
    super.key,
    required this.quota,
    this.compact = false,
    this.onExtendPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final isFull = !quota.canCreate;
    final fillColor = isFull
        ? colors.textSecondary
        : colors.statusProtected.foreground;
    final emptyColor = colors.surfaceSubtle;

    final semanticLabel = isFull
        ? 'Weekly quota: ${quota.used} of ${quota.limit} new writings used this week. '
              'You can still extend or edit any existing writing — edits never use a slot.'
        : 'Weekly quota: ${quota.used} of ${quota.limit} new writings used this week. '
              'Unlimited edits; deleting a writing this week refills a slot.';

    return Semantics(
      container: true,
      label: semanticLabel,
      child: SbSurfaceCard(
        padding: EdgeInsets.all(compact ? spacing.md : spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Wrap(
                spacing: spacing.sm,
                runSpacing: spacing.xs,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isFull
                            ? Icons.schedule_rounded
                            : Icons.edit_note_rounded,
                        size: 20,
                        color: fillColor,
                      ),
                      SizedBox(width: spacing.sm),
                      Flexible(
                        child: Text(
                          '${quota.used} / ${quota.limit} used this week',
                          style: textTheme.titleMedium?.copyWith(
                            fontFeatures: AppTheme.tabularFigures,
                            color: colors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    isFull
                        ? 'Cap reached'
                        : '${quota.remaining} left',
                    style: textTheme.labelMedium?.copyWith(
                      color: colors.textSecondary,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: spacing.sm),
            ExcludeSemantics(
              child: Row(
                children: [
                  for (var i = 0; i < quota.limit; i++) ...[
                    if (i > 0) SizedBox(width: spacing.xs),
                    Expanded(
                      child: AnimatedContainer(
                        duration: context.sbDuration(
                          const Duration(milliseconds: 180),
                        ),
                        height: 6,
                        decoration: BoxDecoration(
                          color: i < quota.used ? fillColor : emptyColor,
                          borderRadius: BorderRadius.circular(radii.pill),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(height: spacing.sm),
            ExcludeSemantics(
              child: Text(
                'Unlimited edits · Deleting a writing this week refills a slot.',
                style: textTheme.bodySmall?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
            if (isFull) ...[
              SizedBox(height: spacing.md),
              SbInfoBanner(
                neutral: true,
                icon: Icons.info_outline_rounded,
                title: 'Weekly limit reached',
                message:
                    "You've used all ${quota.limit} new writings this week. "
                    'You can still extend or edit any existing writing — edits never use a slot.',
                action: onExtendPressed == null
                    ? null
                    : TextButton.icon(
                        onPressed: onExtendPressed,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Extend an existing writing'),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
