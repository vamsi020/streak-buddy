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
import '../../../domain/models/habit_validation.dart';
import '../../../domain/models/local_date.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../application/habit_providers.dart';
import 'widgets/sb_habit_card.dart';
import 'widgets/sb_note_bottom_sheet.dart';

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
    final textTheme = Theme.of(context).textTheme;
    final colors = context.sbColors;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text('Today', style: textTheme.headlineMedium),
            ),
            Text(
              formatLocalDateHeader(today),
              style: textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Badges',
            onPressed: () => context.push(AppRoutes.badges),
            icon: const Icon(Icons.emoji_events_outlined),
          ),
          IconButton(
            tooltip: 'Profile',
            onPressed: () => context.push(AppRoutes.profile),
            icon: const Icon(Icons.person_outline_rounded),
          ),
          SizedBox(width: spacing.xs),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push(AppRoutes.newHabit),
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Habit'),
      ),
      body: SafeArea(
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
                onCreateFirstHabit: () => context.push(AppRoutes.newHabit),
                onViewArchived: () => context.push(AppRoutes.profile),
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                final isMultiColumn = constraints.maxWidth >= 600;
                final horizontalPadding = spacing.lg;
                final bottomPadding = spacing.fabClearance;

                if (!isMultiColumn) {
                  return ListView.separated(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      spacing.md,
                      horizontalPadding,
                      bottomPadding,
                    ),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => SizedBox(height: spacing.md),
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return SbHabitCard(
                        item: item,
                        isBusy: _busyHabitIds.contains(item.habit.id),
                        onOpenDetail: () =>
                            context.push('/habits/${item.habit.id}'),
                        onToggleCheckIn: () => _handleToggleCheckIn(item),
                      );
                    },
                  );
                }

                // Adaptive 2-column row layout avoids fixed-aspect-ratio
                // clipping at 2.0x text scaling while centering on wide viewports.
                final rowCount = (items.length + 1) ~/ 2;
                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        horizontalPadding,
                        spacing.md,
                        horizontalPadding,
                        bottomPadding,
                      ),
                      itemCount: rowCount,
                      separatorBuilder: (_, _) => SizedBox(height: spacing.lg),
                      itemBuilder: (context, rowIndex) {
                        final leftIndex = rowIndex * 2;
                        final rightIndex = leftIndex + 1;
                        final left = items[leftIndex];
                        final right = rightIndex < items.length
                            ? items[rightIndex]
                            : null;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: SbHabitCard(
                                item: left,
                                isBusy: _busyHabitIds.contains(left.habit.id),
                                onOpenDetail: () =>
                                    context.push('/habits/${left.habit.id}'),
                                onToggleCheckIn: () =>
                                    _handleToggleCheckIn(left),
                              ),
                            ),
                            SizedBox(width: spacing.lg),
                            Expanded(
                              child: right == null
                                  ? const SizedBox.shrink()
                                  : SbHabitCard(
                                      item: right,
                                      isBusy: _busyHabitIds.contains(
                                        right.habit.id,
                                      ),
                                      onOpenDetail: () => context.push(
                                        '/habits/${right.habit.id}',
                                      ),
                                      onToggleCheckIn: () =>
                                          _handleToggleCheckIn(right),
                                    ),
                            ),
                          ],
                        );
                      },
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
                borderRadius: BorderRadius.circular(radii.control),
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
                borderRadius: BorderRadius.circular(radii.control),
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
