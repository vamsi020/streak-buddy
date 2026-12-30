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

    final isCompleted = snapshot.isCompletedToday;
    final isProtected = snapshot.streakStatus == StreakStatus.protected;
    final cardBorderColor = isCompleted
        ? accent.accent.withValues(alpha: 0.45)
        : isProtected
        ? colors.statusProtected.foreground.withValues(alpha: 0.35)
        : colors.borderHairline;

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
                            color: accent.container,
                            borderRadius: BorderRadius.circular(radii.iconBox),
                          ),
                          child: Icon(
                            HabitIcons.iconFor(habit.iconKey),
                            color: accent.onContainer,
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
                                    streakText,
                                    style: textTheme.labelLarge?.copyWith(
                                      color: isCompleted
                                          ? accent.onContainer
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
            padding: EdgeInsets.only(right: spacing.lg),
            child: SbCheckInButton(
              habitTitle: habit.title,
              isCompletedToday: isCompleted,
              accent: accent,
              isBusy: isBusy,
              isAtRisk: snapshot.streakStatus == StreakStatus.atRisk,
              isProtected: isProtected,
              onPressed: onToggleCheckIn,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dedicated `>= 48x48dp` circular one-tap check-in toggle button kept
/// physically separated from the habit card navigation tap area.
class SbCheckInButton extends StatelessWidget {
  final String habitTitle;
  final bool isCompletedToday;
  final HabitAccentPalette accent;
  final bool isBusy;
  final bool isAtRisk;
  final bool isProtected;

  /// When `true`, renders the reflection habit treatment: an ocean pen control
  /// when unchecked and an ocean check fill when checked in today.
  final bool isReflection;
  final VoidCallback onPressed;

  const SbCheckInButton({
    super.key,
    required this.habitTitle,
    required this.isCompletedToday,
    required this.accent,
    required this.isBusy,
    required this.onPressed,
    this.isAtRisk = false,
    this.isProtected = false,
    this.isReflection = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final duration = context.sbDuration(const Duration(milliseconds: 140));

    final semanticLabel = isReflection
        ? (isCompletedToday
              ? "Undo today's check-in for $habitTitle"
              : 'Write a reflection to check in $habitTitle')
        : (isCompletedToday
              ? "Undo today's check-in for $habitTitle"
              : 'Check in $habitTitle for today');

    final Color fillColor;
    final Color borderColor;
    final IconData iconData;
    final Color iconColor;
    if (isReflection) {
      fillColor = isCompletedToday ? accent.accent : accent.container;
      borderColor = accent.accent;
      iconData = isCompletedToday ? Icons.check_rounded : Icons.edit_rounded;
      iconColor = isCompletedToday ? accent.onAccent : accent.onContainer;
    } else {
      fillColor = isCompletedToday
          ? accent.accent
          : isProtected
          ? colors.statusProtected.container
          : colors.surfaceSubtle;
      borderColor = isCompletedToday
          ? accent.accent
          : isAtRisk
          ? colors.brandPrimary
          : isProtected
          ? colors.statusProtected.foreground.withValues(alpha: 0.4)
          : colors.borderStrong;
      iconData = isCompletedToday
          ? Icons.check_rounded
          : isAtRisk
          ? Icons.priority_high_rounded
          : isProtected
          ? Icons.shield_rounded
          : Icons.check_rounded;
      iconColor = isCompletedToday
          ? accent.onAccent
          : isAtRisk
          ? colors.brandPrimary
          : isProtected
          ? colors.statusProtected.foreground
          : colors.textSecondary;
    }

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
          borderRadius: BorderRadius.circular(radii.pill),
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
                color: fillColor,
                shape: BoxShape.circle,
                border: Border.all(
                  color: borderColor,
                  width: isCompletedToday ? 2 : 1.5,
                ),
              ),
              child: Icon(iconData, size: 22, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
