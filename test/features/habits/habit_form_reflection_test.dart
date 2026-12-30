import 'dart:async';
import 'dart:ui' show SemanticsAction, Tristate;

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
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';

void main() {
  group('HabitFormScreen habit type (Spec 006 R6)', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 30));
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

    Future<ProviderContainer> pumpApp(
      WidgetTester tester, {
      double textScale = 1.0,
      ThemeMode themeMode = ThemeMode.light,
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      late ProviderContainer container;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: ProviderScope(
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

    testWidgets(
      'create mode shows HABIT TYPE first, default Standard, exact copy, privacy card on Reflection, and persists kind',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester);

        await tester.tap(find.text('Create your first habit'));
        await tester.pumpAndSettle();
        expect(find.text('New Habit'), findsOneWidget);

        // HABIT TYPE is the first section, before Title.
        expect(find.text('HABIT TYPE'), findsOneWidget);
        expect(find.text('HABIT TITLE'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('HABIT TYPE')).dy,
          lessThan(tester.getTopLeft(find.text('HABIT TITLE')).dy),
        );

        // Exact option copy and immutable helper.
        expect(find.text('Standard'), findsOneWidget);
        expect(find.text('Reflection'), findsOneWidget);
        expect(find.text('One-tap check-in on Today.'), findsOneWidget);
        expect(
          find.text(
            'Check-ins open the private Pulse editor. Completing a writing '
            'checks in today.',
          ),
          findsOneWidget,
        );
        expect(
          find.text("Habit type can't be changed after creation."),
          findsOneWidget,
        );

        const standardLabel = 'Standard habit type. One-tap check-in on Today.';
        const reflectionLabel =
            'Reflection habit type. Check-ins open the private Pulse editor. '
            'Completing a writing checks in today.';
        expect(find.bySemanticsLabel('Habit type'), findsOneWidget);
        expect(find.bySemanticsLabel(standardLabel), findsOneWidget);
        expect(find.bySemanticsLabel(reflectionLabel), findsOneWidget);

        final standardData = tester
            .getSemantics(find.bySemanticsLabel(standardLabel))
            .getSemanticsData();
        final reflectionData = tester
            .getSemantics(find.bySemanticsLabel(reflectionLabel))
            .getSemanticsData();
        expect(standardData.flagsCollection.isSelected, Tristate.isTrue);
        expect(reflectionData.flagsCollection.isSelected, Tristate.isFalse);
        expect(standardData.flagsCollection.isButton, isTrue);

        // Both option cards meet the 48dp touch target minimum.
        expect(
          tester.getSize(find.bySemanticsLabel(standardLabel)).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.bySemanticsLabel(reflectionLabel)).height,
          greaterThanOrEqualTo(48),
        );

        expect(find.text('Private by design'), findsNothing);

        await tester.tap(find.bySemanticsLabel(reflectionLabel));
        await tester.pumpAndSettle();

        final reflectionDataAfter = tester
            .getSemantics(find.bySemanticsLabel(reflectionLabel))
            .getSemanticsData();
        final standardDataAfter = tester
            .getSemantics(find.bySemanticsLabel(standardLabel))
            .getSemanticsData();
        expect(reflectionDataAfter.flagsCollection.isSelected, Tristate.isTrue);
        expect(standardDataAfter.flagsCollection.isSelected, Tristate.isFalse);

        expect(find.text('Private by design'), findsOneWidget);
        expect(
          find.text(
            'Reflection writings are encrypted on-device. Only you can ever '
            'read them.',
          ),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel(
            'Private by design. Reflection writings are encrypted on-device. '
            'Only you can ever read them.',
          ),
          findsOneWidget,
        );

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Title'),
          'Evening Reflection',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Create Habit'));
        await tester.pumpAndSettle();

        expect(find.text('Evening Reflection'), findsOneWidget);
        final rows = await db.select(db.habits).get();
        expect(rows, hasLength(1));
        expect(rows.single.habitKind, HabitKind.reflection.wireValue);
        expect(rows.single.title, 'Evening Reflection');
        semantics.dispose();
      },
    );

    testWidgets('creating with default Standard persists standard', (
      tester,
    ) async {
      await pumpApp(tester);

      await tester.tap(find.text('Create your first habit'));
      await tester.pumpAndSettle();

      // Privacy card stays hidden for Standard.
      expect(find.text('Private by design'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Morning Run',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create Habit'));
      await tester.pumpAndSettle();

      final rows = await db.select(db.habits).get();
      expect(rows, hasLength(1));
      expect(rows.single.habitKind, HabitKind.standard.wireValue);
    });

    testWidgets(
      'edit mode renders read-only Locked type card, immutable helper, and Reflection guidance card; Save preserves kind',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final reflection = await repo.createHabit(
          const CreateHabitInput(
            title: 'Morning Pages',
            iconKey: 'journal',
            colorKey: 'violet',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await tester.pumpAndSettle();

        unawaited(
          container
              .read(appRouterProvider)
              .push('/habits/${reflection.id}/edit'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);

        // Locked type card + helper + exact subtitle copy.
        expect(find.text('HABIT TYPE'), findsOneWidget);
        expect(find.text('Reflection'), findsOneWidget);
        expect(find.text('Locked'), findsOneWidget);
        expect(
          find.text(
            'Check-ins open the private Pulse editor. Completing a writing '
            'checks in today.',
          ),
          findsOneWidget,
        );
        expect(
          find.text("Habit type can't be changed after creation."),
          findsOneWidget,
        );

        // Immutable guidance card for Reflection habits.
        expect(find.text('Check-ins happen when you write'), findsOneWidget);
        expect(
          find.text(
            'Creating or extending a writing checks in today. Deleting a '
            'writing keeps the check-in.',
          ),
          findsOneWidget,
        );

        const lockedLabel =
            'Habit type: Reflection. Locked. Check-ins open the private Pulse '
            'editor. Completing a writing checks in today. Habit type can\'t '
            'be changed after creation.';
        expect(find.bySemanticsLabel(lockedLabel), findsOneWidget);
        final lockedData = tester
            .getSemantics(find.bySemanticsLabel(lockedLabel))
            .getSemanticsData();
        expect(lockedData.flagsCollection.isButton, isFalse);
        expect(lockedData.hasAction(SemanticsAction.tap), isFalse);

        // No editable type option controls exist in edit mode.
        expect(
          find.bySemanticsLabel(
            'Reflection habit type. Check-ins open the private Pulse editor. '
            'Completing a writing checks in today.',
          ),
          findsNothing,
        );
        expect(
          find.bySemanticsLabel(
            'Standard habit type. One-tap check-in on Today.',
          ),
          findsNothing,
        );

        // Tapping the locked type card cannot change kind.
        await tester.tap(find.text('Locked'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Title'),
          'Evening Pages',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save Changes'));
        await tester.pumpAndSettle();

        final updated = await repo.getHabitById(reflection.id);
        expect(updated, isNotNull);
        expect(updated!.title, 'Evening Pages');
        expect(updated.habitKind, HabitKind.reflection);
        semantics.dispose();
      },
    );

    testWidgets(
      'edit mode Standard locked card shows Standard copy and no guidance card',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final standard = await repo.createHabit(
          const CreateHabitInput(
            title: 'Morning Run',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await tester.pumpAndSettle();

        unawaited(
          container.read(appRouterProvider).push('/habits/${standard.id}/edit'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Standard'), findsOneWidget);
        expect(find.text('Locked'), findsOneWidget);
        expect(find.text('One-tap check-in on Today.'), findsOneWidget);
        expect(find.text('Check-ins happen when you write'), findsNothing);
        const lockedLabel =
            'Habit type: Standard. Locked. One-tap check-in on Today. '
            "Habit type can't be changed after creation.";
        expect(find.bySemanticsLabel(lockedLabel), findsOneWidget);
        semantics.dispose();
      },
    );

    testWidgets(
      'changing type marks form dirty and shows existing discard dialog',
      (tester) async {
        await pumpApp(tester);
        await tester.tap(find.text('Create your first habit'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Reflection'));
        await tester.pumpAndSettle();

        await tester.pageBack();
        await tester.pumpAndSettle();

        expect(find.text('Discard changes?'), findsOneWidget);
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();
        expect(find.text('New Habit'), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.text('Start your first streak'), findsOneWidget);
      },
    );

    testWidgets(
      'validation still blocks empty title with a Reflection habit selected',
      (tester) async {
        await pumpApp(tester);
        await tester.tap(find.text('Create your first habit'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Reflection'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Create Habit'));
        await tester.pumpAndSettle();
        expect(find.text('Habit title is required.'), findsOneWidget);
        expect(await db.select(db.habits).get(), isEmpty);
      },
    );

    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('type selector and locked edit card render unclipped at 2.0x '
          '(${mode.name})', (tester) async {
        final container = await pumpApp(
          tester,
          textScale: 2.0,
          themeMode: mode,
        );
        final repo = container.read(habitRepositoryProvider);
        final reflection = await repo.createHabit(
          const CreateHabitInput(
            title: 'Long reflection habit title that wraps safely at 2x',
            iconKey: 'journal',
            colorKey: 'violet',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        await tester.pumpAndSettle();

        final router = container.read(appRouterProvider);
        unawaited(router.push(AppRoutes.newHabit));
        await tester.pumpAndSettle();
        expect(find.text('HABIT TYPE'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.scrollUntilVisible(
          find.text('Reflection'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Reflection'));
        await tester.pumpAndSettle();
        expect(find.text('Private by design'), findsOneWidget);
        expect(tester.takeException(), isNull);

        unawaited(router.push('/habits/${reflection.id}/edit'));
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);
        expect(find.text('Locked'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('Archive Habit'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });
}
