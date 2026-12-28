import 'dart:async';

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
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/habits/presentation/today_dashboard_screen.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';

void main() {
  group('Profile archived-habit restore', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 26));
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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    testWidgets(
      'restore from Profile ends the pause interval, reconciles immediately, '
      'and future missed days consume shields instead of caching an open pause',
      (tester) async {
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final controller = container.read(checkInControllerProvider);
        final habit = await repo.createHabit(
          const CreateHabitInput(
            title: 'Hydrate',
            iconKey: 'water',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        // Four consecutive check-ins (2026-12-26..29), archive on 2026-12-30.
        for (var i = 0; i < 4; i++) {
          if (i > 0) clock.advanceDays(1);
          await controller.checkInToday(habitId: habit.id);
        }
        clock.advanceDays(1); // 2026-12-30
        await controller.archiveHabit(habitId: habit.id);
        await tester.pumpAndSettle();

        // Elapsed paused interval up to 2027-01-09.
        clock.advanceDays(10);
        final paused = await repo.getPauseRanges(habit.id);
        expect(paused.single.endDate, isNull);

        unawaited(container.read(appRouterProvider).push(AppRoutes.profile));
        await tester.pumpAndSettle();
        final restoreButton = find.text('Restore');
        await tester.ensureVisible(restoreButton);
        await tester.tap(restoreButton);
        await tester.pumpAndSettle();

        expect(find.text("Restored 'Hydrate' to Today"), findsOneWidget);
        final restoredHabit = await repo.getHabitById(habit.id);
        expect(restoredHabit?.isActive, isTrue);
        final closedPause = await repo.getPauseRanges(habit.id);
        expect(closedPause.single.endDate, LocalDate(2027, 1, 9));
        expect(await db.select(db.shieldUsages).get(), isEmpty);

        // Advance two days: 2027-01-10 is missed after the pause ended. If a
        // stale open pause were cached, this day would wrongly be exempt.
        clock.advanceDays(2); // 2027-01-11
        container.read(appRouterProvider).go(AppRoutes.today);
        await tester.pumpAndSettle();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        final shieldRows = await db.select(db.shieldUsages).get();
        expect(shieldRows, hasLength(1));
        expect(shieldRows.single.coveredDate, '2027-01-10');
        expect(shieldRows.single.reason, 'missed_day');
        final reconciledHabit = await repo.getHabitById(habit.id);
        expect(reconciledHabit!.shieldsRemaining, 0);

        expect(
          find.descendant(
            of: find.byType(TodayDashboardScreen),
            matching: find.text('4 days'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(TodayDashboardScreen),
            matching: find.text('Protected'),
          ),
          findsNWidgets(2),
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
