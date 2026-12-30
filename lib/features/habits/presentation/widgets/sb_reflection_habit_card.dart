import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/models/habit_models.dart';
import '../../application/habit_providers.dart';
import 'sb_habit_card.dart';

/// Today card for an active `reflection` habit.
///
/// Keeps standard [SbHabitCard] behavior untouched while giving reflection
/// habits their ocean pen treatment, reflection helper copy, and a `48dp`
/// check-in control that opens the private Pulse editor (unchecked) or undoes
/// today's check-in (checked) without recording activity by itself.
class SbReflectionHabitCard extends StatelessWidget {
  final HabitWithStreak item;
  final VoidCallback onOpenDetail;
  final VoidCallback onCheckIn;
  final bool isBusy;

  const SbReflectionHabitCard({
    super.key,
    required this.item,
    required this.onOpenDetail,
    required this.onCheckIn,
    this.isBusy = false,
  });

  @override
  Widget build(BuildContext context) {
    final habit = item.habit;
    final snapshot = item.snapshot;
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final ocean = colors.habitAccent('ocean');
    final statusLabel = colors.statusPalette(snapshot.streakStatus).label;
    final isCompleted = snapshot.isCompletedToday;

    final unit = habit.frequencyType == FrequencyType.daily ? 'day' : 'week';
    final streakLabel = '${snapshot.currentStreak} $unit streak';

    final shieldsLabel = snapshot.shieldsRemaining == 1
        ? '1 shield remaining'
        : '${snapshot.shieldsRemaining} shields remaining';

    final cardSemantics = StringBuffer()
      ..write('${habit.title}, reflection habit, $streakLabel, ')
      ..write('status $statusLabel, $shieldsLabel. ')
      ..write('Double tap to open details.');

    final cardBorderColor = ocean.accent.withValues(
      alpha: isCompleted ? 0.5 : 0.3,
    );

    return SbSurfaceCard(
      borderColor: cardBorderColor,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              button: true,
              label: cardSemantics.toString(),
              onTap: onOpenDetail,
              child: ExcludeSemantics(
                child: InkWell(
                  onTap: onOpenDetail,
                  borderRadius: BorderRadius.horizontal(
                    left: Radius.circular(radii.card),
                  ),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      spacing.lg,
                      spacing.lg,
                      spacing.sm,
                      spacing.lg,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: ocean.container,
                            borderRadius: BorderRadius.circular(radii.iconBox),
                          ),
                          child: Icon(
                            Icons.edit_rounded,
                            color: ocean.onContainer,
                            size: 22,
                          ),
                        ),
                        SizedBox(width: spacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                habit.title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: textTheme.titleMedium,
                              ),
                              SizedBox(height: spacing.xs),
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.xs,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    streakLabel,
                                    style: textTheme.labelLarge?.copyWith(
                                      color: isCompleted
                                          ? ocean.onContainer
                                          : colors.textSecondary,
                                      fontFeatures: AppTheme.tabularFigures,
                                    ),
                                  ),
                                  SbStatusChip(status: snapshot.streakStatus),
                                  SbShieldPill(
                                    shieldsRemaining: snapshot.shieldsRemaining,
                                  ),
                                ],
                              ),
                              SizedBox(height: spacing.xs),
                              Text(
                                isCompleted
                                    ? 'Reflection · Checked in today'
                                    : 'Reflection · Write to check in',
                                style: textTheme.labelMedium?.copyWith(
                                  color: isCompleted
                                      ? ocean.onContainer
                                      : colors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(width: spacing.md),
          Padding(
            padding: EdgeInsets.only(right: spacing.lg),
            child: SbCheckInButton(
              habitTitle: habit.title,
              isCompletedToday: isCompleted,
              accent: ocean,
              isBusy: isBusy,
              isReflection: true,
              onPressed: onCheckIn,
            ),
          ),
        ],
      ),
    );
  }
}
