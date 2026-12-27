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

  Future<void> _handleToggleCheckIn(HabitWithStreak item) async {
    if (_isBusy) return;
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
              icon: const Icon(Icons.edit_outlined),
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

            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final isWide = width >= 840;
                final isCompact = width < 600;

                final summarySection = _HabitSummaryHeader(
                  item: item,
                  accent: accent,
                  useFourColumnGrid: !isCompact && !isWide,
                );

                final todaySection = item.habit.archivedAt != null
                    ? _ArchivedHabitBanner(
                        isBusy: _isBusy,
                        onRestore: () => _handleRestoreHabit(item.habit),
                      )
                    : _TodayCheckInCard(
                        item: item,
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
                                    const SliverToBoxAdapter(
                                      child: _EmptyHistoryCard(),
                                    )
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
                            sliver: const SliverToBoxAdapter(
                              child: _EmptyHistoryCard(),
                            ),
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
  final bool useFourColumnGrid;

  const _HabitSummaryHeader({
    required this.item,
    required this.accent,
    required this.useFourColumnGrid,
  });

  @override
  Widget build(BuildContext context) {
    final habit = item.habit;
    final snapshot = item.snapshot;
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    final isDaily = habit.frequencyType == FrequencyType.daily;
    final currentUnit = isDaily
        ? (snapshot.currentStreak == 1 ? 'day' : 'days')
        : (snapshot.currentStreak == 1 ? 'week' : 'weeks');
    final longestUnit = isDaily
        ? (snapshot.longestStreak == 1 ? 'day' : 'days')
        : (snapshot.longestStreak == 1 ? 'week' : 'weeks');
    final shieldCaption = isDaily
        ? 'Earns +1 every 7 days'
        : 'Earns +1 every 2 weeks';

    final currentTile = SbMetricTile(
      label: 'Current Streak',
      value: '${snapshot.currentStreak} $currentUnit',
      semanticValue: 'Current streak: ${snapshot.currentStreak} $currentUnit',
    );
    final longestTile = SbMetricTile(
      label: 'Longest Streak',
      value: '${snapshot.longestStreak} $longestUnit',
      semanticValue: 'Longest streak: ${snapshot.longestStreak} $longestUnit',
    );
    final shieldsTile = SbMetricTile(
      label: 'Shields Remaining',
      value: '${snapshot.shieldsRemaining} / 3',
      caption: shieldCaption,
      semanticValue:
          'Shields remaining: ${snapshot.shieldsRemaining} of 3. $shieldCaption',
    );
    final totalTile = SbMetricTile(
      label: 'Total Check-ins',
      value: '${snapshot.totalCheckIns}',
      semanticValue: 'Total check-ins: ${snapshot.totalCheckIns}',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: spacing.touchMin,
                    height: spacing.touchMin,
                    decoration: BoxDecoration(
                      color: accent.container,
                      borderRadius: BorderRadius.circular(radii.control),
                    ),
                    child: Icon(
                      HabitIcons.iconFor(habit.iconKey),
                      color: accent.onContainer,
                      size: 26,
                    ),
                  ),
                  SizedBox(width: spacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(habit.title, style: textTheme.headlineMedium),
                        SizedBox(height: spacing.sm),
                        Wrap(
                          spacing: spacing.sm,
                          runSpacing: spacing.xs,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SbStatusChip(status: snapshot.streakStatus),
                            SbShieldPill(
                              shieldsRemaining: snapshot.shieldsRemaining,
                              showMax: true,
                            ),
                          ],
                        ),
                      ],
                    ),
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
            ],
          ),
        ),
        SizedBox(height: spacing.md),
        if (useFourColumnGrid)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: currentTile),
                SizedBox(width: spacing.sm),
                Expanded(child: longestTile),
                SizedBox(width: spacing.sm),
                Expanded(child: shieldsTile),
                SizedBox(width: spacing.sm),
                Expanded(child: totalTile),
              ],
            ),
          )
        else ...[
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: currentTile),
                SizedBox(width: spacing.sm),
                Expanded(child: longestTile),
              ],
            ),
          ),
          SizedBox(height: spacing.sm),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: shieldsTile),
                SizedBox(width: spacing.sm),
                Expanded(child: totalTile),
              ],
            ),
          ),
        ],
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
  final HabitAccentPalette accent;
  final bool isBusy;
  final VoidCallback onToggleCheckIn;
  final VoidCallback onEditNote;

  const _TodayCheckInCard({
    required this.item,
    required this.accent,
    required this.isBusy,
    required this.onToggleCheckIn,
    required this.onEditNote,
  });

  @override
  Widget build(BuildContext context) {
    final isCompleted = item.snapshot.isCompletedToday;
    final note = item.todayCheckIn?.note;
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final radii = context.sbRadii;
    final textTheme = Theme.of(context).textTheme;

    return SbSurfaceCard(
      padding: EdgeInsets.all(spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text("Today's check-in", style: textTheme.titleMedium),
          SizedBox(height: spacing.md),
          if (isCompleted)
            OutlinedButton.icon(
              onPressed: isBusy ? null : onToggleCheckIn,
              icon: Icon(Icons.check_circle_rounded, color: accent.accent),
              label: const Text('Checked in today — Undo'),
            )
          else
            FilledButton.icon(
              onPressed: isBusy ? null : onToggleCheckIn,
              style: FilledButton.styleFrom(
                backgroundColor: accent.accent,
                foregroundColor: accent.onAccent,
              ),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Check in for today'),
            ),
          SizedBox(height: spacing.md),
          Container(
            padding: EdgeInsets.all(spacing.md),
            decoration: BoxDecoration(
              color: colors.surfaceSubtle,
              borderRadius: BorderRadius.circular(radii.control),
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
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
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
                    color: accent.container,
                    borderRadius: BorderRadius.circular(radii.control),
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: accent.onContainer,
                    size: 20,
                  ),
                ),
                SizedBox(width: spacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _formatFullLocalDate(checkIn.localDate),
                        style: textTheme.titleMedium?.copyWith(
                          fontFeatures: AppTheme.tabularFigures,
                        ),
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
                  borderRadius: BorderRadius.circular(radii.control),
                ),
                child: Icon(
                  Icons.shield_rounded,
                  color: protected.foreground,
                  size: 20,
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
  const _EmptyHistoryCard();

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
            "Tap 'Check in for today' above to start your streak.",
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
