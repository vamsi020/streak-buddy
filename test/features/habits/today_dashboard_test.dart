import 'dart:async';
import 'dart:ui' show SemanticsAction;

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
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';

void main() {
  group('TodayDashboardScreen & HabitFormScreen', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 26));

      // Pre-acknowledge onboarding so tests start directly on Today Dashboard.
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
      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            secureKeyStoreProvider.overrideWithValue(keyStore),
            localDateClockProvider.overrideWithValue(clock),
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
      return container;
    }

    testWidgets(
      'empty state shows Create your first habit CTA and archived link when archived habits exist',
      (tester) async {
        final container = await pumpApp(tester);

        // Header "Today" + bottom nav "Today" tab.
        expect(find.text('Today'), findsNWidgets(2));
        expect(find.text('Sat, Dec 26'), findsOneWidget);
        expect(find.text('Start your first streak'), findsOneWidget);
        expect(find.text('Create your first habit'), findsOneWidget);
        expect(find.text('View archived habits'), findsNothing);

        // Create and archive a habit -> archived link appears in empty state.
        final repo = container.read(habitRepositoryProvider);
        final habit = await repo.createHabit(
          const CreateHabitInput(
            title: 'Archived Habit',
            iconKey: 'book',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await repo.archiveHabit(habit.id);
        await tester.pumpAndSettle();

        expect(find.text('Create your first habit'), findsOneWidget);
        expect(find.text('View archived habits'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'renders daily & weekly habit cards with streak counts, status chips, shield pills, weekly progress, and 60-char titles without overflow',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final longTitle =
            'Morning mobility, sunlight exposure, and hydration routine!!';
        expect(longTitle.length, 60);

        await repo.createHabit(
          CreateHabitInput(
            title: longTitle,
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await repo.createHabit(
          const CreateHabitInput(
            title: 'Strength Training',
            iconKey: 'gym',
            colorKey: 'forest',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 4,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(longTitle), findsOneWidget);
        expect(find.text('Strength Training'), findsOneWidget);
        expect(find.text('0 days'), findsOneWidget);
        expect(find.text('0 weeks'), findsOneWidget);
        // 2 habit cards + 1 streak hero card status chip.
        expect(find.text('Start fresh'), findsNWidgets(3));
        expect(find.text('0 / 4 days this week'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'habit card semantics expose Open details action and 2x text has no overflow',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final container = await pumpApp(tester);
        await container
            .read(habitRepositoryProvider)
            .createHabit(
              const CreateHabitInput(
                title: 'Long habit title that remains readable at larger text sizes',
                iconKey: 'run',
                colorKey: 'ember',
                frequencyType: FrequencyType.weekly,
                targetDaysPerWeek: 4,
              ),
            );
        await tester.pumpAndSettle();
        await tester.binding.setSurfaceSize(const Size(390, 844));

        final handle = tester.ensureSemantics();
        final semantics = tester.getSemantics(
          find.text(
            'Long habit title that remains readable at larger text sizes',
          ),
        );
        expect(
          semantics.getSemanticsData().hasAction(SemanticsAction.tap),
          isTrue,
        );
        await tester.tap(
          find.text(
            'Long habit title that remains readable at larger text sizes',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('History'), findsOneWidget);
        handle.dispose();

        await tester.binding.setSurfaceSize(null);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'dashboard remains overflow-free with 2x text scale and long titles',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await pumpApp(tester);
        final repo = ProviderScope.containerOf(
          tester.element(find.byType(MaterialApp)),
        ).read(habitRepositoryProvider);
        await repo.createHabit(
          const CreateHabitInput(
            title: 'Morning mobility sunlight hydration and recovery routine',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 4,
          ),
        );
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: ProviderScope(
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                secureKeyStoreProvider.overrideWithValue(keyStore),
                localDateClockProvider.overrideWithValue(clock),
              ],
              child: const StreakBuddyApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'one-tap check-in toggles state immediately, increments streak to 1, and supports Add note and Undo',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final habit = await repo.createHabit(
          const CreateHabitInput(
            title: 'Morning Run',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 days'), findsOneWidget);
        // 1 habit card + 1 streak hero card status chip.
        expect(find.text('Start fresh'), findsNWidgets(2));

        // Tap one-tap check-in button.
        final checkInButton = find.byTooltip('Check in Morning Run for today');
        expect(checkInButton, findsOneWidget);
        await tester.tap(checkInButton);
        await tester.pumpAndSettle();

        expect(find.text('1 day'), findsOneWidget);
        // 1 habit card + 1 streak hero card status chip.
        expect(find.text('Active'), findsNWidgets(2));
        expect(find.text('Checked in: Morning Run'), findsOneWidget);
        expect(find.text('Add note'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);

        // Tap Add note -> enter a note -> Save note.
        await tester.tap(find.text('Add note'));
        await tester.pumpAndSettle();
        expect(find.text("Today's note"), findsOneWidget);

        await tester.enterText(
          find.byType(TextFormField),
          'Felt strong on the 5k loop',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();

        final checkInRows = await (db.select(
          db.checkIns,
        )..where((c) => c.habitId.equals(habit.id))).get();
        expect(checkInRows.single.note, 'Felt strong on the 5k loop');

        // Tap check-in button again to undo today's check-in.
        await tester.tap(
          find.byTooltip("Undo today's check-in for Morning Run"),
        );
        await tester.pumpAndSettle();

        expect(find.text('0 days'), findsOneWidget);
        // 1 habit card + 1 streak hero card status chip.
        expect(find.text('Start fresh'), findsNWidgets(2));

        // Re-check-in and test Undo via SnackBar action.
        await tester.tap(find.byTooltip('Check in Morning Run for today'));
        await tester.pumpAndSettle();
        expect(find.text('1 day'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(find.text('0 days'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'Create Habit form validates empty/over-length title inline, displays derived rest-day helper for Weekly, and creates habit',
      (tester) async {
        await pumpApp(tester);

        // Navigate to Create Habit from empty-state CTA.
        await tester.tap(find.text('Create your first habit'));
        await tester.pumpAndSettle();
        expect(find.text('New Habit'), findsOneWidget);

        // Submit empty title -> inline validation error and 0 rows created.
        await tester.tap(find.text('Create Habit'));
        await tester.pumpAndSettle();
        expect(find.text('Habit title is required.'), findsOneWidget);
        expect(await db.select(db.habits).get(), isEmpty);

        // Enter 61-char title -> inline validation error and 0 rows created.
        final titleField = find.widgetWithText(TextFormField, 'Title');
        await tester.enterText(titleField, 'A' * 61);
        await tester.pumpAndSettle();
        expect(find.text('61/60'), findsOneWidget);

        await tester.tap(find.text('Create Habit'));
        await tester.pumpAndSettle();
        expect(
          find.text('Habit title must be at most 60 characters.'),
          findsOneWidget,
        );
        expect(await db.select(db.habits).get(), isEmpty);

        // Enter valid title and switch to Weekly.
        await tester.enterText(titleField, 'Evening Reading');
        await tester.pumpAndSettle();
        expect(find.text('15/60'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Weekly'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Weekly'));
        await tester.pumpAndSettle();

        // Default weekly target is 4 -> 3 rest days built in.
        expect(
          find.text('4 days/week — 3 rest days built in'),
          findsOneWidget,
        );

        // Select 6 days -> singular "1 rest day built in".
        await tester.ensureVisible(find.text('6'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('6'));
        await tester.pumpAndSettle();
        expect(
          find.text('6 days/week — 1 rest day built in'),
          findsOneWidget,
        );

        // Select 1 day -> singular "1 day/week — 6 rest days built in".
        await tester.ensureVisible(find.text('1'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('1'));
        await tester.pumpAndSettle();
        expect(
          find.text('1 day/week — 6 rest days built in'),
          findsOneWidget,
        );

        // Select 5 days and create habit.
        await tester.ensureVisible(find.text('5'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('5'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Habit'));
        await tester.pumpAndSettle();

        // Header "Today" + bottom nav "Today" tab.
        expect(find.text('Today'), findsNWidgets(2));
        expect(find.text('Evening Reading'), findsOneWidget);
        expect(find.text('0 / 5 days this week'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'Edit mode supports Archive and Delete with confirmation dialog',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final router = container.read(appRouterProvider);

        final habitToArchive = await repo.createHabit(
          const CreateHabitInput(
            title: 'Habit To Archive',
            iconKey: 'book',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final habitToDelete = await repo.createHabit(
          const CreateHabitInput(
            title: 'Habit To Delete',
            iconKey: 'code',
            colorKey: 'violet',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await tester.pumpAndSettle();

        // Navigate to Edit mode for habitToArchive and tap Archive Habit.
        unawaited(router.push('/habits/${habitToArchive.id}/edit'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Archive Habit'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Archive Habit'));
        await tester.pumpAndSettle();

        expect(find.text('Habit To Archive'), findsNothing);
        final archivedRow = await repo.getHabitById(habitToArchive.id);
        expect(archivedRow?.isArchived, isTrue);

        // Navigate to Edit mode for habitToDelete and test Delete confirmation.
        unawaited(router.push('/habits/${habitToDelete.id}/edit'));
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Delete Habit'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Delete Habit'));
        await tester.pumpAndSettle();

        // Confirmation dialog appears.
        expect(find.text("Delete 'Habit To Delete'?"), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(await repo.getHabitById(habitToDelete.id), isNotNull);

        // Confirm delete.
        await tester.tap(find.text('Delete Habit'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect(await repo.getHabitById(habitToDelete.id), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'archive snackbar Undo survives the form pop and restores the habit',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final router = container.read(appRouterProvider);
        final habit = await repo.createHabit(
          const CreateHabitInput(
            title: 'Undoable Habit',
            iconKey: 'book',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await tester.pumpAndSettle();

        unawaited(router.push('/habits/${habit.id}/edit'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Archive Habit'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Archive Habit'));
        await tester.pumpAndSettle();

        // Form popped back to Today before Undo is tapped.
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        expect((await repo.getHabitById(habit.id))?.isArchived, isTrue);
        expect(find.text('Habit archived'), findsOneWidget);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        final restored = await repo.getHabitById(habit.id);
        expect(restored, isNotNull);
        expect(restored!.isArchived, isFalse);
        expect(restored.isActive, isTrue);
        expect(find.text("Restored 'Undoable Habit'"), findsOneWidget);
        expect(find.text('Undoable Habit'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
