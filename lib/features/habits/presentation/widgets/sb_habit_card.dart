import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/models/habit_models.dart';
import '../../application/habit_providers.dart';

/// Displays an active habit's icon, semantic accent, title, tabular streak
/// count, [SbStatusChip], [SbShieldPill], optional weekly progress bar, and a
/// physically separated `>= 48x48dp` [SbCheckInButton].
class SbHabitCard extends StatelessWidget {
  final HabitWithStreak item;
  final VoidCallback onOpenDetail;
  final VoidCallback onToggleCheckIn;
  final bool isBusy;

  const SbHabitCard({
    super.key,
    required this.item,
    required this.onOpenDetail,
    required this.onToggleCheckIn,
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
    final accent = colors.habitAccent(habit.colorKey);
    final statusLabel = colors.statusPalette(snapshot.streakStatus).label;

    final streakUnit = habit.frequencyType == FrequencyType.daily
        ? (snapshot.currentStreak == 1 ? 'day' : 'days')
        : (snapshot.currentStreak == 1 ? 'week' : 'weeks');
    final streakText = '${snapshot.currentStreak} $streakUnit';

    final isWeekly = habit.frequencyType == FrequencyType.weekly;
    final weeklySummary = snapshot.effectiveWeeklyTarget == 0
        ? 'Week paused'
        : '${snapshot.weeklyProgressCount} / '
              '${snapshot.effectiveWeeklyTarget} days this week';

    final cardSemantics = StringBuffer()
      ..write('${habit.title}, $streakText streak, status $statusLabel, ')
      ..write(
        snapshot.shieldsRemaining == 1
            ? '1 shield remaining'
            : '${snapshot.shieldsRemaining} shields remaining',
      );
    if (isWeekly) {
      cardSemantics.write(
        snapshot.effectiveWeeklyTarget == 0
            ? ', week paused'
            : ', ${snapshot.weeklyProgressCount} of '
                  '${snapshot.effectiveWeeklyTarget} days this week',
      );
    }
    cardSemantics.write('. Open details.');

    return SbSurfaceCard(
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
                      spacing.md,
                      spacing.sm,
                      spacing.md,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: accent.container,
                            borderRadius: BorderRadius.circular(radii.control),
                          ),
                          child: Icon(
                            HabitIcons.iconFor(habit.iconKey),
                            color: accent.onContainer,
                            size: 24,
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
                              SizedBox(height: spacing.sm),
                              Wrap(
                                spacing: spacing.sm,
                                runSpacing: spacing.xs,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    streakText,
                                    style: textTheme.labelLarge?.copyWith(
                                      color: colors.textPrimary,
                                      fontFeatures: AppTheme.tabularFigures,
                                    ),
                                  ),
                                  SbStatusChip(status: snapshot.streakStatus),
                                  SbShieldPill(
                                    shieldsRemaining: snapshot.shieldsRemaining,
                                  ),
                                ],
                              ),
                              if (isWeekly) ...[
                                SizedBox(height: spacing.sm),
                                Text(
                                  weeklySummary,
                                  style: textTheme.labelMedium?.copyWith(
                                    fontFeatures: AppTheme.tabularFigures,
                                  ),
                                ),
                                SizedBox(height: spacing.xs),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    radii.pill,
                                  ),
                                  child: LinearProgressIndicator(
                                    value: snapshot.effectiveWeeklyTarget <= 0
                                        ? 0
                                        : (snapshot.weeklyProgressCount /
                                                  snapshot
                                                      .effectiveWeeklyTarget)
                                              .clamp(0.0, 1.0),
                                    minHeight: 6,
                                    backgroundColor: colors.surfaceSubtle,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      accent.accent,
                                    ),
                                  ),
                                ),
                              ],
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
            padding: EdgeInsets.only(right: spacing.md),
            child: SbCheckInButton(
              habitTitle: habit.title,
              isCompletedToday: snapshot.isCompletedToday,
              accent: accent,
              isBusy: isBusy,
              onPressed: onToggleCheckIn,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dedicated `>= 48x48dp` one-tap check-in toggle button kept physically
/// separated from the habit card navigation tap area.
class SbCheckInButton extends StatelessWidget {
  final String habitTitle;
  final bool isCompletedToday;
  final HabitAccentPalette accent;
  final bool isBusy;
  final VoidCallback onPressed;

  const SbCheckInButton({
    super.key,
    required this.habitTitle,
    required this.isCompletedToday,
    required this.accent,
    required this.isBusy,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final duration = context.sbDuration(const Duration(milliseconds: 120));

    final semanticLabel = isCompletedToday
        ? "Undo today's check-in for $habitTitle"
        : 'Check in $habitTitle for today';

    return Semantics(
      button: true,
      toggled: isCompletedToday,
      enabled: !isBusy,
      label: semanticLabel,
      child: Tooltip(
        message: semanticLabel,
        child: InkResponse(
          onTap: isBusy ? null : onPressed,
          radius: spacing.touchMin / 2 + spacing.xs,
          containedInkWell: true,
          borderRadius: BorderRadius.circular(radii.control),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minWidth: spacing.touchMin,
              minHeight: spacing.touchMin,
            ),
            child: AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: spacing.touchMin,
              height: spacing.touchMin,
              decoration: BoxDecoration(
                color: isCompletedToday ? accent.accent : colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(radii.control),
                border: Border.all(
                  color: isCompletedToday ? accent.accent : colors.borderStrong,
                  width: isCompletedToday ? 2 : 1.5,
                ),
              ),
              child: Icon(
                Icons.check_rounded,
                size: 24,
                color: isCompletedToday
                    ? accent.onAccent
                    : colors.textSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
