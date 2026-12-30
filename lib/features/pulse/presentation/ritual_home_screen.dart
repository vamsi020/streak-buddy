import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock/clock_provider.dart';
import '../../../core/clock/day_rollover_timer.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/widgets/sb_primitives.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../check_ins/application/check_in_controller.dart';
import '../../habits/application/habit_providers.dart';
import '../application/pulse_providers.dart';
import 'widgets/pulse_formatters.dart';
import 'widgets/sb_ritual_widgets.dart';

/// Unified Ritual Home (`/ritual`).
///
/// Displays the Weekly Reset Card, a **Habits** section with a `StreakEngine`
/// Habit Streak counter and compact habit rows, and a **Reflections** section
/// with a weekly `ReflectionStreakEngine` Reflection Streak counter.
///
/// Habit streaks and reflection streaks are always separate counters — never
/// summed, blended, or shown as a composite score (D10). The screen is fully
/// local-first/offline-capable and replaces all sections with a loading
/// skeleton or a retryable local-read error card.
class RitualHomeScreen extends ConsumerStatefulWidget {
  const RitualHomeScreen({super.key});

  @override
  ConsumerState<RitualHomeScreen> createState() => _RitualHomeScreenState();
}

class _RitualHomeScreenState extends ConsumerState<RitualHomeScreen>
    with WidgetsBindingObserver {
  DayRolloverTimer? _dayRolloverTimer;
  bool _isNavigating = false;
  bool _isRetrying = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dayRolloverTimer = DayRolloverTimer(
      clock: ref.read(localDateClockProvider),
      onRollover: () => unawaited(_refreshForCurrentDate(invalidate: true)),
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
      unawaited(_refreshForCurrentDate(invalidate: true));
    }
  }

  Future<void> _refreshForCurrentDate({required bool invalidate}) async {
    if (!mounted) return;
    try {
      await ref.read(checkInControllerProvider).reconcileAllHabits();
      if (!mounted) return;
      if (invalidate) {
        // Re-evaluate habit snapshots against the new local date and rebuild so
        // the reflection streak re-derives from the new `todayLocalDate`.
        ref.invalidate(activeHabitsWithStreaksProvider);
        if (mounted) {
          setState(() {});
        }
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

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.today);
    }
  }

  Future<void> _push(String location) async {
    if (_isNavigating || !mounted) return;
    setState(() => _isNavigating = true);
    try {
      await context.push(location);
    } finally {
      if (mounted) {
        setState(() => _isNavigating = false);
      }
    }
  }

  String _questionWriteLocation(String questionId) {
    return Uri(
      path: AppRoutes.pulseWrite,
      queryParameters: {'questionId': questionId},
    ).toString();
  }

  /// Invalidates every `/ritual` data provider and keeps the screen in a
  /// loading state until the reload attempts settle. While in flight, duplicate
  /// Retry taps are ignored and the error card is replaced by the loading
  /// skeleton.
  Future<void> _handleRetry() async {
    if (_isRetrying) return;
    setState(() => _isRetrying = true);
    ref.invalidate(activeHabitsProvider);
    ref.invalidate(allActiveCheckInsProvider);
    ref.invalidate(allShieldUsagesProvider);
    ref.invalidate(activeHabitsWithStreaksProvider);
    ref.invalidate(reflectionActivityDatesProvider);
    ref.invalidate(pulseQuestionsProvider(const PulseQuestionsFilter()));
    ref.invalidate(pulseTopicsProvider);
    ref.invalidate(answeredQuestionIdsProvider);
    try {
      await Future.wait<Object?>([
        ref.read(activeHabitsWithStreaksProvider.future),
        ref.read(reflectionActivityDatesProvider.future),
        ref.read(pulseQuestionsProvider(const PulseQuestionsFilter()).future),
        ref.read(pulseTopicsProvider.future),
        ref.read(answeredQuestionIdsProvider.future),
      ]);
    } catch (_) {
      // A failed reload is already represented by the watched providers' error
      // state; clearing `_isRetrying` reveals the retryable error card.
    } finally {
      if (mounted) {
        setState(() => _isRetrying = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final habitsAsync = ref.watch(activeHabitsWithStreaksProvider);
    final activityAsync = ref.watch(reflectionActivityDatesProvider);
    final questionsAsync = ref.watch(
      pulseQuestionsProvider(const PulseQuestionsFilter()),
    );
    final topicsAsync = ref.watch(pulseTopicsProvider);
    final answeredAsync = ref.watch(answeredQuestionIdsProvider);

    final hasError =
        habitsAsync.hasError ||
        activityAsync.hasError ||
        questionsAsync.hasError ||
        topicsAsync.hasError ||
        answeredAsync.hasError;
    final hasAllData =
        habitsAsync.hasValue &&
        activityAsync.hasValue &&
        questionsAsync.hasValue &&
        topicsAsync.hasValue &&
        answeredAsync.hasValue;

    final today = ref.watch(localDateClockProvider).todayLocalDate();

    return Scaffold(
      appBar: _buildAppBar(context),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final isWide = width >= 840;
            final double? maxWidth = width >= 840
                ? 1040
                : width >= 600
                ? 720
                : null;

            final Widget content;
            if (_isRetrying) {
              content = _buildLoadingState(context, isWide: isWide);
            } else if (hasError) {
              content = _buildErrorState(context);
            } else if (!hasAllData) {
              content = _buildLoadingState(context, isWide: isWide);
            } else {
              content = _buildSuccessState(
                context,
                isWide: isWide,
                today: today,
                habits: habitsAsync.requireValue,
                activityDates: activityAsync.requireValue,
                questions: questionsAsync.requireValue,
                topics: topicsAsync.requireValue,
                answeredQuestionIds: answeredAsync.requireValue,
              );
            }

            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth ?? double.infinity,
                ),
                child: content,
              ),
            );
          },
        ),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context) {
    final colors = context.sbColors;
    final textTheme = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final contentHeight = scaler.scale(20) * 1.3 + scaler.scale(11) * 1.3 + 4;
    final computed = contentHeight + 16;
    final toolbarHeight = computed < kToolbarHeight ? kToolbarHeight : computed;

    return AppBar(
      toolbarHeight: toolbarHeight,
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: _handleBack,
      ),
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text('Ritual', style: textTheme.titleLarge),
          ),
          Text(
            'Habits and reflections, tracked separately.',
            style: textTheme.labelSmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(BuildContext context) {
    final colors = context.sbColors;
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        spacing.xl,
        spacing.lg,
        spacing.xl,
        spacing.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbErrorBanner(
            title: "Couldn't load your ritual",
            message:
                'There was a problem reading your local habits and '
                'reflections. Nothing was changed — please try again.',
            onRetry: () => unawaited(_handleRetry()),
          ),
          SizedBox(height: spacing.md),
          Text(
            'Your data is still on this device — nothing was changed.',
            style: textTheme.bodySmall?.copyWith(color: colors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingState(BuildContext context, {required bool isWide}) {
    final spacing = context.sbSpacing;
    final textTheme = Theme.of(context).textTheme;
    final colors = context.sbColors;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        spacing.xl,
        spacing.lg,
        spacing.xl,
        spacing.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              'Loading your ritual…',
              style: textTheme.labelMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
          SizedBox(height: spacing.md),
          _RitualLoadingSkeleton(isWide: isWide),
        ],
      ),
    );
  }

  Widget _buildSuccessState(
    BuildContext context, {
    required bool isWide,
    required LocalDate today,
    required List<HabitWithStreak> habits,
    required List<LocalDate> activityDates,
    required List<PulseQuestion> questions,
    required List<PulseTopic> topics,
    required Set<String> answeredQuestionIds,
  }) {
    final spacing = context.sbSpacing;

    final reflectionSnapshot = ReflectionStreakEngine.evaluate(
      activityDates: activityDates,
      todayLocalDate: today,
    );

    final suggestion = firstUnreadQuestion(
      questions: questions,
      answeredQuestionIds: answeredQuestionIds,
    );

    String? familyLabel;
    String? topicLabel;
    if (suggestion != null) {
      familyLabel = pulseFamilyLabel(suggestion.family);
      final topicId = suggestion.defaultTopicId;
      if (topicId != null && topicId.isNotEmpty) {
        final canonicalId = resolveCanonicalTopicId(topicId, topics) ?? topicId;
        for (final topic in topics) {
          if (topic.id == canonicalId) {
            topicLabel = topic.label;
            break;
          }
        }
      }
    }

    final activeHabitCount = habits.length;
    final reflectionHabitCount = habits
        .where((item) => item.habit.habitKind.isReflection)
        .length;

    final weeklyReset = SbWeeklyResetCard(
      activeHabitCount: activeHabitCount,
      reflectionHabitCount: reflectionHabitCount,
      suggestedQuestion: suggestion,
      suggestedFamilyLabel: familyLabel,
      suggestedTopicLabel: topicLabel,
      onWriteSuggested: () {
        final question = suggestion;
        if (question == null) return;
        unawaited(_push(_questionWriteLocation(question.id)));
      },
      onAllQuestions: () => unawaited(_push(AppRoutes.pulseQuestions)),
      onFreeWrite: () => unawaited(_push(AppRoutes.pulseWrite)),
      onMyWritings: () => unawaited(_push(AppRoutes.pulseWritings)),
    );

    final habitsSection = _buildHabitsSection(context, habits);
    final reflectionsSection = _buildReflectionsSection(
      context,
      reflectionSnapshot,
    );
    final keptSeparateNote = const SbInfoBanner(
      neutral: true,
      icon: Icons.info_outline_rounded,
      title: 'Kept separate',
      message: 'Your habit streaks and reflection streak are never combined.',
    );

    final padding = EdgeInsets.fromLTRB(
      spacing.xl,
      spacing.lg,
      spacing.xl,
      spacing.xxl,
    );

    if (isWide) {
      return SingleChildScrollView(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      weeklyReset,
                      SizedBox(height: spacing.xxl),
                      habitsSection,
                    ],
                  ),
                ),
                SizedBox(width: spacing.xxl),
                Expanded(child: reflectionsSection),
              ],
            ),
            if (habits.isEmpty) ...[
              SizedBox(height: spacing.xl),
              keptSeparateNote,
            ],
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          weeklyReset,
          SizedBox(height: spacing.xxl),
          habitsSection,
          SizedBox(height: spacing.xxl),
          reflectionsSection,
          if (habits.isEmpty) ...[
            SizedBox(height: spacing.xl),
            keptSeparateNote,
          ],
        ],
      ),
    );
  }

  Widget _buildHabitsSection(
    BuildContext context,
    List<HabitWithStreak> habits,
  ) {
    final spacing = context.sbSpacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RitualSectionHeader(
          title: 'Habits',
          action: TextButton(
            onPressed: () => unawaited(_push(AppRoutes.newHabit)),
            style: TextButton.styleFrom(foregroundColor: context.sbLinkColor),
            child: const Text('+ Add habit'),
          ),
        ),
        SizedBox(height: spacing.sm),
        if (habits.isEmpty)
          SbRitualHabitsEmptyCard(
            onCreateHabit: () => unawaited(_push(AppRoutes.newHabit)),
          )
        else ...[
          SbHabitStreakCounter(items: habits),
          SizedBox(height: spacing.md),
          for (var i = 0; i < habits.length; i++) ...[
            if (i > 0) SizedBox(height: spacing.sm),
            SbRitualHabitRow(
              item: habits[i],
              onTap: () => unawaited(_push('/habits/${habits[i].habit.id}')),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildReflectionsSection(
    BuildContext context,
    ReflectionStreakSnapshot snapshot,
  ) {
    final spacing = context.sbSpacing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RitualSectionHeader(
          title: 'Reflections',
          action: TextButton(
            onPressed: () => unawaited(_push(AppRoutes.pulseWritings)),
            style: TextButton.styleFrom(foregroundColor: context.sbLinkColor),
            child: const Text('My writings'),
          ),
        ),
        SizedBox(height: spacing.sm),
        SbReflectionStreakCard(
          snapshot: snapshot,
          onFreeWrite: () => unawaited(_push(AppRoutes.pulseWrite)),
        ),
      ],
    );
  }
}

class _RitualSectionHeader extends StatelessWidget {
  final String title;
  final Widget? action;

  const _RitualSectionHeader({required this.title, this.action});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: Text(title, style: textTheme.titleMedium),
          ),
        ),
        ?action,
      ],
    );
  }
}

class _RitualLoadingSkeleton extends StatelessWidget {
  final bool isWide;

  const _RitualLoadingSkeleton({required this.isWide});

  @override
  Widget build(BuildContext context) {
    final spacing = context.sbSpacing;
    final colors = context.sbColors;
    final radii = context.sbRadii;

    Widget block(double height, {double? width, double? radius}) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radius ?? radii.smOrControl),
        ),
      );
    }

    Widget iconBlock() {
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: BorderRadius.circular(radii.iconBox),
        ),
      );
    }

    final weeklyResetSkeleton = ExcludeSemantics(
      child: SbHeroCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                iconBlock(),
                SizedBox(width: spacing.sm),
                Expanded(child: block(16)),
                SizedBox(width: spacing.sm),
                block(12, width: 56),
              ],
            ),
            SizedBox(height: spacing.sm),
            block(12, width: 140),
            SizedBox(height: spacing.lg),
            block(12, width: 168),
            SizedBox(height: spacing.sm),
            Container(
              padding: EdgeInsets.all(spacing.lg),
              decoration: BoxDecoration(
                color: colors.surfaceSubtle,
                borderRadius: BorderRadius.circular(radii.control),
                border: Border.all(color: colors.borderHairline, width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  block(14),
                  SizedBox(height: spacing.sm),
                  block(14, width: 180),
                ],
              ),
            ),
            SizedBox(height: spacing.lg),
            Wrap(
              spacing: spacing.md,
              runSpacing: spacing.sm,
              children: [
                block(48, width: 140, radius: radii.control),
                block(48, width: 104, radius: radii.control),
              ],
            ),
          ],
        ),
      ),
    );

    final habitCounterSkeleton = ExcludeSemantics(
      child: SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            iconBlock(),
            SizedBox(width: spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  block(12, width: 96),
                  SizedBox(height: spacing.sm),
                  block(30, width: 128),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    Widget habitRowSkeleton() {
      return ExcludeSemantics(
        child: SbSurfaceCard(
          padding: EdgeInsets.all(spacing.lg),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              iconBlock(),
              SizedBox(width: spacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    block(16),
                    SizedBox(height: spacing.xs),
                    block(12, width: 140),
                  ],
                ),
              ),
              SizedBox(width: spacing.sm),
              block(24, width: 68, radius: radii.pill),
            ],
          ),
        ),
      );
    }

    final reflectionsSkeleton = ExcludeSemantics(
      child: SbSurfaceCard(
        padding: EdgeInsets.all(spacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            iconBlock(),
            SizedBox(width: spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  block(12, width: 140),
                  SizedBox(height: spacing.sm),
                  block(30, width: 104),
                  SizedBox(height: spacing.md),
                  block(24, width: 128, radius: radii.pill),
                  SizedBox(height: spacing.sm),
                  block(12, width: 200),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                weeklyResetSkeleton,
                SizedBox(height: spacing.xxl),
                habitCounterSkeleton,
                SizedBox(height: spacing.md),
                habitRowSkeleton(),
                SizedBox(height: spacing.sm),
                habitRowSkeleton(),
              ],
            ),
          ),
          SizedBox(width: spacing.xxl),
          Expanded(child: reflectionsSkeleton),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        weeklyResetSkeleton,
        SizedBox(height: spacing.xxl),
        habitCounterSkeleton,
        SizedBox(height: spacing.md),
        habitRowSkeleton(),
        SizedBox(height: spacing.sm),
        habitRowSkeleton(),
        SizedBox(height: spacing.xxl),
        reflectionsSkeleton,
      ],
    );
  }
}

extension on StreakBuddyRadii {
  double get smOrControl => control / 2;
}
