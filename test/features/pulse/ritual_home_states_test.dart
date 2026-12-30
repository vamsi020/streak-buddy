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
import 'package:streak_buddy/domain/streak_engine/streak_engine.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_ritual_entry_pill.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/presentation/widgets/sb_ritual_widgets.dart';

void main() {
  group('Ritual Home states, layout & accessibility (Spec 006 R6)', () {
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
      Future<List<HabitWithStreak>> Function()? habitsOverride,
      Stream<List<LocalDate>> Function()? activityOverride,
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
              if (habitsOverride != null)
                activeHabitsWithStreaksProvider.overrideWith(
                  (ref) => habitsOverride(),
                ),
              if (activityOverride != null)
                reflectionActivityDatesProvider.overrideWith(
                  (ref) => activityOverride(),
                ),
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

    testWidgets(
      'loading skeleton replaces all sections and gates reflection UI until reflectionActivityDatesProvider resolves',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final activityController = StreamController<List<LocalDate>>();
        addTearDown(() async {
          if (!activityController.isClosed) {
            await activityController.close();
          }
        });
        final container = await pumpApp(
          tester,
          activityOverride: () => activityController.stream,
        );

        await openRitual(tester, container);

        expect(find.text('Loading your ritual…'), findsOneWidget);
        expect(find.byType(SbHabitStreakCounter), findsNothing);
        expect(find.byType(SbReflectionStreakCard), findsNothing);
        expect(find.text('HABIT STREAK'), findsNothing);
        expect(find.text('REFLECTION STREAK'), findsNothing);
        expect(find.text('0 weeks'), findsNothing);
        expect(find.text('Weekly reset'), findsNothing);
        expect(find.text('Write about this'), findsNothing);
        expect(find.text('No habits yet'), findsNothing);
        final captionData = tester
            .getSemantics(find.bySemanticsLabel('Loading your ritual…'))
            .getSemanticsData();
        expect(captionData.flagsCollection.isLiveRegion, isTrue);

        activityController.add(const <LocalDate>[]);
        await tester.pumpAndSettle();

        expect(find.text('Loading your ritual…'), findsNothing);
        expect(find.text('REFLECTION STREAK'), findsOneWidget);
        expect(find.text('0 weeks'), findsOneWidget);
        expect(find.text('Weekly reset'), findsOneWidget);
        expect(find.text('No habits yet'), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets(
      'local read error replaces sections with retryable error card and Retry recovers',
      (tester) async {
        final semantics = tester.ensureSemantics();
        var shouldFail = true;
        final container = await pumpApp(
          tester,
          activityOverride: () => shouldFail
              ? Stream<List<LocalDate>>.error(StateError('local read failed'))
              : Stream<List<LocalDate>>.value(const <LocalDate>[]),
        );

        await openRitual(tester, container);

        expect(find.text("Couldn't load your ritual"), findsOneWidget);
        expect(
          find.text(
            'There was a problem reading your local habits and reflections. '
            'Nothing was changed — please try again.',
          ),
          findsOneWidget,
        );
        expect(
          find.text('Your data is still on this device — nothing was changed.'),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);
        expect(find.text('HABIT STREAK'), findsNothing);
        expect(find.text('REFLECTION STREAK'), findsNothing);
        expect(find.text('Weekly reset'), findsNothing);
        expect(find.text('No habits yet'), findsNothing);

        final retryButton = find.ancestor(
          of: find.text('Retry'),
          matching: find.byType(FilledButton),
        );
        expect(retryButton, findsOneWidget);
        expect(tester.getSize(retryButton).height, greaterThanOrEqualTo(48));
        expect(
          tester
              .widgetList<Semantics>(find.byType(Semantics))
              .any((widget) => widget.properties.liveRegion == true),
          isTrue,
        );

        shouldFail = false;
        await tapVisible(tester, find.text('Retry'));

        expect(find.text("Couldn't load your ritual"), findsNothing);
        expect(find.text('No habits yet'), findsOneWidget);
        expect(find.text('0 weeks'), findsOneWidget);
        expect(find.text('Weekly reset'), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets(
      'Retry shows the loading skeleton in flight and ignores duplicate taps',
      (tester) async {
        var attempts = 0;
        final retryStream = StreamController<List<LocalDate>>();
        addTearDown(() async {
          if (!retryStream.isClosed) {
            await retryStream.close();
          }
        });
        final container = await pumpApp(
          tester,
          activityOverride: () {
            attempts++;
            if (attempts == 1) {
              return Stream<List<LocalDate>>.error(
                StateError('local read failed'),
              );
            }
            return retryStream.stream;
          },
        );

        await openRitual(tester, container);
        expect(find.text("Couldn't load your ritual"), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        final retry = find.text('Retry');
        await tester.tap(retry);
        // Second tap before the frame updates is ignored while in flight.
        await tester.tap(retry, warnIfMissed: false);
        await tester.pump();

        expect(attempts, 2);
        expect(find.text('Loading your ritual…'), findsOneWidget);
        expect(find.text('Retry'), findsNothing);
        expect(find.text("Couldn't load your ritual"), findsNothing);
        expect(find.byType(SbHabitStreakCounter), findsNothing);

        retryStream.add(const <LocalDate>[]);
        await tester.pumpAndSettle();

        expect(find.text('Loading your ritual…'), findsNothing);
        expect(find.text("Couldn't load your ritual"), findsNothing);
        expect(find.text('0 weeks'), findsOneWidget);
        expect(find.text('Weekly reset'), findsOneWidget);
      },
    );

    testWidgets(
      'resume and midnight day rollover refresh today-dependent habit and reflection streaks',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createHabit(
          container,
          title: 'Morning Run',
          initialShields: 0,
        );
        await insertCheckIn(habit.id, LocalDate(2026, 12, 29));
        await insertCheckIn(habit.id, LocalDate(2026, 12, 30));
        await insertActivityDate(LocalDate(2026, 12, 30));
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        expect(
          find.bySemanticsLabel(
            'Habit Streak, 2 days. Best 2 days. 1 active habit.',
          ),
          findsOneWidget,
        );
        expect(find.text('1 week'), findsOneWidget);
        expect(find.text('This week counted'), findsOneWidget);

        // Advance the local date to the next Monday–Sunday week.
        clock.setToday(
          LocalDate(2027, 1, 5),
          nowUtc: DateTime.utc(2027, 1, 5, 12, 0),
        );
        final expectedAfterResume = StreakEngine.evaluate(
          habit: habit.toHabitConfig(),
          activeCheckInDates: [
            LocalDate(2026, 12, 29),
            LocalDate(2026, 12, 30),
          ],
          existingShieldUsages: const <ShieldUsageRecord>[],
          todayLocalDate: LocalDate(2027, 1, 5),
        ).snapshot;
        final dayWord = expectedAfterResume.currentStreak == 1 ? 'day' : 'days';
        final bestDayWord = expectedAfterResume.longestStreak == 1
            ? 'day'
            : 'days';
        expect(
          '${expectedAfterResume.currentStreak} $dayWord',
          isNot('2 days'),
        );

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel(
            'Habit Streak, ${expectedAfterResume.currentStreak} $dayWord. '
            'Best ${expectedAfterResume.longestStreak} $bestDayWord. '
            '1 active habit.',
          ),
          findsOneWidget,
        );
        expect(find.text('This week open'), findsOneWidget);
        expect(find.text('This week counted'), findsNothing);
        expect(
          find.text('Write once by Sunday to keep it going.'),
          findsOneWidget,
        );

        // Next week with no new activity: a missed full week resets the
        // reflection streak; the DayRolloverTimer refresh updates the UI.
        clock.setToday(
          LocalDate(2027, 1, 12),
          nowUtc: DateTime.utc(2027, 1, 12, 12, 0),
        );
        await tester.pump(const Duration(hours: 25));
        await tester.pumpAndSettle();

        expect(find.text('0 weeks'), findsOneWidget);
        expect(find.text('1 week'), findsNothing);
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
      },
    );

    testWidgets(
      'wide layout uses centered 1040dp two columns with reading order preserved',
      (tester) async {
        final container = await pumpApp(tester, size: const Size(1280, 900));
        final habit = await createHabit(container, title: 'Morning Run');
        await insertCheckIn(habit.id, LocalDate(2026, 12, 30));
        await insertActivityDate(LocalDate(2026, 12, 30));
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        final resetRect = tester.getRect(find.byType(SbWeeklyResetCard));
        final reflectionRect = tester.getRect(
          find.byType(SbReflectionStreakCard),
        );
        final habitCounterRect = tester.getRect(
          find.byType(SbHabitStreakCounter),
        );

        // Centered 1040dp max width: left content starts after the 120dp
        // margin plus 20dp horizontal padding.
        expect(resetRect.left, greaterThanOrEqualTo(120));
        expect(resetRect.width, lessThanOrEqualTo(489));
        // Weekly Reset + Habits live in the left column; Reflections in the
        // right column.
        expect(reflectionRect.left, greaterThan(resetRect.right));
        expect(reflectionRect.left, greaterThan(habitCounterRect.right));
        expect(
          tester.getTopLeft(find.text('Reflections')).dx,
          greaterThan(tester.getTopLeft(find.text('Habits')).dx),
        );
        // Visual hierarchy in the left column: Weekly Reset then Habits.
        expect(
          tester.getTopLeft(find.text('HABIT STREAK')).dy,
          greaterThan(tester.getTopLeft(find.text('Weekly reset')).dy),
        );
      },
    );

    testWidgets(
      'medium layout centers maxWidth 720dp and stacks sections in one column',
      (tester) async {
        final container = await pumpApp(tester, size: const Size(720, 960));
        final habit = await createHabit(container, title: 'Morning Run');
        await insertCheckIn(habit.id, LocalDate(2026, 12, 30));
        await tester.pumpAndSettle();
        await openRitual(tester, container);

        final resetRect = tester.getRect(find.byType(SbWeeklyResetCard));
        final reflectionRect = tester.getRect(
          find.byType(SbReflectionStreakCard),
        );
        expect(resetRect.width, lessThanOrEqualTo(680.5));
        expect(resetRect.left, greaterThan(0));
        expect(reflectionRect.top, greaterThan(resetRect.bottom));
      },
    );

    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'ritual renders unclipped at 2.0x with >=48dp targets (${mode.name})',
        (tester) async {
          final container = await pumpApp(
            tester,
            textScale: 2.0,
            themeMode: mode,
          );
          final standard = await createHabit(
            container,
            title: 'Long habit title that wraps across multiple lines at 2.0x',
          );
          await createHabit(
            container,
            title: 'Long reflection habit title that wraps safely at 2.0x',
            kind: HabitKind.reflection,
            iconKey: 'journal',
            colorKey: 'ocean',
          );
          await insertCheckIn(standard.id, LocalDate(2026, 12, 30));
          await insertActivityDate(LocalDate(2026, 12, 30));
          await tester.pumpAndSettle();
          await openRitual(tester, container);

          expect(tester.takeException(), isNull);
          expect(find.text('Weekly reset'), findsOneWidget);
          expect(find.text('HABIT STREAK'), findsOneWidget);
          expect(find.text('REFLECTION STREAK'), findsOneWidget);

          expect(
            tester
                .getSize(find.widgetWithText(FilledButton, 'Write about this'))
                .height,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester
                .getSize(find.widgetWithText(TextButton, '+ Add habit'))
                .height,
            greaterThanOrEqualTo(48),
          );

          await tester.scrollUntilVisible(
            find.byType(SbReflectionStreakCard),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(tester.takeException(), isNull);
          expect(
            tester
                .getSize(find.widgetWithText(TextButton, 'Free write'))
                .height,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester.getSize(find.byType(SbRitualHabitRow).first).height,
            greaterThanOrEqualTo(48),
          );
        },
      );

      testWidgets(
        'empty ritual with all-caught-up Weekly Reset renders unclipped at 2.0x (${mode.name})',
        (tester) async {
          await catalogRepo.ensureBundledCatalogSeeded();
          await db
              .update(db.pulseQuestions)
              .write(const PulseQuestionsCompanion(active: Value(0)));
          final container = await pumpApp(
            tester,
            textScale: 2.0,
            themeMode: mode,
          );
          await openRitual(tester, container);

          expect(find.text('No habits yet'), findsOneWidget);
          expect(find.text('All caught up'), findsOneWidget);
          expect(tester.takeException(), isNull);
          expect(
            tester
                .getSize(find.widgetWithText(OutlinedButton, 'Create habit'))
                .height,
            greaterThanOrEqualTo(48),
          );
          expect(
            tester
                .getSize(find.widgetWithText(FilledButton, 'Free write'))
                .height,
            greaterThanOrEqualTo(48),
          );
          await tester.scrollUntilVisible(
            find.text('Kept separate'),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'Light links use brandOnPrimaryContainer and Dark links keep brandPrimary',
      (tester) async {
        Color? resolveForeground(ButtonStyle? style) {
          return style?.foregroundColor?.resolve(const <WidgetState>{});
        }

        for (final (mode, expectedColor) in [
          (ThemeMode.light, StreakBuddyColors.light.brandOnPrimaryContainer),
          (ThemeMode.dark, StreakBuddyColors.dark.brandPrimary),
        ]) {
          final container = await pumpApp(tester, themeMode: mode);
          await openRitual(tester, container);

          final addHabit = tester.widget<TextButton>(
            find.widgetWithText(TextButton, '+ Add habit'),
          );
          final myWritings = tester.widget<TextButton>(
            find.widgetWithText(TextButton, 'My writings'),
          );
          final allQuestions = tester.widget<TextButton>(
            find.widgetWithText(TextButton, 'All questions'),
          );
          final freeWrite = tester.widget<TextButton>(
            find.widgetWithText(TextButton, 'Free write'),
          );
          final createHabit = tester.widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Create habit'),
          );

          expect(resolveForeground(addHabit.style), expectedColor);
          expect(resolveForeground(myWritings.style), expectedColor);
          expect(resolveForeground(allQuestions.style), expectedColor);
          expect(resolveForeground(freeWrite.style), expectedColor);
          expect(resolveForeground(createHabit.style), expectedColor);

          await tester.tap(find.byTooltip('Back'));
          await tester.pumpAndSettle();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(Duration.zero);
        }
      },
    );

    testWidgets(
      'tap reflection pen -> write -> both independent counters and rows update',
      (tester) async {
        final container = await pumpApp(tester);
        final standard = await createHabit(container, title: 'Morning Run');
        final reflection = await createHabit(
          container,
          title: 'Evening Pages',
          kind: HabitKind.reflection,
          iconKey: 'journal',
          colorKey: 'ocean',
        );
        await tester.pumpAndSettle();

        // Before writing: both counters are zero and separate.
        expect(find.text('0 days'), findsOneWidget);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);

        await tapVisible(
          tester,
          find.byTooltip('Write a reflection to check in Evening Pages'),
        );
        expect(find.text('New writing'), findsOneWidget);
        await tester.enterText(
          find.byType(TextField),
          'Writing updates the reflection habit and activity date.',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        // Today card now checked-in; standard habit remains untouched.
        expect(find.text('Reflection · Checked in today'), findsOneWidget);
        expect(find.text('1 day streak'), findsOneWidget);
        expect(find.text('0 days'), findsOneWidget);

        final checkIns = await db.select(db.checkIns).get();
        expect(checkIns, hasLength(1));
        expect(checkIns.single.habitId, reflection.id);
        expect(checkIns.any((row) => row.habitId == standard.id), isFalse);
        expect(
          (await db.select(db.reflectionActivityDays).get())
              .map((row) => row.activityDate)
              .toList(),
          ['2026-12-30'],
        );

        await tapVisible(tester, find.byType(SbRitualEntryPill));

        // Habit Streak reflects the reflection habit's check-in (days).
        expect(
          find.bySemanticsLabel(
            'Habit Streak, 1 day. Best 1 day. 2 active habits.',
          ),
          findsOneWidget,
        );
        expect(find.text('HABIT STREAK'), findsOneWidget);
        expect(find.text('1 day'), findsOneWidget);
        expect(find.text('Best 1 day'), findsOneWidget);
        expect(find.text('Daily · 0 day streak'), findsOneWidget);
        expect(find.text('Reflection habit · 1 day streak'), findsOneWidget);
        expect(
          find.bySemanticsLabel(
            'Evening Pages, Reflection habit · 1 day streak, status Active. '
            'Double tap to open habit details.',
          ),
          findsOneWidget,
        );

        // Reflection Streak updates independently from the activity date
        // (weeks), never blended with the habit counter.
        expect(
          find.bySemanticsLabel(
            'Reflection Streak, 1 week. MON–SUN. This week counted. '
            'One writing each Mon–Sun week keeps it going. No shields.',
          ),
          findsOneWidget,
        );
        expect(find.text('REFLECTION STREAK'), findsOneWidget);
        expect(find.text('1 week'), findsOneWidget);
        expect(find.text('This week counted'), findsOneWidget);
        expect(find.text('Habit Streak, 1 day.'), findsNothing);
        final combinedText = tester
            .widgetList<Text>(find.byType(Text))
            .map((widget) => widget.data ?? '')
            .join('\n');
        expect(
          RegExp(
            r'\b(total|overall|composite|score|blended)\b',
            caseSensitive: false,
          ).hasMatch(combinedText),
          isFalse,
        );
      },
    );
  });
}
