import 'dart:async';
import 'dart:io';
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
import 'package:streak_buddy/core/theme/widgets/sb_primitives.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/badges/data/badge_repository.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_habit_card.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_reflection_habit_card.dart';
import 'package:streak_buddy/features/habits/presentation/widgets/sb_ritual_entry_pill.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';

final class _UndoFailingCheckInController implements CheckInController {
  final CheckInController _delegate;

  _UndoFailingCheckInController(this._delegate);

  @override
  Future<CheckInOutcome> checkInToday({required String habitId, String? note}) {
    return _delegate.checkInToday(habitId: habitId, note: note);
  }

  @override
  Future<ReconcileResult> reconcileAllHabits() =>
      _delegate.reconcileAllHabits();

  @override
  Future<ReconcileResult> archiveHabit({required String habitId}) =>
      _delegate.archiveHabit(habitId: habitId);

  @override
  Future<ReconcileResult> unarchiveHabit({required String habitId}) =>
      _delegate.unarchiveHabit(habitId: habitId);

  @override
  Future<CheckIn> updateTodayNote({required String habitId, String? note}) =>
      _delegate.updateTodayNote(habitId: habitId, note: note);

  @override
  Future<void> undoCheckInToday({required String habitId}) async {
    throw StateError('Injected undo failure');
  }
}

final class _FailingCheckInController implements CheckInController {
  final List<String> attemptedHabitIds = <String>[];

  @override
  Future<CheckInOutcome> checkInToday({
    required String habitId,
    String? note,
  }) async {
    attemptedHabitIds.add(habitId);
    throw StateError('Injected check-in failure');
  }

  @override
  Future<ReconcileResult> reconcileAllHabits() async {
    return const ReconcileResult(
      evaluationsByHabitId: <String, Never>{},
      newlyPersistedShieldsByHabitId: <String, Never>{},
      newlyUnlockedBadges: <Never>[],
    );
  }

  @override
  Future<ReconcileResult> archiveHabit({required String habitId}) {
    throw UnimplementedError();
  }

  @override
  Future<ReconcileResult> unarchiveHabit({required String habitId}) {
    throw UnimplementedError();
  }

  @override
  Future<CheckIn> updateTodayNote({required String habitId, String? note}) {
    throw UnimplementedError();
  }

  @override
  Future<void> undoCheckInToday({required String habitId}) async {
    throw StateError('Injected undo failure');
  }
}

void main() {
  group('Today reflection habit & editor check-in (Spec 006 R6)', () {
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
      bool acknowledge = true,
      double textScale = 1.0,
      Size size = const Size(390, 844),
      ThemeMode themeMode = ThemeMode.light,
      CheckInController? checkInControllerOverride,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      if (acknowledge) {
        final identityService = IdentityService(
          database: db,
          keyStore: identityKeyStore,
          clock: clock,
        );
        await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();
      }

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
              if (checkInControllerOverride != null)
                checkInControllerProvider.overrideWithValue(
                  checkInControllerOverride,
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

    Future<Habit> createReflectionHabit(
      ProviderContainer container, {
      String title = 'Morning Pages',
    }) {
      return container
          .read(habitRepositoryProvider)
          .createHabit(
            CreateHabitInput(
              title: title,
              iconKey: 'journal',
              colorKey: 'violet',
              habitKind: HabitKind.reflection,
              frequencyType: FrequencyType.daily,
              targetDaysPerWeek: 7,
            ),
          );
    }

    testWidgets(
      'reflection habit renders reflection card with pen control; pen opens /pulse/write without check-in or activity',
      (tester) async {
        final semantics = tester.ensureSemantics();
        final container = await pumpApp(tester);
        await createReflectionHabit(container);
        await tester.pumpAndSettle();

        expect(find.byType(SbReflectionHabitCard), findsOneWidget);
        expect(find.byType(SbHabitCard), findsNothing);
        expect(find.text('Morning Pages'), findsOneWidget);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);
        expect(find.text('0 day streak'), findsOneWidget);
        expect(find.byType(SbShieldPill), findsAtLeastNWidgets(1));

        final penButton = find.byTooltip(
          'Write a reflection to check in Morning Pages',
        );
        expect(penButton, findsOneWidget);
        final penSize = tester.getSize(penButton);
        expect(penSize.width, greaterThanOrEqualTo(48));
        expect(penSize.height, greaterThanOrEqualTo(48));

        final penSemantics = tester
            .getSemantics(
              find.bySemanticsLabel(
                'Write a reflection to check in Morning Pages',
              ),
            )
            .getSemanticsData();
        expect(penSemantics.flagsCollection.isButton, isTrue);
        expect(penSemantics.flagsCollection.isToggled, Tristate.isFalse);
        expect(penSemantics.hasAction(SemanticsAction.tap), isTrue);

        final cardBody = find.bySemanticsLabel(
          RegExp(r'Morning Pages, reflection habit'),
        );
        expect(cardBody, findsOneWidget);
        final cardRect = tester.getRect(cardBody);
        final penRect = tester.getRect(penButton);
        expect(penRect.left - cardRect.right, greaterThanOrEqualTo(12));

        expect(find.text('Reflection · Checked in today'), findsNothing);

        // Card body opens habit detail.
        await tester.tap(find.text('Morning Pages'));
        await tester.pumpAndSettle();
        expect(find.text('History'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Reflection · Write to check in'), findsOneWidget);

        await tester.tap(penButton);
        await tester.pumpAndSettle();

        expect(find.text('New writing'), findsOneWidget);
        expect(find.text('Only you can ever read this'), findsOneWidget);

        // Opening the editor recorded neither a check-in nor an activity date.
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Reflection · Write to check in'), findsOneWidget);
        expect(await db.select(db.checkIns).get(), isEmpty);
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);
        semantics.dispose();
      },
    );

    testWidgets(
      'saving a writing checks in every active reflection habit, shows combined confirmation + Undo, and Undo removes only today check-in',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createReflectionHabit(container);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byTooltip('Write a reflection to check in Morning Pages'),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          'Today I felt steady and clear.',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        // Returned to Today with the combined confirmation and Undo.
        expect(find.text('Reflection saved · Checked in'), findsOneWidget);
        expect(find.text('Undo'), findsOneWidget);
        expect(find.text('Reflection · Checked in today'), findsOneWidget);
        expect(find.text('1 day streak'), findsOneWidget);

        final checkIns = await db.select(db.checkIns).get();
        expect(checkIns, hasLength(1));
        expect(checkIns.single.habitId, habit.id);
        expect(checkIns.single.localDate, '2026-12-30');
        expect(checkIns.single.deletedAt, isNull);
        final activityRows = await db.select(db.reflectionActivityDays).get();
        expect(activityRows.map((r) => r.activityDate), ['2026-12-30']);
        final writings = await db.select(db.pulseWritings).get();
        expect(writings, hasLength(1));

        // The checked control exposes toggled-on undo semantics.
        final checkedButton = find.byTooltip(
          "Undo today's check-in for Morning Pages",
        );
        expect(checkedButton, findsOneWidget);
        final checkedSemantics = tester
            .getSemantics(
              find.bySemanticsLabel("Undo today's check-in for Morning Pages"),
            )
            .getSemanticsData();
        expect(checkedSemantics.flagsCollection.isToggled, Tristate.isTrue);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(find.text("Undid today's check-in"), findsOneWidget);
        final undoneRows = await db.select(db.checkIns).get();
        expect(undoneRows.single.deletedAt, isNotNull);
        // Writing and activity date remain; reflection streak stays intact.
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(
          (await db.select(db.reflectionActivityDays).get())
              .map((r) => r.activityDate)
              .toList(),
          ['2026-12-30'],
        );
        expect(find.text('Reflection · Write to check in'), findsOneWidget);
        final streak = ReflectionStreakEngine.evaluate(
          activityDates: [LocalDate(2026, 12, 30)],
          todayLocalDate: LocalDate(2026, 12, 30),
        );
        expect(streak.currentStreakWeeks, 1);
        expect(streak.hasActivityThisWeek, isTrue);
      },
    );

    testWidgets(
      'tapping the checked reflection control undoes today check-in only while keeping writing and activity',
      (tester) async {
        final container = await pumpApp(tester);
        await createReflectionHabit(container);
        await tester.pumpAndSettle();

        // Create a writing through the UI (checks in today).
        await tester.tap(
          find.byTooltip('Write a reflection to check in Morning Pages'),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'First reflection.');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.text('Reflection · Checked in today'), findsOneWidget);

        await tester.tap(
          find.byTooltip("Undo today's check-in for Morning Pages"),
        );
        await tester.pumpAndSettle();

        expect(find.text("Undid today's check-in"), findsOneWidget);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);
        final checkIns = await db.select(db.checkIns).get();
        expect(checkIns.single.deletedAt, isNotNull);
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(
          (await db.select(db.reflectionActivityDays).get())
              .map((r) => r.activityDate)
              .toList(),
          ['2026-12-30'],
        );
      },
    );

    testWidgets(
      'extending an existing writing re-runs the idempotent check-in and shows the combined confirmation',
      (tester) async {
        final container = await pumpApp(tester);
        final habit = await createReflectionHabit(container);
        await tester.pumpAndSettle();

        final writingRepo = container.read(pulseWritingRepositoryProvider);
        final created = await writingRepo.createWriting(
          authorId: 'local-user',
          bodyText: 'Initial reflection.',
          syncState: PulseSyncState.localOnly,
        );
        // Undo today's check-in while keeping the writing and activity date,
        // then extend the writing to verify the hook re-runs.
        await container
            .read(checkInControllerProvider)
            .undoCheckInToday(habitId: habit.id);
        await tester.pumpAndSettle();
        expect(
          (await db.select(db.checkIns).get()).single.deletedAt,
          isNotNull,
        );

        unawaited(
          container
              .read(appRouterProvider)
              .push('/pulse/writings/${created.metadata.id}'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edit writing'), findsOneWidget);

        await tester.enterText(
          find.byType(TextField),
          'Initial reflection. Extended today.',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
        await tester.pumpAndSettle();

        expect(find.text('Reflection saved · Checked in'), findsOneWidget);
        expect(find.text('Reflection · Checked in today'), findsOneWidget);
        final checkIn = (await db.select(db.checkIns).get()).single;
        expect(checkIn.deletedAt, isNull);
        expect((await db.select(db.reflectionActivityDays).get()).length, 1);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(
          (await db.select(db.checkIns).get()).single.deletedAt,
          isNotNull,
        );
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect((await db.select(db.reflectionActivityDays).get()).length, 1);
      },
    );

    testWidgets(
      'check-in hook failure still saves the writing and activity date but shows Saved privately and leaves habit unchecked',
      (tester) async {
        final failingController = _FailingCheckInController();
        final container = await pumpApp(
          tester,
          checkInControllerOverride: failingController,
        );
        final habit = await createReflectionHabit(container);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byTooltip('Write a reflection to check in Morning Pages'),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byType(TextField),
          'Saved even if the hook fails.',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.text('Saved privately'), findsOneWidget);
        expect(find.text('Reflection saved · Checked in'), findsNothing);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);

        expect(failingController.attemptedHabitIds, [habit.id]);
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(
          (await db.select(db.reflectionActivityDays).get())
              .map((r) => r.activityDate)
              .toList(),
          ['2026-12-30'],
        );
        expect(await db.select(db.checkIns).get(), isEmpty);
      },
    );

    testWidgets(
      'Undo failure shows calm error snackbar and keeps the check-in intact',
      (tester) async {
        final delegate = CheckInController(
          database: db,
          clock: clock,
          checkInRepository: CheckInRepository(database: db, clock: clock),
          badgeRepository: BadgeRepository(database: db, clock: clock),
          habitRepository: HabitRepository(database: db, clock: clock),
        );
        final wrapper = _UndoFailingCheckInController(delegate);
        final container = await pumpApp(
          tester,
          checkInControllerOverride: wrapper,
        );
        await createReflectionHabit(container);
        await tester.pumpAndSettle();

        await tester.tap(
          find.byTooltip('Write a reflection to check in Morning Pages'),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Writing saved.');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();

        expect(find.text('Reflection saved · Checked in'), findsOneWidget);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(find.text('Could not undo this check-in'), findsOneWidget);
        final checkIn = (await db.select(db.checkIns).get()).single;
        expect(checkIn.deletedAt, isNull);
        expect(await db.select(db.pulseWritings).get(), hasLength(1));
        expect(await db.select(db.reflectionActivityDays).get(), hasLength(1));
        expect(find.text('Reflection · Checked in today'), findsOneWidget);
      },
    );

    testWidgets(
      'standard habit cards keep direct one-tap check-in alongside a reflection habit',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        await repo.createHabit(
          const CreateHabitInput(
            title: 'Morning Run',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final reflection = await createReflectionHabit(container);
        await tester.pumpAndSettle();

        expect(find.byType(SbHabitCard), findsOneWidget);
        expect(find.byType(SbReflectionHabitCard), findsOneWidget);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);

        // The Today `+ Add` link uses the AA-safe Light link token.
        final addHabitButton = tester.widget<TextButton>(
          find.widgetWithText(TextButton, '+ Add'),
        );
        expect(
          addHabitButton.style?.foregroundColor?.resolve(const <WidgetState>{}),
          StreakBuddyColors.light.brandOnPrimaryContainer,
        );

        await tester.scrollUntilVisible(
          find.text('Morning Pages'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Check in Morning Run for today'));
        await tester.pumpAndSettle();

        expect(find.text('Checked in: Morning Run'), findsOneWidget);
        expect(find.text('1 day'), findsOneWidget);
        expect(find.text('Reflection · Write to check in'), findsOneWidget);
        expect(
          container
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .path,
          AppRoutes.today,
        );
        final checkIns = await db.select(db.checkIns).get();
        expect(checkIns, hasLength(1));
        expect(checkIns.single.habitId, isNot(reflection.id));
        expect(await db.select(db.reflectionActivityDays).get(), isEmpty);
      },
    );

    testWidgets(
      'Today header Ritual pill is accessible, >=48dp, navigates to /ritual, and back returns to Today; bottom nav stays 3 tabs',
      (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpApp(tester);

        final ritualPill = find.byType(SbRitualEntryPill);
        expect(ritualPill, findsOneWidget);
        final pillSize = tester.getSize(ritualPill);
        expect(pillSize.width, greaterThanOrEqualTo(48));
        expect(pillSize.height, greaterThanOrEqualTo(48));
        final pillSemantics = tester
            .getSemantics(find.bySemanticsLabel('Ritual home'))
            .getSemanticsData();
        expect(pillSemantics.flagsCollection.isButton, isTrue);
        expect(pillSemantics.hasAction(SemanticsAction.tap), isTrue);

        // Bottom nav remains the three real tabs.
        final nav = find.byType(SbBottomNav);
        expect(nav, findsOneWidget);
        for (final label in const ['Today', 'Badges', 'Profile']) {
          expect(
            find.descendant(of: nav, matching: find.text(label)),
            findsOneWidget,
          );
        }
        expect(
          find.descendant(of: nav, matching: find.text('Ritual')),
          findsNothing,
        );

        await tester.tap(ritualPill);
        await tester.pumpAndSettle();

        expect(
          find.text('Habits and reflections, tracked separately.'),
          findsOneWidget,
        );
        expect(find.text('Weekly reset'), findsOneWidget);

        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('Today'), findsNWidgets(2));
        semantics.dispose();
      },
    );

    testWidgets(
      'Device-Loss Disclosure guard redirects /ritual to /onboarding',
      (tester) async {
        final container = await pumpApp(tester, acknowledge: false);
        unawaited(container.read(appRouterProvider).push(AppRoutes.ritual));
        await tester.pumpAndSettle();
        expect(find.text('Start Tracking Offline'), findsOneWidget);
        expect(
          container
              .read(appRouterProvider)
              .routerDelegate
              .currentConfiguration
              .uri
              .path,
          AppRoutes.onboarding,
        );
      },
    );

    for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'Today reflection card remains unclipped at 2.0x with >=48dp controls '
        '(${mode.name})',
        (tester) async {
          final container = await pumpApp(
            tester,
            textScale: 2.0,
            themeMode: mode,
          );
          final habit = await createReflectionHabit(
            container,
            title: 'Long reflection habit title that wraps cleanly at 2x',
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byType(SbReflectionHabitCard),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          final pen = find.byTooltip(
            'Write a reflection to check in Long reflection habit title that '
            'wraps cleanly at 2x',
          );
          expect(pen, findsOneWidget);
          final size = tester.getSize(pen);
          expect(size.width, greaterThanOrEqualTo(48));
          expect(size.height, greaterThanOrEqualTo(48));

          await container
              .read(checkInControllerProvider)
              .checkInToday(habitId: habit.id);
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.byType(SbReflectionHabitCard),
            250,
            scrollable: find.byType(Scrollable).first,
          );
          expect(tester.takeException(), isNull);
          expect(find.text('Reflection · Checked in today'), findsOneWidget);
          final checked = tester.getSize(
            find.byTooltip(
              "Undo today's check-in for Long reflection habit title that "
              'wraps cleanly at 2x',
            ),
          );
          expect(checked.width, greaterThanOrEqualTo(48));
          expect(checked.height, greaterThanOrEqualTo(48));
        },
      );
    }
  });
}
