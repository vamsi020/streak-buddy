import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/clock/day_rollover_timer.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/habit_validation.dart';
import '../../../domain/models/local_date.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../check_ins/data/check_in_repository.dart';
import '../application/habit_providers.dart';
import '../data/habit_repository.dart';
import 'widgets/sb_note_bottom_sheet.dart';

/// Detail & History screen (`/habits/:id`) displaying deterministic streak
/// metrics, weekly progress, today's check-in & note editor, and chronological
/// history interleaving active check-ins with shield-protected dates.
///
/// Reflection habits keep the same layout but use their dedicated check-in
/// path: pending check-in controls (and the pending note action) open the
/// private Pulse editor without recording a check-in, while a completed
/// check-in still undoes today only and supports editing its optional note.
class HabitDetailScreen extends ConsumerStatefulWidget {
  final String habitId;

  const HabitDetailScreen({super.key, required this.habitId});

  @override
  ConsumerState<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends ConsumerState<HabitDetailScreen>
    with WidgetsBindingObserver {
  bool _isBusy = false;
  DayRolloverTimer? _dayRolloverTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dayRolloverTimer = DayRolloverTimer(
      clock: ref.read(localDateClockProvider),
      onRollover: () => unawaited(_refreshForCurrentDate()),
    )..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshForCurrentDate(invalidate: false));
    });
  }

  @override
  void dispose() {
    _dayRolloverTimer?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_refreshForCurrentDate());
    }
  }

  /// Reconciles shields/badges and invalidates date-dependent detail providers
  /// after app resume or a device-local midnight rollover.
  Future<void> _refreshForCurrentDate({bool invalidate = true}) async {
    if (!mounted) return;
    try {
      await ref.read(checkInControllerProvider).reconcileAllHabits();
      if (!mounted) return;
      if (invalidate) {
        ref.invalidate(habitWithStreakProvider(widget.habitId));
        ref.invalidate(checkInsForHabitProvider(widget.habitId));
        ref.invalidate(shieldUsagesForHabitProvider(widget.habitId));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Could not refresh streaks. Please try again.'),
          ),
        );
    }
  }

  /// Routes a pending reflection habit to the private Pulse editor.
  ///
  /// Tapping a reflection check-in control records nothing by itself; a
  /// successful writing save records today's activity date and runs the
  /// idempotent reflection-habit check-in hook.
  Future<void> _openPulseEditor() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    try {
      await context.push(AppRoutes.pulseWrite);
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleToggleCheckIn(HabitWithStreak item) async {
    if (_isBusy) return;
    if (item.habit.habitKind.isReflection && !item.snapshot.isCompletedToday) {
      await _openPulseEditor();
      return;
    }

    setState(() => _isBusy = true);
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      if (!item.snapshot.isCompletedToday) {
        await controller.checkInToday(habitId: item.habit.id);
        unawaited(HapticFeedback.lightImpact());
        if (!mounted) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 3),
              content: Text('Checked in for today'),
            ),
          );
      } else {
        await controller.undoCheckInToday(habitId: item.habit.id);
        unawaited(HapticFeedback.selectionClick());
        if (!mounted) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              duration: Duration(seconds: 3),
              content: Text("Undid today's check-in"),
            ),
          );
      }
    } on HabitStateException {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('This habit is no longer active')),
        );
      ref.invalidate(habitWithStreakProvider(widget.habitId));
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not update this check-in')),
        );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleEditTodayNote(HabitWithStreak item) async {
    if (_isBusy) return;
    if (item.habit.habitKind.isReflection && !item.snapshot.isCompletedToday) {
      // Writing is the reflection habit's check-in path. Do not open the
      // direct check-in note sheet for an incomplete reflection habit; route
      // to the private editor instead. Once checked in, adding/editing a note
      // on the existing check-in remains available through the normal path.
      await _openPulseEditor();
      return;
    }

    final result = await showCheckInNoteBottomSheet(
      context,
      habitTitle: item.habit.title,
      initialNote: item.todayCheckIn?.note,
    );
    if (result == null || !mounted) return;

    setState(() => _isBusy = true);
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      if (item.snapshot.isCompletedToday) {
        await controller.updateTodayNote(
          habitId: item.habit.id,
          note: result.note,
        );
      } else {
        await controller.checkInToday(
          habitId: item.habit.id,
          note: result.note,
        );
      }
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(result.note == null ? 'Note cleared' : 'Note saved'),
          ),
        );
    } on HabitStateException {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not update note for this habit')),
        );
      ref.invalidate(habitWithStreakProvider(widget.habitId));
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not save the note')),
        );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleRestoreHabit(Habit habit) async {
    if (_isBusy) return;
    setState(() => _isBusy = true);
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await controller.unarchiveHabit(habitId: habit.id);
      if (!mounted) return;
      ref.invalidate(habitWithStreakProvider(widget.habitId));
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text("Restored '${habit.title}' to Today"),
          ),
        );
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not restore this habit')),
        );
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailAsync = ref.watch(habitWithStreakProvider(widget.habitId));
    final checkInsAsync = ref.watch(checkInsForHabitProvider(widget.habitId));
    final spacing = context.sbSpacing;

    final loadedTitle = detailAsync.asData?.value?.habit.title;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          loadedTitle ?? 'Habit Detail',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (detailAsync.asData?.value != null)
            IconButton(
              tooltip: 'Edit habit',
              onPressed: () => context.push('/habits/${widget.habitId}/edit'),
              icon: const Icon(Icons.edit_rounded),
            ),
          SizedBox(width: spacing.xs),
        ],
      ),
      body: SafeArea(
        child: detailAsync.when(
          loading: () => _HabitDetailLoadingSkeleton(spacing: spacing),
          error: (_, _) => Center(
            child: Padding(
              padding: EdgeInsets.all(spacing.xl),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: SbErrorBanner(
                  title: "Couldn't load habit",
                  message:
                      'There was a problem reading this habit from local '
                      'storage. Please try again.',
                  onRetry: () {
                    ref.invalidate(habitWithStreakProvider(widget.habitId));
                    ref.invalidate(checkInsForHabitProvider(widget.habitId));
                  },
                ),
              ),
            ),
          ),
          data: (item) {
            if (item == null) {
              return _HabitNotFoundState(
                onBackToToday: () => context.go(AppRoutes.today),
              );
            }

            final checkIns = checkInsAsync.asData?.value ?? const <CheckIn>[];
            final historyEntries = _buildHistoryEntries(
              checkIns: checkIns,
              appliedShieldUsages: item.appliedShieldUsages,
            );
            final accent = context.sbColors.habitAccent(item.habit.colorKey);
            final emptyHistoryCard = _EmptyHistoryCard(
              actionLabel: item.habit.habitKind.isReflection
                  ? 'Write reflection to check in'
                  : 'Check in for today',
            );

            final todayDate = ref
                .watch(localDateClockProvider)
                .todayLocalDate();

            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isWide = width >= 840;
                final isCompact = width < 600;

                final summarySection = _HabitSummaryHeader(
                  item: item,
                  accent: accent,
                );

                final todaySection = item.habit.archivedAt != null
                    ? _ArchivedHabitBanner(
                        isBusy: _isBusy,
                        onRestore: () => _handleRestoreHabit(item.habit),
                      )
                    : _TodayCheckInCard(
                        item: item,
                        todayDate: todayDate,
                        accent: accent,
                        isBusy: _isBusy,
                        onToggleCheckIn: () => _handleToggleCheckIn(item),
                        onEditNote: () => _handleEditTodayNote(item),
                      );

                final historyHeader = Semantics(
                  header: true,
                  child: Text(
                    'History',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                );

                if (isWide) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1040),
                      child: Padding(
                        padding: EdgeInsets.all(spacing.lg),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 380,
                              child: SingleChildScrollView(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    summarySection,
                                    SizedBox(height: spacing.lg),
                                    todaySection,
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(width: spacing.xxl),
                            Expanded(
                              child: CustomScrollView(
                                slivers: [
                                  SliverToBoxAdapter(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        bottom: spacing.md,
                                      ),
                                      child: historyHeader,
                                    ),
                                  ),
                                  if (historyEntries.isEmpty)
                                    SliverToBoxAdapter(child: emptyHistoryCard)
                                  else
                                    SliverList.separated(
                                      itemCount: historyEntries.length,
                                      separatorBuilder: (_, _) =>
                                          SizedBox(height: spacing.sm),
                                      itemBuilder: (context, index) =>
                                          SbHistoryRow(
                                            entry: historyEntries[index],
                                            accent: accent,
                                          ),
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

                final maxWidth = isCompact ? double.infinity : 680.0;

                return Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.fromLTRB(
                            spacing.lg,
                            spacing.md,
                            spacing.lg,
                            spacing.lg,
                          ),
                          sliver: SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                summarySection,
                                SizedBox(height: spacing.lg),
                                todaySection,
                                SizedBox(height: spacing.xxl),
                                historyHeader,
                              ],
                            ),
                          ),
                        ),
                        if (historyEntries.isEmpty)
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              spacing.lg,
                              0,
                              spacing.lg,
                              spacing.xxxl,
                            ),
                            sliver: SliverToBoxAdapter(child: emptyHistoryCard),
                          )
                        else
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              spacing.lg,
                              0,
                              spacing.lg,
                              spacing.xxxl,
                            ),
                            sliver: SliverList.separated(
                              itemCount: historyEntries.length,
                              separatorBuilder: (_, _) =>
                                  SizedBox(height: spacing.sm),
                              itemBuilder: (context, index) => SbHistoryRow(
                                entry: historyEntries[index],
                                accent: accent,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

sealed class HabitHistoryEntry {
  LocalDate get sortDate;
  int get typeOrder;
}

final class CheckInHistoryEntry extends HabitHistoryEntry {
  final CheckIn checkIn;

  CheckInHistoryEntry(this.checkIn);

  @override
  LocalDate get sortDate => checkIn.localDate;

  @override
  int get typeOrder => 0;
}

final class ShieldHistoryEntry extends HabitHistoryEntry {
  final ShieldUsageRecord shieldUsage;

  ShieldHistoryEntry(this.shieldUsage);

  @override
  LocalDate get sortDate => shieldUsage.coveredDate;

  @override
  int get typeOrder => 1;
}

List<HabitHistoryEntry> _buildHistoryEntries({
  required List<CheckIn> checkIns,
  required List<ShieldUsageRecord> appliedShieldUsages,
}) {
  final entries = <HabitHistoryEntry>[
    for (final checkIn in checkIns) CheckInHistoryEntry(checkIn),
    for (final usage in appliedShieldUsages) ShieldHistoryEntry(usage),
  ];
  entries.sort((a, b) {
    final dateCmp = b.sortDate.compareTo(a.sortDate);
    if (dateCmp != 0) return dateCmp;
    return a.typeOrder.compareTo(b.typeOrder);
  });
  return entries;
}

class _HabitSummaryHeader extends StatelessWidget {
  final HabitWithStreak item;
  final HabitAccentPalette accent;

  const _HabitSummaryHeader({required this.item, required this.accent});

  @override
  Widget build(BuildContext context) {
    final habit = item.habit;
    final snapshot = item.snapshot;
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final protected = colors.statusProtected;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final stackWells = textScale > 1.5;

    final isDaily = habit.frequencyType == FrequencyType.daily;
    final currentUnit = isDaily
        ? (snapshot.currentStreak == 1 ? 'day' : 'days')
        : (snapshot.currentStreak == 1 ? 'week' : 'weeks');
    final longestUnit = isDaily
        ? (snapshot.longestStreak == 1 ? 'day' : 'days')
        : (snapshot.longestStreak == 1 ? 'week' : 'weeks');
    final frequencyLabel = isDaily
        ? 'Daily'
        : '${habit.targetDaysPerWeek} days/week';
    final shieldCaption = isDaily
        ? 'Earns +1 every 7 days'
        : 'Earns +1 every 2 weeks';

    final shieldsWell = _HeroMetricWell(
      icon: Icons.shield_rounded,
      label: 'Shields Remaining',
      value: '${snapshot.shieldsRemaining} / 3',
      caption: shieldCaption,
      backgroundColor: protected.container,
      borderColor: protected.foreground.withValues(alpha: 0.25),
      foregroundColor: protected.foreground,
      semanticValue:
          'Shields remaining: ${snapshot.shieldsRemaining} of 3. $shieldCaption',
    );

    final totalWell = _HeroMetricWell(
      icon: Icons.check_circle_outline_rounded,
      label: 'Total Check-ins',
      value: '${snapshot.totalCheckIns}',
      backgroundColor: colors.surfaceSubtle,
      borderColor: colors.borderHairline,
      foregroundColor: colors.textPrimary,
      semanticValue: 'Total check-ins: ${snapshot.totalCheckIns}',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbHeroCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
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
                      size: 24,
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(habit.title, style: textTheme.titleLarge),
                        SizedBox(height: spacing.xs),
                        Wrap(
                          spacing: spacing.sm,
                          runSpacing: spacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              frequencyLabel,
                              style: textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                            SbStatusChip(status: snapshot.streakStatus),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.lg),
              Wrap(
                spacing: spacing.md,
                runSpacing: spacing.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${snapshot.currentStreak}',
                    style: textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppTheme.tabularFigures,
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Current Streak',
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      Text(
                        '${snapshot.currentStreak} $currentUnit',
                        style: textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Longest Streak',
                        style: textTheme.labelMedium?.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      Text(
                        '${snapshot.longestStreak} $longestUnit',
                        style: textTheme.titleMedium?.copyWith(
                          color: colors.textSecondary,
                          fontFeatures: AppTheme.tabularFigures,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (habit.description != null &&
                  habit.description!.isNotEmpty) ...[
                SizedBox(height: spacing.md),
                Text(
                  habit.description!,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
              SizedBox(height: spacing.lg),
              if (stackWells) ...[
                shieldsWell,
                SizedBox(height: spacing.sm),
                totalWell,
              ] else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: shieldsWell),
                      SizedBox(width: spacing.sm),
                      Expanded(child: totalWell),
                    ],
                  ),
                ),
            ],
          ),
        ),
        if (!isDaily) ...[
          SizedBox(height: spacing.md),
          _WeeklyProgressCard(
            progressCount: snapshot.weeklyProgressCount,
            targetCount: snapshot.effectiveWeeklyTarget,
            restDaysPerWeek: habit.restDaysPerWeek,
            accent: accent,
          ),
        ],
      ],
    );
  }
}

class _HeroMetricWell extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final String? caption;
  final Color backgroundColor;
  final Color borderColor;
  final Color foregroundColor;
  final String? semanticValue;

  const _HeroMetricWell({
    required this.icon,
    required this.label,
    required this.value,
    this.caption,
    required this.backgroundColor,
    required this.borderColor,
    required this.foregroundColor,
    this.semanticValue,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label: semanticValue ?? '$label: $value',
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.all(spacing.md),
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(radii.control),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Icon(icon, size: 16, color: foregroundColor),
                  SizedBox(width: spacing.xs),
                  Expanded(
                    child: Text(
                      label,
                      style: textTheme.labelMedium?.copyWith(
                        color: foregroundColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: spacing.xs),
              Text(
                value,
                style: textTheme.titleMedium?.copyWith(
                  color: colors.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              if (caption != null) ...[
                SizedBox(height: spacing.xs),
                Text(
                  caption!,
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Standardized metric tile with tabular figures and merged accessibility
/// semantics.
class SbMetricTile extends StatelessWidget {
  final String label;
  final String value;
  final String? caption;
  final String? semanticValue;

  const SbMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
    this.semanticValue,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return Semantics(
      container: true,
      label: semanticValue ?? '$label: $value',
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          padding: EdgeInsets.all(spacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                label,
                style: textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              SizedBox(height: spacing.xs),
              Text(
                value,
                style: textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              if (caption != null) ...[
                SizedBox(height: spacing.xs),
                Text(
                  caption!,
                  style: textTheme.labelSmall?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WeeklyProgressCard extends StatelessWidget {
  final int progressCount;
  final int targetCount;
  final int restDaysPerWeek;
  final HabitAccentPalette accent;

  const _WeeklyProgressCard({
    required this.progressCount,
    required this.targetCount,
    required this.restDaysPerWeek,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final progress = targetCount <= 0
        ? 0.0
        : (progressCount / targetCount).clamp(0.0, 1.0);
    final restLabel = targetCount == 0
        ? 'Paused'
        : restDaysPerWeek == 1
        ? '1 rest day built in'
        : '$restDaysPerWeek rest days built in';

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                targetCount == 0
                    ? 'Week paused'
                    : '$progressCount / $targetCount days this week',
                style: textTheme.titleMedium?.copyWith(
                  fontFeatures: AppTheme.tabularFigures,
                ),
              ),
              Text(
                restLabel,
                style: textTheme.labelMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(radii.pill),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(end: progress),
              duration: context.sbDuration(const Duration(milliseconds: 220)),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 8,
                backgroundColor: colors.surfaceSubtle,
                valueColor: AlwaysStoppedAnimation<Color>(accent.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TodayCheckInCard extends StatelessWidget {
  final HabitWithStreak item;
  final LocalDate todayDate;
  final HabitAccentPalette accent;
  final bool isBusy;
  final VoidCallback onToggleCheckIn;
  final VoidCallback onEditNote;

  const _TodayCheckInCard({
    required this.item,
    required this.todayDate,
    required this.accent,
    required this.isBusy,
    required this.onToggleCheckIn,
    required this.onEditNote,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = item.snapshot.isCompletedToday;
    final isReflection = item.habit.habitKind.isReflection;
    final note = item.todayCheckIn?.note;
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final active = colors.statusActive;
    final statusBg = isCompleted ? active.container : colors.surfaceSubtle;
    final statusFg = isCompleted ? active.foreground : colors.textSecondary;
    // Reflection habits use the approved ocean pen/check treatment regardless
    // of the habit's chosen accent color.
    final controlAccent = isReflection ? colors.habitAccent('ocean') : accent;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: spacing.sm,
            runSpacing: spacing.xs,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'TODAY · ${_formatShortMonthDay(todayDate).toUpperCase()}',
                style: AppTheme.codeMono(textTheme, color: colors.textSecondary)
                    .copyWith(
                      fontSize: textTheme.labelSmall?.fontSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                    ),
              ),
              Container(
                padding: EdgeInsets.symmetric(
                  horizontal: spacing.sm,
                  vertical: spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(radii.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isCompleted
                          ? Icons.check_circle_rounded
                          : Icons.schedule_rounded,
                      size: 12,
                      color: statusFg,
                    ),
                    SizedBox(width: spacing.xs),
                    Text(
                      isCompleted ? 'Checked in' : 'Pending',
                      style: textTheme.labelMedium?.copyWith(
                        color: statusFg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          SizedBox(height: spacing.xs),
          Text("Today's check-in", style: textTheme.titleMedium),
          SizedBox(height: spacing.md),
          if (isCompleted)
            OutlinedButton.icon(
              onPressed: isBusy ? null : onToggleCheckIn,
              icon: Icon(
                Icons.check_circle_rounded,
                color: controlAccent.accent,
              ),
              label: const Text('Checked in today — Undo'),
            )
          else
            FilledButton.icon(
              onPressed: isBusy ? null : onToggleCheckIn,
              style: FilledButton.styleFrom(
                backgroundColor: controlAccent.accent,
                foregroundColor: controlAccent.onAccent,
              ),
              icon: Icon(
                isReflection ? Icons.edit_rounded : Icons.check_rounded,
              ),
              label: Text(
                isReflection
                    ? 'Write reflection to check in'
                    : 'Check in for today',
              ),
            ),
          SizedBox(height: spacing.md),
          Container(
            padding: EdgeInsets.all(spacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radii.control),
              border: Border.all(color: colors.borderHairline, width: 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (note != null && note.isNotEmpty) ...[
                  Text(note, style: textTheme.bodyMedium),
                  SizedBox(height: spacing.sm),
                ] else ...[
                  Text(
                    'No note added for today yet.',
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  SizedBox(height: spacing.xs),
                ],
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: spacing.sm,
                    runSpacing: spacing.xs,
                    alignment: note != null && note.isNotEmpty
                        ? WrapAlignment.spaceBetween
                        : WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (note != null && note.isNotEmpty)
                        Text(
                          '${note.length} / ${HabitValidation.maxNoteLength}',
                          style: textTheme.labelSmall?.copyWith(
                            color: colors.textSecondary,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      TextButton.icon(
                        onPressed: isBusy ? null : onEditNote,
                        icon: const Icon(Icons.edit_note_rounded, size: 20),
                        label: Text(
                          note != null && note.isNotEmpty
                              ? 'Edit note'
                              : isCompleted
                              ? 'Add note'
                              : 'Check in with note',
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
    );
  }
}

class _ArchivedHabitBanner extends StatelessWidget {
  final bool isBusy;
  final VoidCallback onRestore;

  const _ArchivedHabitBanner({required this.isBusy, required this.onRestore});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SbWarningBanner(
          title: 'This habit is archived',
          message:
              'Daily check-ins are paused while archived. Restore it to '
              'resume tracking on Today.',
          icon: Icons.inventory_2_outlined,
        ),
        SizedBox(height: spacing.md),
        FilledButton.icon(
          onPressed: isBusy ? null : onRestore,
          icon: const Icon(Icons.unarchive_outlined),
          label: const Text('Restore Habit'),
        ),
      ],
    );
  }
}

/// Renders one chronological history row — either an active check-in with its
/// full wrapped optional note, or a shield-protected date clearly marked with
/// a shield icon and **"Shield used"** badge.
class SbHistoryRow extends StatelessWidget {
  final HabitHistoryEntry entry;
  final HabitAccentPalette accent;

  const SbHistoryRow({super.key, required this.entry, required this.accent});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return switch (entry) {
      CheckInHistoryEntry(:final checkIn) => Semantics(
        container: true,
        label: checkIn.note != null && checkIn.note!.isNotEmpty
            ? 'Checked in on ${_formatFullLocalDate(checkIn.localDate)}. '
                  'Note: ${checkIn.note}'
            : 'Checked in on ${_formatFullLocalDate(checkIn.localDate)}',
        child: ExcludeSemantics(
          child: SbSurfaceCard(
            padding: EdgeInsets.all(spacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.statusActive.container,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: colors.statusActive.foreground.withValues(
                        alpha: 0.25,
                      ),
                      width: 1,
                    ),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: colors.statusActive.foreground,
                    size: 18,
                  ),
                ),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: spacing.sm,
                        runSpacing: spacing.xs,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _formatFullLocalDate(checkIn.localDate),
                            style: textTheme.titleMedium?.copyWith(
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: spacing.sm,
                              vertical: spacing.xs,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceSubtle,
                              borderRadius: BorderRadius.circular(radii.pill),
                            ),
                            child: Text(
                              'Checked in',
                              style: textTheme.labelMedium?.copyWith(
                                color: colors.textSecondary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (checkIn.note != null && checkIn.note!.isNotEmpty) ...[
                        SizedBox(height: spacing.xs),
                        Text(
                          checkIn.note!,
                          style: textTheme.bodyMedium?.copyWith(
                            color: colors.textSecondary,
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
      ShieldHistoryEntry(:final shieldUsage) => _buildShieldRow(
        context,
        shieldUsage,
      ),
    };
  }

  Widget _buildShieldRow(BuildContext context, ShieldUsageRecord usage) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;
    final protected = colors.statusProtected;

    final isWeekly = usage.reason == ShieldUsageReason.missedWeek;
    final formattedDate = _formatFullLocalDate(usage.coveredDate);
    final dateHeadline = isWeekly ? 'Week of $formattedDate' : formattedDate;
    final reasonSubtitle = isWeekly
        ? 'Protected missed week'
        : 'Protected missed day';
    final semanticLabel = isWeekly
        ? 'Shield used for week of $formattedDate, protected missed week'
        : 'Shield used on $formattedDate, protected missed day';

    return Semantics(
      container: true,
      label: semanticLabel,
      child: ExcludeSemantics(
        child: SbSurfaceCard(
          backgroundColor: protected.container.withValues(alpha: 0.45),
          borderColor: protected.foreground.withValues(alpha: 0.25),
          padding: EdgeInsets.all(spacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: protected.container,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: protected.foreground.withValues(alpha: 0.25),
                    width: 1,
                  ),
                ),
                child: Icon(
                  Icons.shield_rounded,
                  color: protected.foreground,
                  size: 18,
                ),
              ),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: spacing.sm,
                      runSpacing: spacing.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          dateHeadline,
                          style: textTheme.titleMedium?.copyWith(
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                        Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: spacing.sm,
                            vertical: spacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: protected.container,
                            borderRadius: BorderRadius.circular(radii.pill),
                          ),
                          child: Text(
                            'Shield used',
                            style: textTheme.labelMedium?.copyWith(
                              color: protected.foreground,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: spacing.xs),
                    Text(
                      reasonSubtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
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

class _EmptyHistoryCard extends StatelessWidget {
  final String actionLabel;

  const _EmptyHistoryCard({this.actionLabel = 'Check in for today'});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.xl),
      child: Column(
        children: [
          Icon(Icons.history_rounded, size: 32, color: colors.textSecondary),
          SizedBox(height: spacing.sm),
          Text(
            'No check-ins yet',
            style: textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          SizedBox(height: spacing.xs),
          Text(
            "Tap '$actionLabel' above to start your streak.",
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _HabitNotFoundState extends StatelessWidget {
  final VoidCallback onBackToToday;

  const _HabitNotFoundState({required this.onBackToToday});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: Padding(
        padding: EdgeInsets.all(spacing.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SbSurfaceCard(
            padding: EdgeInsets.all(spacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.search_off_rounded,
                  size: 40,
                  color: colors.textSecondary,
                ),
                SizedBox(height: spacing.md),
                Text(
                  'Habit not found',
                  style: textTheme.titleLarge,
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: spacing.sm),
                Text(
                  'This habit may have been deleted or is no longer available.',
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: spacing.xl),
                FilledButton(
                  onPressed: onBackToToday,
                  child: const Text('Back to Today'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitDetailLoadingSkeleton extends StatelessWidget {
  final StreakBuddySpacing spacing;

  const _HabitDetailLoadingSkeleton({required this.spacing});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;

    Widget block(double height) => Container(
      height: height,
      decoration: BoxDecoration(
        color: colors.surfaceSubtle,
        borderRadius: BorderRadius.circular(radii.card),
      ),
    );

    return ListView(
      padding: EdgeInsets.all(spacing.lg),
      children: [
        block(112),
        SizedBox(height: spacing.md),
        Row(
          children: [
            Expanded(child: block(80)),
            SizedBox(width: spacing.sm),
            Expanded(child: block(80)),
          ],
        ),
        SizedBox(height: spacing.sm),
        Row(
          children: [
            Expanded(child: block(80)),
            SizedBox(width: spacing.sm),
            Expanded(child: block(80)),
          ],
        ),
        SizedBox(height: spacing.lg),
        block(140),
        SizedBox(height: spacing.xxl),
        block(64),
      ],
    );
  }
}

String _formatShortMonthDay(LocalDate date) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
}

String _formatFullLocalDate(LocalDate date) {
  const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} '
      '${date.day}, ${date.year}';
}
