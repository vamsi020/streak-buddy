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
import '../../../domain/badges/badge_catalog.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/habit_validation.dart';
import '../../../domain/models/local_date.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../application/habit_providers.dart';
import 'widgets/sb_habit_card.dart';
import 'widgets/sb_note_bottom_sheet.dart';
import 'widgets/sb_reflection_habit_card.dart';
import 'widgets/sb_ritual_entry_pill.dart';

/// Root Today / Home Dashboard (`/`) displaying today's local date, active
/// habits with live [StreakSnapshot] metrics, one-tap check-in with Undo and
/// Add Note, and empty/loading/error states.
class TodayDashboardScreen extends ConsumerStatefulWidget {
  const TodayDashboardScreen({super.key});

  @override
  ConsumerState<TodayDashboardScreen> createState() =>
      _TodayDashboardScreenState();
}

class _TodayDashboardScreenState extends ConsumerState<TodayDashboardScreen>
    with WidgetsBindingObserver {
  final Set<String> _busyHabitIds = <String>{};
  DayRolloverTimer? _dayRolloverTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dayRolloverTimer = DayRolloverTimer(
      clock: ref.read(localDateClockProvider),
      onRollover: () =>
          unawaited(_reconcileOnMountOrResume(invalidateDashboard: true)),
    )..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_reconcileOnMountOrResume());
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
      unawaited(_reconcileOnMountOrResume(invalidateDashboard: true));
    }
  }

  Future<void> _reconcileOnMountOrResume({
    bool invalidateDashboard = false,
  }) async {
    if (!mounted) return;
    try {
      await ref.read(checkInControllerProvider).reconcileAllHabits();
      if (invalidateDashboard && mounted) {
        ref.invalidate(activeHabitsWithStreaksProvider);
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

  Future<void> _handleToggleCheckIn(HabitWithStreak item) async {
    final habitId = item.habit.id;
    if (_busyHabitIds.contains(habitId)) return;

    setState(() => _busyHabitIds.add(habitId));
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      if (!item.snapshot.isCompletedToday) {
        final outcome = await controller.checkInToday(habitId: habitId);
        unawaited(HapticFeedback.lightImpact());
        if (!mounted) return;

        final badgeNote = outcome.newlyUnlockedBadges.isNotEmpty
            ? _formatUnlockedBadgeSummary(
                outcome.newlyUnlockedBadges.first.badgeId,
              )
            : null;

        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              duration: const Duration(seconds: 5),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Checked in: ${item.habit.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          messenger.hideCurrentSnackBar();
                          unawaited(
                            _openNoteSheet(
                              habitId: habitId,
                              habitTitle: item.habit.title,
                              initialNote: outcome.checkIn.note,
                            ),
                          );
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .inversePrimary,
                        ),
                        child: const Text('Add note'),
                      ),
                      TextButton(
                        onPressed: () {
                          messenger.hideCurrentSnackBar();
                          unawaited(_undoCheckIn(habitId));
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context)
                              .colorScheme
                              .inversePrimary,
                        ),
                        child: const Text('Undo'),
                      ),
                    ],
                  ),
                  if (badgeNote != null) Text(badgeNote),
                ],
              ),
            ),
          );
      } else {
        await controller.undoCheckInToday(habitId: habitId);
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
      ref.invalidate(activeHabitsWithStreaksProvider);
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not update this check-in')),
        );
    } finally {
      if (mounted) {
        setState(() => _busyHabitIds.remove(habitId));
      }
    }
  }

  Future<void> _handleReflectionCheckIn(HabitWithStreak item) async {
    final habitId = item.habit.id;
    if (_busyHabitIds.contains(habitId)) return;

    if (!item.snapshot.isCompletedToday) {
      // The reflection check-in control opens the private editor and records
      // nothing by itself. The save transaction + hook records today's
      // check-in and activity date.
      setState(() => _busyHabitIds.add(habitId));
      try {
        await context.push(AppRoutes.pulseWrite);
      } finally {
        if (mounted) {
          setState(() => _busyHabitIds.remove(habitId));
        }
      }
      return;
    }

    setState(() => _busyHabitIds.add(habitId));
    final controller = ref.read(checkInControllerProvider);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await controller.undoCheckInToday(habitId: habitId);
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
    } on HabitStateException {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('This habit is no longer active')),
        );
      ref.invalidate(activeHabitsWithStreaksProvider);
    } catch (_) {
      if (!mounted) return;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not undo this check-in')),
        );
    } finally {
      if (mounted) {
        setState(() => _busyHabitIds.remove(habitId));
      }
    }
  }

  Future<void> _undoCheckIn(String habitId) async {
    try {
      await ref
          .read(checkInControllerProvider)
          .undoCheckInToday(habitId: habitId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            content: Text("Undid today's check-in"),
          ),
        );
    } on HabitStateException {
      if (!mounted) return;
      ref.invalidate(activeHabitsWithStreaksProvider);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not undo this check-in')),
        );
    }
  }

  Future<void> _openNoteSheet({
    required String habitId,
    required String habitTitle,
    String? initialNote,
  }) async {
    final result = await showCheckInNoteBottomSheet(
      context,
      habitTitle: habitTitle,
      initialNote: initialNote,
    );
    if (result == null || !mounted) return;

    try {
      await ref
          .read(checkInControllerProvider)
          .updateTodayNote(habitId: habitId, note: result.note);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(result.note == null ? 'Note cleared' : 'Note saved'),
          ),
        );
    } on HabitStateException {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not update note for this habit')),
        );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Could not save the note')),
        );
    }
  }

  String _formatUnlockedBadgeSummary(String badgeId) {
    final definition = BadgeCatalog.byId(badgeId);
    final name = definition?.title ?? badgeId;
    return 'Badge unlocked: $name';
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(localDateClockProvider).todayLocalDate();
    final habitsAsync = ref.watch(activeHabitsWithStreaksProvider);
    final archivedCount =
        ref.watch(archivedHabitsProvider).asData?.value.length ?? 0;

    final spacing = context.sbSpacing;
    final habitsData = habitsAsync.asData?.value ?? const <HabitWithStreak>[];
    final totalShields = habitsData.fold<int>(
      0,
      (sum, item) => sum + item.snapshot.shieldsRemaining,
    );

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.newHabit),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Habit'),
      ),
      bottomNavigationBar: const SbBottomNav(currentIndex: 0),
      body: SafeArea(
        child: Column(
          children: [
            _TodayHeader(
              today: today,
              totalShields: habitsData.isEmpty ? null : totalShields,
              onOpenRitual: () => context.push(AppRoutes.ritual),
              onOpenBadges: () => context.push(AppRoutes.badges),
              onOpenProfile: () => context.push(AppRoutes.profile),
            ),
            Expanded(
              child: habitsAsync.when(
                loading: () => _TodayLoadingSkeleton(spacing: spacing),
                error: (_, _) => Center(
                  child: Padding(
                    padding: EdgeInsets.all(spacing.xl),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: SbErrorBanner(
                        title: "Couldn't load your habits",
                        message:
                            'There was a problem reading your local habit data. '
                            'Please try again.',
                        onRetry: () {
                          ref.invalidate(activeHabitsWithStreaksProvider);
                        },
                      ),
                    ),
                  ),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return _TodayEmptyState(
                      hasArchivedHabits: archivedCount > 0,
                      onCreateFirstHabit: () =>
                          context.push(AppRoutes.newHabit),
                      onViewArchived: () => context.push(AppRoutes.profile),
                    );
                  }

                  return LayoutBuilder(
                    builder: (context, constraints) {
                      final isMultiColumn = constraints.maxWidth >= 600;
                      final horizontalPadding = spacing.lg;
                      final bottomPadding = spacing.fabClearance;

                      final summaryWidgets = <Widget>[
                        _StreakHeroCard(items: items),
                        SizedBox(height: spacing.md),
                        _WeekStrip(today: today, items: items),
                        SizedBox(height: spacing.md),
                        _HabitsSectionHeader(
                          onAddHabit: () => context.push(AppRoutes.newHabit),
                        ),
                        SizedBox(height: spacing.xs),
                      ];

                      if (!isMultiColumn) {
                        return ListView(
                          padding: EdgeInsets.fromLTRB(
                            horizontalPadding,
                            spacing.sm,
                            horizontalPadding,
                            bottomPadding,
                          ),
                          children: [
                            ...summaryWidgets,
                            for (var i = 0; i < items.length; i++) ...[
                              _buildHabitCard(items[i], spacing),
                              if (i < items.length - 1)
                                SizedBox(height: spacing.md),
                            ],
                          ],
                        );
                      }

                      // Adaptive 2-column row layout avoids fixed-aspect-ratio
                      // clipping at 2.0x text scaling while centering on wide
                      // viewports.
                      final rowCount = (items.length + 1) ~/ 2;
                      return Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: ListView(
                            padding: EdgeInsets.fromLTRB(
                              horizontalPadding,
                              spacing.sm,
                              horizontalPadding,
                              bottomPadding,
                            ),
                            children: [
                              ...summaryWidgets,
                              for (
                                var rowIndex = 0;
                                rowIndex < rowCount;
                                rowIndex++
                              ) ...[
                                _buildHabitRow(items, rowIndex, spacing),
                                if (rowIndex < rowCount - 1)
                                  SizedBox(height: spacing.lg),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHabitCard(HabitWithStreak item, StreakBuddySpacing spacing) {
    if (item.habit.habitKind.isReflection) {
      return SbReflectionHabitCard(
        item: item,
        isBusy: _busyHabitIds.contains(item.habit.id),
        onOpenDetail: () => context.push('/habits/${item.habit.id}'),
        onCheckIn: () => _handleReflectionCheckIn(item),
      );
    }
    return SbHabitCard(
      item: item,
      isBusy: _busyHabitIds.contains(item.habit.id),
      onOpenDetail: () => context.push('/habits/${item.habit.id}'),
      onToggleCheckIn: () => _handleToggleCheckIn(item),
    );
  }

  Widget _buildHabitRow(
    List<HabitWithStreak> items,
    int rowIndex,
    StreakBuddySpacing spacing,
  ) {
    final leftIndex = rowIndex * 2;
    final rightIndex = leftIndex + 1;
    final left = items[leftIndex];
    final right = rightIndex < items.length ? items[rightIndex] : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: _buildHabitCard(left, spacing)),
        SizedBox(width: spacing.lg),
        Expanded(
          child: right == null
              ? const SizedBox.shrink()
              : _buildHabitCard(right, spacing),
        ),
      ],
    );
  }
}

class _TodayHeader extends StatelessWidget {
  final LocalDate today;
  final int? totalShields;
  final VoidCallback onOpenRitual;
  final VoidCallback onOpenBadges;
  final VoidCallback onOpenProfile;

  const _TodayHeader({
    required this.today,
    required this.totalShields,
    required this.onOpenRitual,
    required this.onOpenBadges,
    required this.onOpenProfile,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatLocalDateHeader(today),
          style: textTheme.labelMedium?.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: 2),
        Semantics(
          header: true,
          child: Text('Today', style: textTheme.displaySmall),
        ),
      ],
    );

    final actions = Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: spacing.xs,
      runSpacing: spacing.xs,
      children: [
        if (totalShields != null) SbShieldPill(shieldsRemaining: totalShields!),
        SbRitualEntryPill(onPressed: onOpenRitual),
        IconButton(
          tooltip: 'Badges',
          onPressed: onOpenBadges,
          icon: const Icon(Icons.emoji_events_outlined),
        ),
        IconButton(
          tooltip: 'Profile',
          onPressed: onOpenProfile,
          icon: Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              shape: BoxShape.circle,
              border: Border.all(color: colors.borderHairline, width: 1),
            ),
            child: Icon(
              Icons.person_outline_rounded,
              size: 18,
              color: colors.textPrimary,
            ),
          ),
        ),
      ],
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(
        spacing.lg,
        spacing.sm,
        spacing.sm,
        spacing.xs,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final useStackedLayout =
              MediaQuery.textScalerOf(context).scale(1) >= 1.5 ||
              constraints.maxWidth < 360;
          if (useStackedLayout) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                titleBlock,
                SizedBox(height: spacing.xs),
                Align(alignment: Alignment.centerLeft, child: actions),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: titleBlock),
              SizedBox(width: spacing.xs),
              actions,
            ],
          );
        },
      ),
    );
  }
}

class _StreakHeroCard extends StatelessWidget {
  final List<HabitWithStreak> items;

  const _StreakHeroCard({required this.items});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    // Derive hero metrics strictly from live local snapshots — no fake data.
    HabitWithStreak leadItem = items.first;
    var bestStreak = 0;
    var completedCount = 0;
    var hasAtRisk = false;
    var hasProtected = false;
    var hasActive = false;

    for (final item in items) {
      final snap = item.snapshot;
      if (snap.currentStreak > leadItem.snapshot.currentStreak) {
        leadItem = item;
      }
      if (snap.longestStreak > bestStreak) {
        bestStreak = snap.longestStreak;
      }
      if (snap.isCompletedToday) {
        completedCount++;
      }
      switch (snap.streakStatus) {
        case StreakStatus.atRisk:
          hasAtRisk = true;
        case StreakStatus.protected:
          hasProtected = true;
        case StreakStatus.active:
          hasActive = true;
        case StreakStatus.broken:
          break;
      }
    }

    final heroStatus = hasAtRisk
        ? StreakStatus.atRisk
        : hasProtected
        ? StreakStatus.protected
        : hasActive
        ? StreakStatus.active
        : StreakStatus.broken;

    final heroStreak = leadItem.snapshot.currentStreak;
    final unitLabel = leadItem.habit.frequencyType == FrequencyType.daily
        ? 'day streak'
        : 'week streak';
    final progress = items.isEmpty
        ? 0.0
        : (completedCount / items.length).clamp(0.0, 1.0);

    return SbHeroCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: spacing.md,
                  runSpacing: spacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '$heroStreak',
                      style: textTheme.displaySmall?.copyWith(
                        fontSize: 44,
                        height: 1.0,
                        letterSpacing: -1.5,
                        fontFeatures: AppTheme.tabularFigures,
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          unitLabel,
                          style: textTheme.titleMedium?.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        Text(
                          'Best $bestStreak',
                          style: textTheme.labelMedium?.copyWith(
                            color: colors.textSecondary,
                            fontFeatures: AppTheme.tabularFigures,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              SizedBox(width: spacing.sm),
              Flexible(child: SbStatusChip(status: heroStatus)),
            ],
          ),
          SizedBox(height: spacing.md),
          Text(
            '$completedCount of ${items.length} complete',
            style: textTheme.labelMedium?.copyWith(
              color: colors.textSecondary,
              fontFeatures: AppTheme.tabularFigures,
            ),
          ),
          SizedBox(height: spacing.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(radii.pill),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 6,
              backgroundColor: colors.surfaceSubtle,
              valueColor: AlwaysStoppedAnimation<Color>(colors.brandPrimary),
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekStrip extends StatelessWidget {
  final LocalDate today;
  final List<HabitWithStreak> items;

  const _WeekStrip({required this.today, required this.items});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final todayIndex = today.weekday - 1; // 0 = Mon .. 6 = Sun
    final completedCount = items
        .where((i) => i.snapshot.isCompletedToday)
        .length;
    final allDoneToday = items.isNotEmpty && completedCount == items.length;
    final anyDoneToday = completedCount > 0;

    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  labels[i],
                  style: textTheme.labelSmall?.copyWith(
                    color: i == todayIndex
                        ? colors.brandOnPrimaryContainer
                        : colors.textSecondary,
                    fontWeight: i == todayIndex
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
                SizedBox(height: spacing.xs),
                if (i == todayIndex)
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: colors.brandPrimary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      allDoneToday
                          ? Icons.check_rounded
                          : anyDoneToday
                          ? Icons.circle
                          : Icons.circle_outlined,
                      size: allDoneToday ? 16 : 8,
                      color: colors.brandOnPrimary,
                    ),
                  )
                else
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: colors.borderHairline,
                        width: 1,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _HabitsSectionHeader extends StatelessWidget {
  final VoidCallback onAddHabit;

  const _HabitsSectionHeader({required this.onAddHabit});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text('Habits', style: textTheme.titleMedium),
          ),
        ),
        TextButton(
          onPressed: onAddHabit,
          style: TextButton.styleFrom(foregroundColor: context.sbLinkColor),
          child: const Text('+ Add'),
        ),
      ],
    );
  }
}

class _TodayEmptyState extends StatelessWidget {
  final bool hasArchivedHabits;
  final VoidCallback onCreateFirstHabit;
  final VoidCallback onViewArchived;

  const _TodayEmptyState({
    required this.hasArchivedHabits,
    required this.onCreateFirstHabit,
    required this.onViewArchived,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          spacing.xl,
          spacing.xxl,
          spacing.xl,
          spacing.fabClearance,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SbSurfaceCard(
            padding: EdgeInsets.all(spacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: colors.brandPrimaryContainer,
                    borderRadius: BorderRadius.circular(radii.card),
                  ),
                  child: Icon(
                    Icons.local_fire_department_rounded,
                    color: colors.brandOnPrimaryContainer,
                    size: 30,
                  ),
                ),
                SizedBox(height: spacing.lg),
                Text(
                  'Start your first streak',
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge,
                ),
                SizedBox(height: spacing.sm),
                Text(
                  'Track daily routines or flexible weekly habits with '
                  'built-in rest days and shields.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                SizedBox(height: spacing.xl),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: onCreateFirstHabit,
                    child: const Text('Create your first habit'),
                  ),
                ),
                if (hasArchivedHabits) ...[
                  SizedBox(height: spacing.sm),
                  TextButton(
                    onPressed: onViewArchived,
                    child: const Text('View archived habits'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TodayLoadingSkeleton extends StatelessWidget {
  final StreakBuddySpacing spacing;

  const _TodayLoadingSkeleton({required this.spacing});

  @override
  Widget build(BuildContext context) {
    final colors = context.sbColors;
    final radii = context.sbRadii;

    return ListView.separated(
      padding: EdgeInsets.all(spacing.lg),
      itemCount: 3,
      separatorBuilder: (_, _) => SizedBox(height: spacing.md),
      itemBuilder: (context, _) => SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(radii.iconBox),
              ),
            ),
            SizedBox(width: spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: 16,
                    width: 140,
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(radii.smOrControl),
                    ),
                  ),
                  SizedBox(height: spacing.sm),
                  Container(
                    height: 14,
                    width: 96,
                    decoration: BoxDecoration(
                      color: colors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(radii.smOrControl),
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(width: spacing.md),
            Container(
              width: spacing.touchMin,
              height: spacing.touchMin,
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

extension on StreakBuddyRadii {
  double get smOrControl => control / 2;
}

/// Formats a [LocalDate] into a concise human-readable header subtitle such as
/// `'Sat, Dec 26'`.
String formatLocalDateHeader(LocalDate date) {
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
  final weekday = weekdays[date.weekday - 1];
  final month = months[date.month - 1];
  return '$weekday, $month ${date.day}';
}
