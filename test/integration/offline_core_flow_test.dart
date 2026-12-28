import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/services.dart';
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
import 'package:streak_buddy/domain/badges/badge_catalog.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/check_ins/application/check_in_controller.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/account/presentation/cloud_ui_helpers.dart';

void main() {
  group('Offline Core End-to-End Integration Flow', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;
    String? copiedClipboardText;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 1));
      copiedClipboardText = null;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              final args = call.arguments as Map<dynamic, dynamic>?;
              copiedClipboardText = args?['text'] as String?;
            }
            return null;
          });
    });

    tearDown(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      await db.close();
    });

    testWidgets(
      'fresh install -> onboarding -> habit & check-in -> detail -> '
      '7-day streak & shield save -> badges -> profile',
      (tester) async {
        // Use a tall phone viewport so interactive elements stay comfortably
        // visible while still verifying compact mobile layouts.
        tester.view.physicalSize = const Size(430, 932);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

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

        // ------------------------------------------------------------------
        // 1. Fresh install -> /onboarding -> CTA disabled until checked
        // ------------------------------------------------------------------
        expect(find.text('Start Tracking Offline'), findsOneWidget);
        final ctaFinder = find.ancestor(
          of: find.text('Start Tracking Offline'),
          matching: find.byType(FilledButton),
        );
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNull);

        final checkboxFinder = find.byType(CheckboxListTile);
        await tester.ensureVisible(checkboxFinder);
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();

        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNotNull);
        await tester.ensureVisible(ctaFinder);
        await tester.tap(ctaFinder);
        await tester.pumpAndSettle();

        // Lands on Today Dashboard empty state (header + bottom nav "Today").
        expect(find.text('Today'), findsNWidgets(2));
        expect(find.text('Start your first streak'), findsOneWidget);

        // ------------------------------------------------------------------
        // 2. Create daily habit "Morning Run", check in, add note
        // ------------------------------------------------------------------
        await tester.tap(find.text('Create your first habit'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).first,
          'Morning Run',
        );
        await tester.pumpAndSettle();

        final saveHabitButton = find.ancestor(
          of: find.text('Create Habit'),
          matching: find.byType(FilledButton),
        );
        await tester.ensureVisible(saveHabitButton);
        await tester.tap(saveHabitButton);
        await tester.pumpAndSettle();

        expect(find.text('Morning Run'), findsOneWidget);

        // One-tap check-in from Today Dashboard.
        await tester.tap(find.byTooltip('Check in Morning Run for today'));
        await tester.pumpAndSettle();

        expect(find.text('1 day'), findsOneWidget);

        // Add note via snackbar action.
        await tester.tap(find.text('Add note'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField),
          'Easy 5k around the park',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save note'));
        await tester.pumpAndSettle();

        final habits = await db.select(db.habits).get();
        expect(habits, hasLength(1));
        final morningRunId = habits.first.id;

        final badgesAfterFirstCheckIn = await db.select(db.badgeUnlocks).get();
        expect(
          badgesAfterFirstCheckIn.map((b) => b.badgeId),
          contains(BadgeCatalog.firstCheckIn),
        );

        // ------------------------------------------------------------------
        // 3. Navigate to /habits/:id -> verify metrics, note & history row
        // ------------------------------------------------------------------
        await tester.tap(find.text('Morning Run'));
        await tester.pumpAndSettle();

        expect(find.text('Current Streak'), findsOneWidget);
        expect(find.text('Longest Streak'), findsOneWidget);
        expect(find.text('Shields Remaining'), findsOneWidget);
        expect(find.text('Total Check-ins'), findsOneWidget);
        expect(find.text('1 / 3'), findsWidgets);
        // Today's note appears both in the Today card and the History row.
        expect(find.text('Easy 5k around the park'), findsNWidgets(2));
        expect(find.text('History'), findsOneWidget);

        // ------------------------------------------------------------------
        // 4. Advance clock for 7 consecutive days, miss day 8, reconcile day 9
        // ------------------------------------------------------------------
        final controller = container.read(checkInControllerProvider);
        // Day 1 (2026-12-01) is already checked in. Check in days 2..7.
        for (var i = 0; i < 6; i++) {
          clock.advanceDays(1);
          await controller.checkInToday(habitId: morningRunId);
        }
        // Day 8 (2026-12-08) is missed. Advance to day 9 (2026-12-09).
        final day8 = clock.todayLocalDate().addDays(1);
        clock.advanceDays(2);
        final reconcileResult = await controller.reconcileAllHabits();
        final evaluation = reconcileResult.evaluationsByHabitId[morningRunId]!;

        expect(evaluation.snapshot.currentStreak, 7);
        expect(evaluation.snapshot.streakStatus, StreakStatus.protected);
        expect(evaluation.snapshot.shieldsRemaining, 1);
        expect(
          evaluation.appliedShieldUsages.map((s) => s.coveredDate),
          contains(day8),
        );
        expect(
          reconcileResult.newlyUnlockedBadges.map((b) => b.badgeId),
          contains(BadgeCatalog.shieldSaver),
        );

        // Invalidate detail provider to reflect advanced fake clock and verify
        // shield-used row renders on /habits/:id.
        container.invalidate(habitWithStreakProvider(morningRunId));
        container.invalidate(activeHabitsWithStreaksProvider);
        await tester.pumpAndSettle();

        expect(find.text('Protected'), findsOneWidget);
        expect(find.text('Shield used'), findsOneWidget);

        // ------------------------------------------------------------------
        // 5. Navigate to /badges -> verify unlocked & locked badges
        // ------------------------------------------------------------------
        unawaited(container.read(appRouterProvider).push(AppRoutes.badges));
        await tester.pumpAndSettle();

        expect(find.text('Milestone Badges'), findsOneWidget);
        expect(find.text('4 / 7 unlocked'), findsWidgets);
        expect(find.text('First Step'), findsOneWidget);
        expect(find.text('Momentum'), findsOneWidget);
        expect(find.text('One Week Strong'), findsOneWidget);
        expect(find.text('Shield Saver'), findsOneWidget);
        expect(find.text('Unlocked'), findsNWidgets(4));
        expect(find.text('Locked'), findsNWidgets(3));

        // ------------------------------------------------------------------
        // 6. Navigate to /profile -> identity, copy, theme, Slice 2, archive
        // ------------------------------------------------------------------
        unawaited(container.read(appRouterProvider).push(AppRoutes.profile));
        await tester.pumpAndSettle();

        final identity = container.read(identityControllerProvider).requireValue;
        expect(find.text(identity.displayHandle), findsOneWidget);
        expect(find.text(identity.anonymousId), findsOneWidget);
        expect(find.text(identity.publicKeyFingerprint), findsOneWidget);

        // Copy Fingerprint button copies exact fingerprint and shows snackbar.
        await tester.ensureVisible(find.text('Copy Fingerprint'));
        await tester.tap(find.text('Copy Fingerprint'));
        await tester.pumpAndSettle();

        expect(copiedClipboardText, identity.publicKeyFingerprint);
        expect(find.text('Fingerprint copied'), findsOneWidget);

        // Switch Theme Mode to Dark and verify MaterialApp updates.
        final darkSegment = find.text('Dark');
        await tester.ensureVisible(darkSegment);
        await tester.tap(darkSegment);
        await tester.pumpAndSettle();

        expect(container.read(themeModeProvider), ThemeMode.dark);
        final materialApp = tester.widget<MaterialApp>(
          find.byType(MaterialApp),
        );
        expect(materialApp.themeMode, ThemeMode.dark);

        // Verify Slice 2 unconfigured informational card is present and
        // strictly non-interactive when Supabase defines are absent.
        final cloudCard = find.byType(CloudUnavailableCard);
        expect(cloudCard, findsOneWidget);
        expect(
          find.text(
            "Cloud Sync isn't configured in this build — your data stays on "
            'this device.',
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cloudCard, matching: find.byType(InkWell)),
          findsNothing,
        );
        expect(
          find.descendant(of: cloudCard, matching: find.byType(ElevatedButton)),
          findsNothing,
        );
        expect(
          find.descendant(of: cloudCard, matching: find.byType(FilledButton)),
          findsNothing,
        );

        // Archive Morning Run and verify it appears under Archived Habits, then
        // tap Restore and verify it returns to active habits.
        await container.read(habitRepositoryProvider).archiveHabit(morningRunId);
        await tester.pumpAndSettle();

        final restoreButton = find.text('Restore');
        await tester.ensureVisible(restoreButton);
        expect(restoreButton, findsOneWidget);
        await tester.tap(restoreButton);
        await tester.pumpAndSettle();

        final restoredActive = await (db.select(db.habits)
              ..where((h) => h.archivedAt.isNull()))
            .get();
        expect(restoredActive.map((h) => h.id), contains(morningRunId));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
