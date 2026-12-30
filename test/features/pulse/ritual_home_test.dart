import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_habit_card.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/presentation/ritual_home_screen.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/pulse_formatters.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_ritual_widgets.dart';

void main() {
  group('Unified Ritual Home /ritual (Spec 006 R6)', () {
    late final String bundledCatalogJson;
    late AppDatabase db;
    late InMemorySecureKeyStore identityKeyStore;
    late InMemoryPulseKeyStore pulseKeyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;

    setUpAll(() {
      bundledCatalogJson = File('assets/pulse/catalog.json').readAsStringSync();
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      identityKeyStore = InMemorySecureKeyStore();
      pulseKeyStore = InMemoryPulseKeyStore();
      clock = FakeLocalDateClock(
        today: LocalDate(2026, 12, 30),
        nowUtc: DateTime.utc(2026, 12, 30, 12, 0),
      );
      catalogRepo = PulseCatalogRepository(
        database: db,
        assetLoader: (_) async => bundledCatalogJson,
      );
    });

    tearDown(() async {
      await db.close();
    });

    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      double textScale = 1.0,
      ThemeMode themeMode = ThemeMode.light,
      Size size = const Size(390, 844),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final identityService = IdentityService(
        database: db,
        keyStore: identityKeyStore,
        clock: clock,
      );
      await identityService.ensureIdentity();
      await identityService.acknowledgeDeviceLossDisclosure();

      late ProviderContainer container;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(identityKeyStore),
              pulseKeyStoreProvider.overrideWithValue(pulseKeyStore),
              localDateClockProvider.overrideWithValue(clock),
              pulseCatalogRepositoryProvider.overrideWithValue(catalogRepo),
            ],
            child: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                return const StreakBuddyApp();
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      container.read(themeModeProvider.notifier).setThemeMode(themeMode);
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    Future<void> openRitual(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      unawaited(container.read(appRouterProvider).push(AppRoutes.ritual));
      await tester.pumpAndSettle();
    }

    Future<void> tapVisible(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> insertCheckIn(String habitId, LocalDate date) async {
      final iso = date.toIsoString();
      final now = clock.nowUtc().toUtc().toIso8601String();
      await db
          .into(db.checkIns)
          .insert(
            CheckInsCompanion.insert(
              id: 'ci-$habitId-$iso',
              habitId: habitId,
              localDate: iso,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    Future<void> insertActivityDate(LocalDate date) async {
      await db
          .into(db.reflectionActivityDays)
          .insert(
            ReflectionActivityDaysCompanion.insert(
              activityDate: date.toIsoString(),
            ),
          );
    }

    Future<Habit> createHabit(
      ProviderContainer container, {
      required String title,
      HabitKind kind = HabitKind.standard,
      FrequencyType frequencyType = FrequencyType.daily,
      int targetDaysPerWeek = 7,
      int initialShields = 1,
      String iconKey = 'run',
      String colorKey = 'ember',
    }) {
      return container
          .read(habitRepositoryProvider)
          .createHabit(
            CreateHabitInput(
              title: title,
              iconKey: iconKey,
              colorKey: colorKey,
              habitKind: kind,
              frequencyType: frequencyType,
              targetDaysPerWeek: targetDaysPerWeek,
              initialShields: initialShields,
            ),
          );
    }

    String topicLabelFor(PulseQuestion question, List<PulseTopic> topics) {
      final topicId = question.defaultTopicId;
      if (topicId == null) return '';
      final canonical = resolveCanonicalTopicId(topicId, topics) ?? topicId;
      for (final topic in topics) {
        if (topic.id == canonical) return topic.label;
      }
      return '';
    }

    void expectNoCompositeScore(WidgetTester tester) {
      final texts = tester
          .widgetList<Text>(find.byType(Text))
          .map((widget) => widget.data ?? '')
          .join('\n');
      final semanticsLabels = tester
          .widgetList<Semantics>(find.byType(Semantics))
          .map((widget) => widget.properties.label ?? '')
          .join('\n');
      final combined = '$texts\n$semanticsLabels';
      expect(
        RegExp(
          r'\b(total|overall|composite|score|blended)\b',
          caseSensitive: false,
        ).hasMatch(combined),
        isFalse,
        reason: 'No composite/blended metric should be rendered or announced.',
      );
      for (final line in texts.split('\n')) {
        expect(
          line.contains('HABIT STREAK') && line.contains('REFLECTION STREAK'),
          isFalse,
        );
      }
    }

    testWidgets(
      'populated ritual shows separate counters, weekly reset suggestion, habit rows without check-in controls, routes, and no composite score',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);

        final deepWork = await createHabit(
          container,
          title: 'Deep Work',
          iconKey: 'code',
          colorKey: 'violet',
        );
        final morningRun = await createHabit(container, title: 'Morning Run');
        final weeklyWalk = await createHabit(
          container,
          title: 'Long Walk',
          frequencyType: FrequencyType.weekly,
          targetDaysPerWeek: 1,
          iconKey: 'walk',
          colorKey: 'forest',
        );
        await createHabit(
          container,
          title: 'Evening Pages',
          kind: HabitKind.reflection,
          iconKey: 'journal',
          colorKey: 'ocean',
        );
        final archived = await createHabit(container, title: 'Archived Habit');
        await repo.archiveHabit(archived.id);

        for (final date in [
          LocalDate(2026, 12, 28),
          LocalDate(2026, 12, 29),
          LocalDate(2026, 12, 30),
        ]) {
          await insertCheckIn(deepWork.id, date);
        }
        await insertCheckIn(morningRun.id, LocalDate(2026, 12, 29));
        await insertCheckIn(morningRun.id, LocalDate(2026, 12, 30));
        await insertCheckIn(weeklyWalk.id, LocalDate(2026, 12, 30));
        await tester.pumpAndSettle();

        await openRitual(tester, container);

        final questions = await catalogRepo.getActiveQuestions();
        final topics = await catalogRepo.getAllTopics();
        final firstQuestion = questions.first;
        final firstTopic = topicLabelFor(firstQuestion, topics);

        expect(find.byType(RitualHomeScreen), findsOneWidget);
        expect(find.text('Ritual'), findsOneWidget);
        expect(
          find.text('Habits and reflections, tracked separately.'),
          findsOneWidget,
        );
        expect(find.text('Weekly reset'), findsOneWidget);
        expect(find.text('MON–SUN'), findsNWidgets(2));

        // Habit review line with active/reflection counts; archived excluded.
        expect(
          find.text('4 active habits · 1 reflection habit'),
          findsOneWidget,
        );
        expect(find.text('Archived Habit'), findsNothing);

        // Separate Habit Streak counter using StreakEngine active habits.
        expect(find.text('HABIT STREAK'), findsOneWidget);
        expect(find.text('3 days'), findsOneWidget);
        expect(find.text('4 active habits'), findsOneWidget);
        expect(find.text('Best 3 days'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Habit Streak, 3 days. Best 3 days. 4 active habits.',
          ),
          findsOneWidget,
        );

        // Separate Reflection Streak counter (empty -> real 0 weeks).
        expect(find.text('REFLECTION STREAK'), findsOneWidget);
        expect(find.text('0 weeks'), findsOneWidget);
        expect(find.text('No shields'), findsOneWidget);
        expect(find.text('This week open'), findsOneWidget);
        expect(
          find.text('Write once this week to start your streak.'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Reflection Streak, 0 weeks. MON–SUN. This week open. '
            'Write once this week to start your streak. No shields.',
          ),
          findsOneWidget,
        );

        // Habit rows include reflection and weekly meta, no check-in controls.
        expect(find.byType(SbRitualHabitRow), findsNWidgets(4));
        expect(find.byType(SbCheckInButton), findsNothing);
        expect(find.text('Daily · 3 day streak'), findsOneWidget);
        expect(find.text('Daily · 2 day streak'), findsOneWidget);
        expect(find.text('Weekly · 1 week streak'), findsOneWidget);
        expect(find.text('Reflection habit · 0 day streak'), findsOneWidget);
        expect(find.text(archived.title), findsNothing);
        expect(
          find.bySemanticsLabel(
            'Deep Work, Daily · 3 day streak, status Active. '
            'Double tap to open habit details.',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Evening Pages, Reflection habit · 0 day streak, '
            'status Start fresh. Double tap to open habit details.',
          ),
          findsOneWidget,
        );

        // Section headings are exposed as headers.
        for (final heading in const ['Habits', 'Reflections']) {
          final data = tester
              .getSemantics(find.bySemanticsLabel(heading))
              .getSemanticsData();
          expect(data.flagsCollection.isHeader, isTrue);
        }

        // Weekly Reset suggestion state with deterministic first question.
        expect(find.text('SUGGESTED QUESTION'), findsOneWidget);
        expect(find.text('Self-reflection · $firstTopic'), findsOneWidget);
        expect(find.text(firstQuestion.prompt), findsOneWidget);
        expect(find.text('Write about this'), findsOneWidget);
        expect(find.text('All questions'), findsOneWidget);

        final expectedResetLabel =
            'Weekly reset. MON–SUN. 4 active habits, 1 reflection habit. '
            'Suggested question: ${firstQuestion.prompt}, Self-reflection, '
            '$firstTopic. Write about this. All questions.';
        final resetData = tester
            .getSemantics(find.bySemanticsLabel(expectedResetLabel))
            .getSemanticsData();
        expect(resetData.flagsCollection.isHeader, isTrue);
        expect(find.bySemanticsLabel('Write about this'), findsOneWidget);
        expect(find.bySemanticsLabel('All questions'), findsOneWidget);
        expect(find.bySemanticsLabel('+ Add habit'), findsOneWidget);
        expect(find.bySemanticsLabel('My writings'), findsOneWidget);
        expect(find.bySemanticsLabel('Free write'), findsOneWidget);

        // No composite score / blended metric anywhere.
        expectNoCompositeScore(tester);

        // 48dp action targets.
        expect(
          tester
              .getSize(find.widgetWithText(FilledButton, 'Write about this'))
              .height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester
              .getSize(find.widgetWithText(TextButton, 'All questions'))
              .height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.widgetWithText(TextButton, '+ Add habit')).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.widgetWithText(TextButton, 'My writings')).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.byType(SbRitualHabitRow).first).height,
          greaterThanOrEqualTo(48),
        );

        // Navigation actions.
        await tapVisible(tester, find.text('Write about this'));
        expect(find.text('New writing'), findsOneWidget);
        expect(find.text(firstQuestion.prompt), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        await tapVisible(tester, find.text('All questions'));
        expect(find.text('Questions'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        await tapVisible(tester, find.text('Deep Work'));
        expect(find.text('History'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        await tapVisible(tester, find.text('+ Add habit'));
        expect(find.text('New Habit'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        await tapVisible(tester, find.text('My writings'));
        expect(
          find.text('Your reflections stay private here.'),
          findsOneWidget,
        );
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // The reflection streak card `Free write` opens /pulse/write.
        await tapVisible(tester, find.text('Free write'));
        expect(find.text('New writing'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        // Back from /ritual returns to Today.
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Today'), findsNWidgets(2));
        semantics.dispose();
      },
    );

    testWidgets(
      'empty /ritual shows No habits yet, omits Habit Streak counter, keeps 0 weeks, Weekly Reset suggestion, and Kept separate note',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await pumpApp(tester);
        await openRitual(tester, container);

        final questions = await catalogRepo.getActiveQuestions();
        final topics = await catalogRepo.getAllTopics();
        final firstQuestion = questions.first;
        final firstTopic = topicLabelFor(firstQuestion, topics);

        expect(find.text('No habits yet'), findsOneWidget);
        expect(
          find.text('Create a habit or add a reflection habit to get started.'),
          findsOneWidget,
        );
        expect(find.text('Create habit'), findsOneWidget);
        expect(find.text('HABIT STREAK'), findsNothing);
        expect(find.text('0 days'), findsNothing);
        expect(find.byType(SbHabitStreakCounter), findsNothing);

        expect(find.text('0 weeks'), findsOneWidget);
        expect(find.text('This week open'), findsOneWidget);
        expect(
          find.text('Write once this week to start your streak.'),
          findsOneWidget,
        );
        expect(find.text('No active habits yet'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Weekly reset. MON–SUN. No active habits yet. '
            'Suggested question: ${firstQuestion.prompt}, Self-reflection, '
            '$firstTopic. Write about this. All questions.',
          ),
          findsOneWidget,
        );

        expect(find.text('Kept separate'), findsOneWidget);
        expect(
          find.text(
            'Your habit streaks and reflection streak are never combined.',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Kept separate. Your habit streaks and reflection streak are '
            'never combined.',
          ),
          findsOneWidget,
        );

        expectNoCompositeScore(tester);

        await tapVisible(tester, find.text('Create habit'));
        expect(find.text('New Habit'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('No habits yet'), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets(
      'weekly reset advances after saving the suggested question, stays answered after delete, ignores drafts, and shows all-caught-up',
      (tester) async {
        final container = await pumpApp(tester);
        await openRitual(tester, container);

        final questions = await catalogRepo.getActiveQuestions();
        final q1 = questions.firstWhere((q) => q.id == 'q-sr-01');
        final q2 = questions.firstWhere((q) => q.id == 'q-sr-02');

        expect(find.text(q1.prompt), findsOneWidget);
        expect(find.text('SUGGESTED QUESTION'), findsOneWidget);

        // Save the suggested question through the real editor flow.
        await tapVisible(tester, find.text('Write about this'));
        await tester.enterText(find.byType(TextField), 'My reflection answer.');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.text('Saved privately'), findsOneWidget);
        expect(find.text(q2.prompt), findsOneWidget);
        expect(find.text(q1.prompt), findsNothing);

        final writingRepo = container.read(pulseWritingRepositoryProvider);
        final writingRows = await db.select(db.pulseWritings).get();
        expect(writingRows, hasLength(1));
        expect(writingRows.single.questionId, q1.id);

        // Deleting the writing keeps its question answered.
        await writingRepo.deleteWriting(
          writingId: writingRows.single.id,
          syncState: PulseSyncState.localOnly,
        );
        await tester.pumpAndSettle();
        expect(find.text(q2.prompt), findsOneWidget);
        expect(find.text(q1.prompt), findsNothing);

        // Drafts never mark questions as read.
        await writingRepo.saveDraft(
          draftKey: pulseCreateDraftKey(questionId: q2.id),
          bodyText: 'Draft only for q2',
        );
        await tester.pumpAndSettle();
        expect(find.text(q2.prompt), findsOneWidget);

        // Mark every active question answered -> all caught up.
        for (final question in questions) {
          await db
              .into(db.pulseWritings)
              .insert(
                PulseWritingsCompanion.insert(
                  id: 'seed-${question.id}',
                  authorId: 'local-user',
                  questionId: Value(question.id),
                  bodyCiphertext: 'ciphertext',
                  bodyNonce: 'nonce',
                  weekKey: '2026-12-28',
                  createdAt: '2026-12-30T12:00:00.000Z',
                  updatedAt: '2026-12-30T12:00:00.000Z',
                  syncState: 'local_only',
                ),
              );
        }
        await tester.pumpAndSettle();

        expect(find.text('SUGGESTED QUESTION'), findsNothing);
        expect(find.text('Write about this'), findsNothing);
        expect(find.text('All questions'), findsNothing);
        expect(find.text('WEEKLY RESET'), findsOneWidget);
        expect(find.text('Question pool'), findsOneWidget);
        expect(find.text('All caught up'), findsOneWidget);
        expect(
          find.text(
            "You've answered every question in the pool. Free write to keep "
            'your streak going.',
          ),
          findsOneWidget,
        );
        expect(find.widgetWithText(FilledButton, 'Free write'), findsOneWidget);
        expect(
          find.widgetWithText(TextButton, 'My writings'),
          findsNWidgets(2),
        );
        expect(
          find.bySemanticsLabel(
            'Weekly reset. MON–SUN. No active habits yet. All caught up. '
            "You've answered every question in the pool. Free write. "
            'My writings.',
          ),
          findsOneWidget,
        );

        // All-caught-up actions route correctly.
        await tapVisible(
          tester,
          find.widgetWithText(FilledButton, 'Free write'),
        );
        expect(find.text('New writing'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();

        await tapVisible(
          tester,
          find.widgetWithText(TextButton, 'My writings').first,
        );
        expect(find.byTooltip('Recovery key'), findsOneWidget);
      },
    );

    testWidgets(
      'weekly reset shows all-caught-up actions when the cached pool has no active questions',
      (tester) async {
        await catalogRepo.ensureBundledCatalogSeeded();
        await db
            .update(db.pulseQuestions)
            .write(const PulseQuestionsCompanion(active: Value(0)));

        final container = await pumpApp(tester);
        await openRitual(tester, container);

        expect(find.text('SUGGESTED QUESTION'), findsNothing);
        expect(find.text('Write about this'), findsNothing);
        expect(find.text('All caught up'), findsOneWidget);
        expect(find.widgetWithText(FilledButton, 'Free write'), findsOneWidget);
        expect(
          find.widgetWithText(TextButton, 'My writings'),
          findsNWidgets(2),
        );
        expect(
          find.bySemanticsLabel(
            'Weekly reset. MON–SUN. No active habits yet. All caught up. '
            "You've answered every question in the pool. Free write. "
            'My writings.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'reflection streak shows singular 1 week open with keep-going helper',
      (tester) async {
        final container = await pumpApp(tester);
        // Activity in the immediately preceding Mon–Sun week only.
        await insertActivityDate(LocalDate(2026, 12, 23));
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        expect(find.text('1 week'), findsOneWidget);
        expect(find.text('0 weeks'), findsNothing);
        expect(find.text('This week open'), findsOneWidget);
        expect(find.text('This week counted'), findsNothing);
        expect(
          find.text('Write once by Sunday to keep it going.'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Reflection Streak, 1 week. MON–SUN. This week open. '
            'Write once by Sunday to keep it going. No shields.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'reflection streak shows 3 weeks counted with weekly helper while Habit Streak stays independent',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createHabit(container, title: 'Morning Run');
        await insertCheckIn(habit.id, LocalDate(2026, 12, 30));
        for (final date in [
          LocalDate(2026, 12, 16),
          LocalDate(2026, 12, 23),
          LocalDate(2026, 12, 30),
        ]) {
          await insertActivityDate(date);
        }
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        expect(find.text('3 weeks'), findsOneWidget);
        expect(find.text('This week counted'), findsOneWidget);
        expect(find.text('This week open'), findsNothing);
        expect(
          find.text('One writing each Mon–Sun week keeps it going.'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Reflection Streak, 3 weeks. MON–SUN. This week counted. '
            'One writing each Mon–Sun week keeps it going. No shields.',
          ),
          findsOneWidget,
        );
        // Habit counter remains a day-based habit metric, never 3 weeks.
        expect(find.text('HABIT STREAK'), findsOneWidget);
        expect(find.text('1 day'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Habit Streak, 1 day. Best 1 day. 1 active habit.',
          ),
          findsOneWidget,
        );
        expectNoCompositeScore(tester);
      },
    );

    testWidgets(
      'habit streak counter uses the leading habit frequency unit and first-in-order tie break',
      (tester) async {
        final container = await pumpApp(tester);
        final weeklyFirst = await createHabit(
          container,
          title: 'Weekly First',
          frequencyType: FrequencyType.weekly,
          targetDaysPerWeek: 1,
          iconKey: 'walk',
          colorKey: 'forest',
        );
        // Distinct createdAt so the Today active ordering tie is deterministic.
        clock.setNowUtc(clock.nowUtc().add(const Duration(seconds: 1)));
        final dailySecond = await createHabit(container, title: 'Daily Second');
        await insertCheckIn(weeklyFirst.id, LocalDate(2026, 12, 30));
        await insertCheckIn(dailySecond.id, LocalDate(2026, 12, 30));
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        expect(
          find.bySemanticsLabel(
            'Habit Streak, 1 week. Best 1 week. 2 active habits.',
          ),
          findsOneWidget,
        );
        expect(find.text('1 week'), findsOneWidget);
        expect(find.text('Best 1 week'), findsOneWidget);
        expect(find.text('Weekly · 1 week streak'), findsOneWidget);
        expect(find.text('Daily · 1 day streak'), findsOneWidget);
      },
    );

    testWidgets(
      'duplicate reflection habits are both listed and counted; writing from /ritual free write checks in both with combined confirmation and Undo',
      (tester) async {
        final container = await pumpApp(tester);
        final first = await createHabit(
          container,
          title: 'Pages One',
          kind: HabitKind.reflection,
          iconKey: 'journal',
          colorKey: 'ocean',
        );
        final second = await createHabit(
          container,
          title: 'Pages Two',
          kind: HabitKind.reflection,
          iconKey: 'journal',
          colorKey: 'ocean',
        );
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        expect(find.byType(SbRitualHabitRow), findsNWidgets(2));
        expect(
          find.text('2 active habits · 2 reflection habits'),
          findsOneWidget,
        );
        expect(find.text('Reflection habit · 0 day streak'), findsNWidgets(2));
        expect(
          find.bySemanticsLabel(
            'Habit Streak, 0 days. Best 0 days. 2 active habits.',
          ),
          findsOneWidget,
        );

        await tapVisible(tester, find.widgetWithText(TextButton, 'Free write'));
        expect(find.text('New writing'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Shared reflection.');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        // Back on /ritual with confirmation + Undo (non-Today origin).
        expect(find.text('Reflection saved · Checked in'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        expect(find.text('Reflection habit · 1 day streak'), findsNWidgets(2));
        expect(find.text('1 week'), findsOneWidget);
        expect(find.text('This week counted'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Habit Streak, 1 day. Best 1 day. 2 active habits.',
          ),
          findsOneWidget,
        );

        final checkIns = await db.select(db.checkIns).get();
        expect(checkIns.map((row) => row.habitId).toSet(), {
          first.id,
          second.id,
        });
        expect(await db.select(db.reflectionActivityDays).get(), hasLength(1));

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(find.text("Undid today's check-in"), findsOneWidget);
        expect(find.text('Reflection habit · 0 day streak'), findsNWidgets(2));
        expect(find.text('0 weeks'), findsNothing);
        // Writing and activity date remain; reflection streak stays counted.
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(await db.select(db.reflectionActivityDays).get(), hasLength(1));
        expect(find.text('1 week'), findsOneWidget);
        expect(find.text('This week counted'), findsOneWidget);
        final undone = await db.select(db.checkIns).get();
        expect(undone.every((row) => row.deletedAt != null), isTrue);
        expect(
          find.bySemanticsLabel(
            'Habit Streak, 0 days. Best 0 days. 2 active habits.',
          ),
          findsOneWidget,
        );
      },
    );
  });
}
