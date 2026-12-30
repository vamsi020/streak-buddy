import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/widgets/sb_primitives.dart';
import '../../../../domain/models/habit_models.dart';
import '../../../../domain/pulse/pulse_contracts.dart';
import '../../../habits/application/habit_providers.dart';
import 'pulse_formatters.dart';

/// Shared monospace eyebrow recipe used by the ritual metric cards and the
/// Weekly Reset Card (`HABIT STREAK`, `REFLECTION STREAK`, `SUGGESTED QUESTION`,
/// `MON–SUN`, etc.).
TextStyle _eyebrowStyle(BuildContext context, {Color? color}) {
  final colors = context.sbColors;
  final textTheme = Theme.of(context).textTheme;
  return AppTheme.codeMono(
    textTheme,
    color: color ?? colors.textSecondary,
  ).copyWith(
    fontSize: textTheme.labelSmall?.fontSize,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
  );
}

String _pluralize(int count, String singular, String plural) {
  return count == 1 ? singular : plural;
}

String _habitStreakValue(int value, FrequencyType frequencyType) {
  final unit = frequencyType == FrequencyType.daily ? 'day' : 'week';
  return '$value ${_pluralize(value, unit, '${unit}s')}';
}

String _activeHabitCountLabel(int count) {
  return '$count active ${_pluralize(count, 'habit', 'habits')}';
}

String _reflectionHabitCountLabel(int count) {
  return '$count reflection ${_pluralize(count, 'habit', 'habits')}';
}

class _RitualIconBox extends StatelessWidget {
  final IconData icon;
  final Color backgroundColor;
  final Color iconColor;

  const _RitualIconBox({
    required this.icon,
    required this.backgroundColor,
    required this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    final radii = context.sbRadii;
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radii.iconBox),
      ),
      child: Icon(icon, color: iconColor, size: 22),
    );
  }
}

/// Habits section counter card (`Habit Streak`) derived strictly from
/// `StreakEngine` active-habit snapshots — never includes reflection weeks.
///
/// Leading habit = active habit with highest `currentStreak` (first in Today's
/// active ordering on ties); unit follows the leading habit's frequency.
/// `Best` = highest `longestStreak` among active habits (same frequency unit).
class SbHabitStreakCounter extends StatelessWidget {
  final List<HabitWithStreak> items;

  const SbHabitStreakCounter({super.key, required this.items});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return const SizedBox.shrink();
    }
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    var leading = items.first;
    var bestStreak = items.first.snapshot.longestStreak;
    for (final item in items.skip(1)) {
      // Strictly greater keeps the first habit in Today's active ordering on
      // ties.
      if (item.snapshot.currentStreak > leading.snapshot.currentStreak) {
        leading = item;
      }
      if (item.snapshot.longestStreak > bestStreak) {
        bestStreak = item.snapshot.longestStreak;
      }
    }

    final leadingFrequency = leading.habit.frequencyType;
    final value = _habitStreakValue(
      leading.snapshot.currentStreak,
      leadingFrequency,
    );
    final bestValue = _habitStreakValue(bestStreak, leadingFrequency);
    final activeCountLabel = _activeHabitCountLabel(items.length);

    final semanticsLabel =
        'Habit Streak, $value. Best $bestValue. $activeCountLabel.';

    return Semantics(
      container: true,
      label: semanticsLabel,
      child: SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: ExcludeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _RitualIconBox(
                icon: Icons.local_fire_department_rounded,
                backgroundColor: colors.warningContainer,
                iconColor: colors.onWarningContainer,
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('HABIT STREAK', style: _eyebrowStyle(context)),
                    SizedBox(height: spacing.xs),
                    Wrap(
                      spacing: spacing.lg,
                      runSpacing: spacing.sm,
                      crossAxisAlignment: WrapCrossAlignment.end,
                      children: [
                        Text(
                          value,
                          style: textTheme.headlineMedium?.copyWith(
                            fontSize: 34,
                            height: 1.0,
                            letterSpacing: -1.0,
                            color: colors.textPrimary,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              activeCountLabel,
                              style: textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                            Text(
                              'Best $bestValue',
                              style: textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w600,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Reflections section counter card (`Reflection Streak`) derived strictly from
/// `ReflectionStreakEngine` weekly Monday–Sunday activity weeks.
///
/// Shows `N weeks` (`0 weeks` is a real value), `MON–SUN`, `No shields`, the
/// current week-status pill (`This week counted` / `This week open`), helper
/// copy, and the `Free write` action. Never blended with habit metrics.
class SbReflectionStreakCard extends StatelessWidget {
  final ReflectionStreakSnapshot snapshot;
  final VoidCallback onFreeWrite;

  const SbReflectionStreakCard({
    super.key,
    required this.snapshot,
    required this.onFreeWrite,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final ocean = colors.habitAccent('ocean');

    final weeksValue =
        '${snapshot.currentStreakWeeks} '
        '${_pluralize(snapshot.currentStreakWeeks, 'week', 'weeks')}';

    final weekCounted = snapshot.hasActivityThisWeek;
    final weekPillLabel = weekCounted ? 'This week counted' : 'This week open';
    final weekPalette = weekCounted
        ? colors.statusActive
        : colors.statusProtected;
    final weekPillIcon = weekCounted
        ? Icons.check_circle_rounded
        : Icons.schedule_rounded;

    final String helper;
    if (weekCounted) {
      helper = 'One writing each Mon–Sun week keeps it going.';
    } else if (snapshot.currentStreakWeeks >= 1) {
      helper = 'Write once by Sunday to keep it going.';
    } else {
      helper = 'Write once this week to start your streak.';
    }

    final semanticsLabel =
        'Reflection Streak, $weeksValue. MON–SUN. $weekPillLabel. '
        '$helper No shields.';

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            label: semanticsLabel,
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _RitualIconBox(
                        icon: Icons.edit_rounded,
                        backgroundColor: ocean.container,
                        iconColor: ocean.onContainer,
                      ),
                      SizedBox(width: spacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'REFLECTION STREAK',
                              style: _eyebrowStyle(context),
                            ),
                            SizedBox(height: spacing.xs),
                            Wrap(
                              spacing: spacing.lg,
                              runSpacing: spacing.sm,
                              crossAxisAlignment: WrapCrossAlignment.end,
                              children: [
                                Text(
                                  weeksValue,
                                  style: textTheme.headlineMedium?.copyWith(
                                    fontSize: 34,
                                    height: 1.0,
                                    letterSpacing: -1.0,
                                    color: colors.textPrimary,
                                    fontFeatures: AppTheme.tabularFigures,
                                  ),
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'MON–SUN',
                                      style: _eyebrowStyle(context),
                                    ),
                                    Text(
                                      'No shields',
                                      style: textTheme.labelMedium?.copyWith(
                                        color: colors.textSecondary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: spacing.md),
                  _RitualPalettePill(
                    label: weekPillLabel,
                    icon: weekPillIcon,
                    foreground: weekPalette.foreground,
                    background: weekPalette.container,
                  ),
                  SizedBox(height: spacing.sm),
                  Text(
                    helper,
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: spacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: onFreeWrite,
              style: TextButton.styleFrom(foregroundColor: context.sbLinkColor),
              child: const Text('Free write'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RitualPalettePill extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;

  const _RitualPalettePill({
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
  });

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
        color: background,
        borderRadius: BorderRadius.circular(radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foreground),
          SizedBox(width: spacing.xs),
          Flexible(
            child: Text(
              label,
              style: textTheme.labelMedium?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact `/ritual` habit row (icon box, title, meta line, status chip,
/// trailing chevron) that opens `/habits/:id`.
///
/// Hosts no check-in control — check-ins remain on Today and the Pulse editor.
class SbRitualHabitRow extends StatelessWidget {
  final HabitWithStreak item;
  final VoidCallback onTap;

  const SbRitualHabitRow({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final habit = item.habit;
    final snapshot = item.snapshot;
    final statusLabel = colors.statusPalette(snapshot.streakStatus).label;

    final unit = habit.frequencyType == FrequencyType.daily ? 'day' : 'week';
    final streakPhrase = '${snapshot.currentStreak} $unit streak';
    final meta = habit.habitKind.isReflection
        ? 'Reflection habit · $streakPhrase'
        : '${habit.frequencyType == FrequencyType.daily ? 'Daily' : 'Weekly'}'
              ' · $streakPhrase';

    final semanticsLabel =
        '${habit.title}, $meta, status $statusLabel. '
        'Double tap to open habit details.';

    final HabitAccentPalette accent;
    final IconData iconData;
    if (habit.habitKind.isReflection) {
      accent = colors.habitAccent('ocean');
      iconData = Icons.edit_rounded;
    } else {
      accent = colors.habitAccent(habit.colorKey);
      iconData = HabitIcons.iconFor(habit.iconKey);
    }

    return Semantics(
      button: true,
      label: semanticsLabel,
      onTap: onTap,
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          onTap: onTap,
          padding: EdgeInsets.all(spacing.lg),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final stackChip =
                  constraints.maxWidth < 260 ||
                  MediaQuery.textScalerOf(context).scale(1) >= 1.5;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RitualIconBox(
                    icon: iconData,
                    backgroundColor: accent.container,
                    iconColor: accent.onContainer,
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
                        Text(
                          meta,
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.textSecondary,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                        if (stackChip) ...[
                          SizedBox(height: spacing.sm),
                          SbStatusChip(status: snapshot.streakStatus),
                        ],
                      ],
                    ),
                  ),
                  if (!stackChip) ...[
                    SizedBox(width: spacing.sm),
                    SbStatusChip(status: snapshot.streakStatus),
                  ],
                  SizedBox(width: spacing.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: colors.textSecondary,
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Empty Habits section card shown when there are zero active habits.
///
/// The Habit Streak counter is omitted entirely rather than showing a fake
/// `0 days`.
class SbRitualHabitsEmptyCard extends StatelessWidget {
  final VoidCallback? onCreateHabit;

  const SbRitualHabitsEmptyCard({super.key, required this.onCreateHabit});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: colors.brandPrimaryContainer,
                borderRadius: BorderRadius.circular(radii.card),
              ),
              child: ExcludeSemantics(
                child: Icon(
                  Icons.add_rounded,
                  color: colors.brandOnPrimaryContainer,
                  size: 30,
                ),
              ),
            ),
          ),
          SizedBox(height: spacing.lg),
          Text(
            'No habits yet',
            textAlign: TextAlign.center,
            style: textTheme.titleLarge,
          ),
          SizedBox(height: spacing.sm),
          Text(
            'Create a habit or add a reflection habit to get started.',
            textAlign: TextAlign.center,
            style: textTheme.bodyMedium?.copyWith(color: colors.textSecondary),
          ),
          SizedBox(height: spacing.xl),
          OutlinedButton(
            onPressed: onCreateHabit,
            style: OutlinedButton.styleFrom(
              foregroundColor: context.sbLinkColor,
            ),
            child: const Text('Create habit'),
          ),
        ],
      ),
    );
  }
}

/// Weekly Reset Card (`SbHeroCard`) embedded at the top of `/ritual`.
///
/// Renders either a deterministic single unread cached-pool question suggestion
/// or the `All caught up` state with `Free write` / `My writings` actions. The
/// card never adds habit and reflection metrics and never marks a question read
/// without a saved writing.
class SbWeeklyResetCard extends StatelessWidget {
  final int activeHabitCount;
  final int reflectionHabitCount;
  final PulseQuestion? suggestedQuestion;
  final String? suggestedFamilyLabel;
  final String? suggestedTopicLabel;
  final VoidCallback onWriteSuggested;
  final VoidCallback onAllQuestions;
  final VoidCallback onFreeWrite;
  final VoidCallback onMyWritings;

  const SbWeeklyResetCard({
    super.key,
    required this.activeHabitCount,
    required this.reflectionHabitCount,
    required this.suggestedQuestion,
    required this.suggestedFamilyLabel,
    required this.suggestedTopicLabel,
    required this.onWriteSuggested,
    required this.onAllQuestions,
    required this.onFreeWrite,
    required this.onMyWritings,
  });

  String get _reviewVisual {
    if (activeHabitCount == 0) return 'No active habits yet';
    final base = _activeHabitCountLabel(activeHabitCount);
    if (reflectionHabitCount <= 0) return base;
    return '$base · ${_reflectionHabitCountLabel(reflectionHabitCount)}';
  }

  String get _reviewSemantic {
    if (activeHabitCount == 0) return 'No active habits yet';
    final base = _activeHabitCountLabel(activeHabitCount);
    if (reflectionHabitCount <= 0) return base;
    return '$base, ${_reflectionHabitCountLabel(reflectionHabitCount)}';
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final question = suggestedQuestion;

    final familyLabel = question == null
        ? null
        : (suggestedFamilyLabel ?? pulseFamilyLabel(question.family));
    final topicLabel = suggestedTopicLabel;
    final metaParts = <String>[
      if (familyLabel != null && familyLabel.isNotEmpty) familyLabel,
      if (topicLabel != null && topicLabel.isNotEmpty) topicLabel,
    ];
    final metaVisual = metaParts.join(' · ');
    final metaSemantic = metaParts.join(', ');

    final cardLabel = question != null
        ? 'Weekly reset. MON–SUN. $_reviewSemantic. Suggested question: '
              '${question.prompt}, $metaSemantic. Write about this. '
              'All questions.'
        : 'Weekly reset. MON–SUN. $_reviewSemantic. All caught up. '
              "You've answered every question in the pool. Free write. "
              'My writings.';

    return Semantics(
      container: true,
      header: true,
      label: cardLabel,
      child: SbHeroCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: _WeeklyResetHeader(
                badgeColor: colors.brandPrimaryContainer,
                badgeIconColor: colors.brandOnPrimaryContainer,
              ),
            ),
            SizedBox(height: spacing.sm),
            ExcludeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.local_fire_department_rounded,
                    size: 16,
                    color: colors.warning,
                  ),
                  SizedBox(width: spacing.xs),
                  Expanded(
                    child: Text(
                      _reviewVisual,
                      style: textTheme.labelMedium?.copyWith(
                        color: colors.textSecondary,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(height: spacing.lg),
            if (question != null) ...[
              ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _AdaptiveSplitRow(
                      left: Text(
                        'SUGGESTED QUESTION',
                        style: _eyebrowStyle(context),
                      ),
                      right: Text(
                        metaVisual,
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(height: spacing.sm),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(spacing.lg),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(radii.control),
                        border: Border.all(
                          color: colors.borderHairline,
                          width: 1,
                        ),
                      ),
                      child: Text(
                        question.prompt,
                        style: textTheme.titleMedium?.copyWith(height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: spacing.lg),
              Wrap(
                spacing: spacing.lg,
                runSpacing: spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    onPressed: onWriteSuggested,
                    child: const Text('Write about this'),
                  ),
                  TextButton(
                    onPressed: onAllQuestions,
                    style: TextButton.styleFrom(
                      foregroundColor: context.sbLinkColor,
                    ),
                    child: const Text('All questions'),
                  ),
                ],
              ),
            ] else ...[
              ExcludeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _AdaptiveSplitRow(
                      left: Text('WEEKLY RESET', style: _eyebrowStyle(context)),
                      right: Text(
                        'Question pool',
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    SizedBox(height: spacing.sm),
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(spacing.lg),
                      decoration: BoxDecoration(
                        color: colors.surfaceSubtle,
                        borderRadius: BorderRadius.circular(radii.control),
                        border: Border.all(
                          color: colors.borderHairline,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            color: colors.statusActive.foreground,
                            size: 22,
                          ),
                          SizedBox(width: spacing.sm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'All caught up',
                                  style: textTheme.titleMedium,
                                ),
                                SizedBox(height: spacing.xs),
                                Text(
                                  "You've answered every question in the pool. "
                                  'Free write to keep your streak going.',
                                  style: textTheme.bodyMedium?.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(height: spacing.lg),
              Wrap(
                spacing: spacing.lg,
                runSpacing: spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton(
                    onPressed: onFreeWrite,
                    child: const Text('Free write'),
                  ),
                  TextButton(
                    onPressed: onMyWritings,
                    style: TextButton.styleFrom(
                      foregroundColor: context.sbLinkColor,
                    ),
                    child: const Text('My writings'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WeeklyResetHeader extends StatelessWidget {
  final Color badgeColor;
  final Color badgeIconColor;

  const _WeeklyResetHeader({
    required this.badgeColor,
    required this.badgeIconColor,
  });

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final periodStyle = _eyebrowStyle(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            MediaQuery.textScalerOf(context).scale(1) >= 1.5 ||
            constraints.maxWidth < 300;
        final badge = Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: badgeColor,
            borderRadius: BorderRadius.circular(radii.iconBox),
          ),
          child: Icon(
            Icons.calendar_month_rounded,
            color: badgeIconColor,
            size: 22,
          ),
        );
        final title = Text('Weekly reset', style: textTheme.titleMedium);
        final period = Text('MON–SUN', style: periodStyle);

        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  badge,
                  SizedBox(width: spacing.sm),
                  Expanded(child: title),
                ],
              ),
              SizedBox(height: spacing.xs),
              period,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            badge,
            SizedBox(width: spacing.sm),
            Expanded(child: title),
            SizedBox(width: spacing.sm),
            period,
          ],
        );
      },
    );
  }
}

class _AdaptiveSplitRow extends StatelessWidget {
  final Widget left;
  final Widget right;

  const _AdaptiveSplitRow({required this.left, required this.right});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            MediaQuery.textScalerOf(context).scale(1) >= 1.5 ||
            constraints.maxWidth < 280;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              left,
              SizedBox(height: spacing.xs),
              Align(alignment: Alignment.centerLeft, child: right),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            SizedBox(width: spacing.sm),
            Flexible(
              child: Align(alignment: Alignment.centerRight, child: right),
            ),
          ],
        );
      },
    );
  }
}
