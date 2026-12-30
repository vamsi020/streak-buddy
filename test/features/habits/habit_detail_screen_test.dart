import 'dart:async';
import 'dart:io';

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
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/habits/presentation/habit_detail_screen.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';

void main() {
  group('HabitDetailScreen', () {
    late final String bundledCatalogJson;
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late InMemoryPulseKeyStore pulseKeyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;

    setUpAll(() {
      bundledCatalogJson = File('assets/pulse/catalog.json').readAsStringSync();
    });

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      pulseKeyStore = InMemoryPulseKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 26));
      catalogRepo = PulseCatalogRepository(
        database: db,
        assetLoader: (_) async => bundledCatalogJson,
      );
      final identityService = IdentityService(
        database: db,
        keyStore: keyStore,
        clock: clock,
      );
      await identityService.ensureIdentity();
      await identityService.acknowledgeDeviceLossDisclosure();
    });

    tearDown(() async {
      await db.close();
    });

    Future<ProviderContainer> pumpApp(WidgetTester tester) async {
      tester.view.physicalSize = const Size(430, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            secureKeyStoreProvider.overrideWithValue(keyStore),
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
      );
      await tester.pumpAndSettle();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    Future<void> openDetail(
      WidgetTester tester,
      ProviderContainer container,
      String habitId,
    ) async {
      unawaited(container.read(appRouterProvider).push('/habits/$habitId'));
      await tester.pumpAndSettle();
    }

    Finder detailText(String text) => find.descendant(
      of: find.byType(HabitDetailScreen),
      matching: find.text(text),
    );

    Future<Habit> createDailyHabit(ProviderContainer container) {
      return container
          .read(habitRepositoryProvider)
          .createHabit(
            const CreateHabitInput(
              title: 'Morning Run',
              iconKey: 'run',
              colorKey: 'ember',
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
    }

    Future<Habit> createReflectionHabit(ProviderContainer container) {
      return container
          .read(habitRepositoryProvider)
          .createHabit(
            const CreateHabitInput(
              title: 'Evening Pages',
              iconKey: 'journal',
              colorKey: 'ocean',
              habitKind: HabitKind.reflection,
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
    }

    testWidgets(
      'toggles check-in, edits/updates note, shows reverse-chronological '
      'history, and undoes check-in',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createDailyHabit(container);
        await openDetail(tester, container, habit.id);

        expect(detailText('Current Streak'), findsOneWidget);
        expect(detailText('0 days'), findsNWidgets(2));
        expect(detailText('Check in for today'), findsOneWidget);

        await tester.tap(detailText('Check in for today'));
        await tester.pumpAndSettle();
        expect(detailText('1 day'), findsNWidgets(2));
        expect(detailText('Active'), findsWidgets);
        expect(detailText('Checked in today — Undo'), findsOneWidget);
        expect(detailText('Sat, Dec 26, 2026'), findsOneWidget);

        // Add note from detail.
        await tester.tap(detailText('Add note'));
        await tester.pumpAndSettle();
        expect(find.text("Today's note"), findsOneWidget);
        await tester.enterText(find.byType(TextFormField), 'Detail reflection');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();

        expect(detailText('Detail reflection'), findsNWidgets(2));
        var rows = await (db.select(
          db.checkIns,
        )..where((c) => c.habitId.equals(habit.id))).get();
        expect(rows.single.note, 'Detail reflection');

        // Edit existing note.
        await tester.tap(detailText('Edit note'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextFormField),
          'Updated reflection',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();
        expect(detailText('Updated reflection'), findsNWidgets(2));

        rows = await (db.select(
          db.checkIns,
        )..where((c) => c.habitId.equals(habit.id))).get();
        expect(rows.single.note, 'Updated reflection');

        // Undo today's check-in from detail.
        await tester.tap(detailText('Checked in today — Undo'));
        await tester.pumpAndSettle();
        expect(detailText('0 days'), findsNWidgets(2));
        expect(detailText('Check in for today'), findsOneWidget);
        expect(detailText('Detail reflection'), findsNothing);
        expect(detailText('Updated reflection'), findsNothing);

        rows = await (db.select(
          db.checkIns,
        )..where((c) => c.habitId.equals(habit.id))).get();
        expect(rows.single.deletedAt, isNotNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'archiving from detail renders archived banner without StateError and '
      'restore from archived detail returns to active habit',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createDailyHabit(container);
        await openDetail(tester, container, habit.id);

        await tester.tap(find.byTooltip('Edit habit'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Archive Habit'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Archive Habit'));
        await tester.pumpAndSettle();

        // Back on detail in archived state; no stale-pause StateError.
        expect(detailText('This habit is archived'), findsOneWidget);
        expect(detailText('Restore Habit'), findsOneWidget);
        expect(detailText("Couldn't load habit"), findsNothing);
        expect(detailText('Retry'), findsNothing);
        expect(
          (await container.read(habitRepositoryProvider).getHabitById(habit.id))
              ?.isArchived,
          isTrue,
        );

        await tester.tap(detailText('Restore Habit'));
        await tester.pumpAndSettle();

        expect(detailText('This habit is archived'), findsNothing);
        expect(detailText('Restore Habit'), findsNothing);
        expect(detailText("Today's check-in"), findsOneWidget);
        expect(detailText('Check in for today'), findsOneWidget);
        final restored = await container
            .read(habitRepositoryProvider)
            .getHabitById(habit.id);
        expect(restored?.isActive, isTrue);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'refreshes and reconciles on app resume across a day rollover',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createDailyHabit(container);
        final controller = container.read(checkInControllerProvider);
        await controller.checkInToday(habitId: habit.id);
        await openDetail(tester, container, habit.id);
        expect(detailText('1 day'), findsNWidgets(2));
        expect(detailText('Active'), findsWidgets);
        // Check in 2026-12-26, miss 2026-12-27, resume on 2026-12-28.
        clock.advanceDays(2);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(detailText('Protected'), findsOneWidget);
        expect(detailText('Shield used'), findsOneWidget);
        expect(detailText('Protected missed day'), findsOneWidget);
        final persistedShields = await (db.select(
          db.shieldUsages,
        )..where((s) => s.habitId.equals(habit.id))).get();
        expect(persistedShields, hasLength(1));
        expect(persistedShields.single.coveredDate, '2026-12-27');
        final habitRow = await container
            .read(habitRepositoryProvider)
            .getHabitById(habit.id);
        expect(habitRow!.shieldsRemaining, 0);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'archived detail Shield used rows match persisted shield_usages at the '
      'archive boundary',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createDailyHabit(container);
        final controller = container.read(checkInControllerProvider);

        for (var i = 0; i < 4; i++) {
          if (i > 0) clock.advanceDays(1);
          await controller.checkInToday(habitId: habit.id);
        }
        // Day 5 missed; archive on day 6 persists day-5 shield at boundary.
        clock.advanceDays(2);
        await controller.archiveHabit(habitId: habit.id);

        final persisted = await (db.select(
          db.shieldUsages,
        )..where((s) => s.habitId.equals(habit.id))).get();
        expect(persisted, hasLength(1));
        expect(persisted.single.coveredDate, '2026-12-30');
        expect(persisted.single.reason, 'missed_day');

        await openDetail(tester, container, habit.id);
        expect(detailText('This habit is archived'), findsOneWidget);
        expect(detailText('Shield used'), findsOneWidget);
        expect(detailText('Protected missed day'), findsOneWidget);

        final detail = await container.read(
          habitWithStreakProvider(habit.id).future,
        );
        expect(detail, isNotNull);
        expect(detail!.appliedShieldUsages, [
          ShieldUsageRecord(
            coveredDate: LocalDate(2026, 12, 30),
            reason: ShieldUsageReason.missedDay,
          ),
        ]);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'reflection habit detail pending check-in and note action route to the '
      'Pulse editor and record no check-in or activity date',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createReflectionHabit(container);
        await openDetail(tester, container, habit.id);

        expect(detailText("Today's check-in"), findsOneWidget);
        expect(detailText('Write reflection to check in'), findsOneWidget);
        expect(detailText('Check in for today'), findsNothing);
        expect(detailText('Checked in today — Undo'), findsNothing);

        // Pending reflection button uses the approved ocean pen treatment.
        final pendingButton = find.ancestor(
          of: detailText('Write reflection to check in'),
          matching: find.byType(FilledButton),
        );
        expect(pendingButton, findsOneWidget);
        expect(
          find.descendant(
            of: pendingButton,
            matching: find.byIcon(Icons.edit_rounded),
          ),
          findsOneWidget,
        );
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);

        await tester.tap(detailText('Write reflection to check in'));
        await tester.pumpAndSettle();
        expect(find.text('New writing'), findsOneWidget);
        expect(find.text('Only you can ever read this'), findsOneWidget);
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(detailText('Write reflection to check in'), findsOneWidget);

        // The secondary pending note action also routes to the editor rather
        // than opening the direct check-in note sheet.
        expect(detailText('Check in with note'), findsOneWidget);
        await tester.tap(detailText('Check in with note'));
        await tester.pumpAndSettle();
        expect(find.text('New writing'), findsOneWidget);
        expect(find.text("Today's note"), findsNothing);
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(detailText('Write reflection to check in'), findsOneWidget);
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'completed reflection detail supports note editing and undo removes '
      'today check-in only while keeping writing and activity date',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createReflectionHabit(container);
        await container
            .read(pulseWritingRepositoryProvider)
            .createWriting(
              authorId: 'local-user',
              bodyText: 'Today reflection.',
              syncState: PulseSyncState.localOnly,
            );
        await tester.pumpAndSettle();

        await openDetail(tester, container, habit.id);
        expect(detailText('Checked in today — Undo'), findsOneWidget);
        expect(detailText('Write reflection to check in'), findsNothing);
        expect(detailText('Add note'), findsOneWidget);

        // Completed reflection check-ins keep the existing note editing path.
        await tester.tap(detailText('Add note'));
        await tester.pumpAndSettle();
        expect(find.text("Today's note"), findsOneWidget);
        await tester.enterText(
          find.byType(TextFormField),
          'Post-writing reflection note',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();
        var rows = await db.select(db.checkIns).get();
        expect(rows, hasLength(1));
        expect(rows.single.note, 'Post-writing reflection note');
        expect(rows.single.deletedAt, isNull);

        await tester.tap(detailText('Checked in today — Undo'));
        await tester.pumpAndSettle();

        expect(detailText('Write reflection to check in'), findsOneWidget);
        expect(detailText('Checked in today — Undo'), findsNothing);
        expect(detailText('No check-ins yet'), findsOneWidget);
        rows = await db.select(db.checkIns).get();
        expect(rows.single.deletedAt, isNotNull);

        // Writing and reflection activity date remain; only today's check-in
        // was undone.
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(
          (await db.select(db.reflectionActivityDays).get())
              .map((row) => row.activityDate)
              .toList(),
          ['2026-12-26'],
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'standard habit detail direct check-in still checks in without opening '
      'the editor',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createDailyHabit(container);
        await openDetail(tester, container, habit.id);

        expect(detailText('Check in for today'), findsOneWidget);
        expect(detailText('Write reflection to check in'), findsNothing);

        await tester.tap(detailText('Check in for today'));
        await tester.pumpAndSettle();

        expect(find.text('New writing'), findsNothing);
        expect(detailText('Checked in today — Undo'), findsOneWidget);
        final rows = await db.select(db.checkIns).get();
        expect(rows, hasLength(1));
        expect(rows.single.habitId, habit.id);
        expect(rows.single.deletedAt, isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'archived reflection habit detail shows the archived banner without a '
      'reflection check-in control',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createReflectionHabit(container);
        await container.read(habitRepositoryProvider).archiveHabit(habit.id);
        await openDetail(tester, container, habit.id);

        expect(detailText('This habit is archived'), findsOneWidget);
        expect(detailText('Restore Habit'), findsOneWidget);
        expect(detailText('Write reflection to check in'), findsNothing);
        expect(detailText('Check in for today'), findsNothing);
        expect(detailText("Today's check-in"), findsNothing);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
