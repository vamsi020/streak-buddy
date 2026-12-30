import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/core/theme/app_theme.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/application/account_providers.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/habits/application/habit_providers.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';
import 'package:streak_buddy/features/pulse/application/pulse_providers.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';

void main() {
  group('2.0x text scale accessibility', () {
    late final String bundledCatalogJson;
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;
    late PulseCatalogRepository catalogRepo;

    setUpAll(() {
      bundledCatalogJson = File('assets/pulse/catalog.json').readAsStringSync();
    });

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 26));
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
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      if (acknowledge) {
        final identityService = IdentityService(
          database: db,
          keyStore: keyStore,
          clock: clock,
        );
        await identityService.ensureIdentity();
        await identityService.acknowledgeDeviceLossDisclosure();
      }

      late ProviderContainer container;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              secureKeyStoreProvider.overrideWithValue(keyStore),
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
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      });
      return container;
    }

    testWidgets('Onboarding renders unclipped at 2.0x text scale', (
      tester,
    ) async {
      await pumpApp(tester, acknowledge: false);
      expect(find.text('Start Tracking Offline'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    testWidgets(
      'Habit form (create + weekly + edit manage section) renders at 2.0x',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final habit = await repo.createHabit(
          const CreateHabitInput(
            title: 'Long habit title wrapping cleanly at large text sizes',
            description: 'A description that also wraps across lines safely.',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 4,
          ),
        );
        await tester.pumpAndSettle();
        unawaited(container.read(appRouterProvider).push(AppRoutes.newHabit));
        await tester.pumpAndSettle();
        expect(find.text('New Habit'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Weekly'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(find.text('Weekly'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        unawaited(
          container.read(appRouterProvider).push('/habits/${habit.id}/edit'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Edit Habit'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Archive Habit'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'Habit Detail (daily, weekly archived, reflection) renders at 2.0x '
      'without overflow',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final daily = await repo.createHabit(
          const CreateHabitInput(
            title: 'Daily hydration habit with a long title that wraps safely',
            description: 'Keep it steady.',
            iconKey: 'water',
            colorKey: 'ocean',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final weekly = await repo.createHabit(
          const CreateHabitInput(
            title: 'Weekly strength training',
            iconKey: 'gym',
            colorKey: 'forest',
            frequencyType: FrequencyType.weekly,
            targetDaysPerWeek: 4,
          ),
        );
        final reflection = await repo.createHabit(
          const CreateHabitInput(
            title: 'Reflection ritual with a long wrapping title',
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );

        unawaited(
          container.read(appRouterProvider).push('/habits/${daily.id}'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Current Streak'), findsOneWidget);
        expect(tester.takeException(), isNull);

        unawaited(
          container.read(appRouterProvider).push('/habits/${reflection.id}'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Write reflection to check in'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Write reflection to check in'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);

        unawaited(
          container.read(appRouterProvider).push('/habits/${weekly.id}'),
        );
        await tester.pumpAndSettle();
        expect(find.text('0 / 4 days this week'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await repo.archiveHabit(weekly.id);
        await tester.pumpAndSettle();
        expect(find.text('This habit is archived'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'Ritual home (habits + reflections) renders at 2.0x without overflow',
      (tester) async {
        final container = await pumpApp(tester);
        final repo = container.read(habitRepositoryProvider);
        final standard = await repo.createHabit(
          const CreateHabitInput(
            title: 'Morning mobility routine with a long wrapping title',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final reflection = await repo.createHabit(
          const CreateHabitInput(
            title: 'Reflection routine with a long wrapping title',
            iconKey: 'journal',
            colorKey: 'ocean',
            habitKind: HabitKind.reflection,
            frequencyType: FrequencyType.daily,
            targetDaysPerWeek: 7,
          ),
        );
        final now = clock.nowUtc().toIso8601String();
        for (final habit in [standard, reflection]) {
          await db
              .into(db.checkIns)
              .insert(
                CheckInsCompanion.insert(
                  id: 'ci-${habit.id}',
                  habitId: habit.id,
                  localDate: clock.todayLocalDate().toIsoString(),
                  createdAt: now,
                  updatedAt: now,
                ),
              );
        }
        await db
            .into(db.reflectionActivityDays)
            .insert(
              ReflectionActivityDaysCompanion.insert(
                activityDate: clock.todayLocalDate().toIsoString(),
              ),
            );
        await tester.pumpAndSettle();

        unawaited(container.read(appRouterProvider).push(AppRoutes.ritual));
        await tester.pumpAndSettle();
        expect(find.text('Ritual'), findsOneWidget);
        expect(find.text('Weekly reset'), findsOneWidget);
        expect(find.text('HABIT STREAK'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.scrollUntilVisible(
          find.text('REFLECTION STREAK'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('Profile and Badges render at 2.0x without overflow', (
      tester,
    ) async {
      final container = await pumpApp(tester);
      final repo = container.read(habitRepositoryProvider);
      final archived = await repo.createHabit(
        const CreateHabitInput(
          title: 'Archived reading habit with a longer wrapping title',
          iconKey: 'book',
          colorKey: 'violet',
          frequencyType: FrequencyType.daily,
          targetDaysPerWeek: 7,
        ),
      );
      await repo.archiveHabit(archived.id);
      await tester.pumpAndSettle();

      unawaited(container.read(appRouterProvider).push(AppRoutes.profile));
      await tester.pumpAndSettle();
      expect(find.text('Profile & Privacy'), findsOneWidget);
      expect(tester.takeException(), isNull);

      unawaited(container.read(appRouterProvider).push(AppRoutes.badges));
      await tester.pumpAndSettle();
      expect(find.text('Milestone Badges'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Shield Saver'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(Duration.zero);
    });

    for (final (label, size) in const [
      ('compact', Size(390, 844)),
      ('medium', Size(720, 960)),
      ('wide', Size(1024, 960)),
    ]) {
      for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
        testWidgets(
          'Cloud & Account screens render at 2.0x ($label, ${mode.name})',
          (tester) async {
            tester.view.physicalSize = size;
            tester.view.devicePixelRatio = 1.0;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);

            final identityService = IdentityService(
              database: db,
              keyStore: keyStore,
              clock: clock,
            );
            await identityService.ensureIdentity();
            await identityService.acknowledgeDeviceLossDisclosure();

            late ProviderContainer container;
            await tester.pumpWidget(
              MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: ProviderScope(
                  overrides: [
                    appDatabaseProvider.overrideWithValue(db),
                    secureKeyStoreProvider.overrideWithValue(keyStore),
                    localDateClockProvider.overrideWithValue(clock),
                    supabaseConfigProvider.overrideWithValue(
                      const SupabaseConfig(
                        url: 'https://example.supabase.co',
                        anonKey: 'test-anon-key-placeholder',
                      ),
                    ),
                    supabaseClientProvider.overrideWithValue(null),
                    cloudAccountStateProvider.overrideWith(
                      (ref) => Stream.value(
                        const CloudAccountState(
                          accountState: AccountState.claimed,
                          userId: 'claimed-1',
                          visibilityTier: VisibilityTier.public,
                          pendingOutboxCount: 1,
                          deadOutboxCount: 1,
                          isSyncing: false,
                          isOnline: false,
                          cloudMode: CloudMode.available,
                          hasPendingClaimKey: false,
                        ),
                      ),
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
            container.read(themeModeProvider.notifier).setThemeMode(mode);
            await tester.pumpAndSettle();

            final router = container.read(appRouterProvider);
            for (final route in const [
              AppRoutes.profile,
              AppRoutes.account,
              AppRoutes.accountClaim,
              AppRoutes.accountSignIn,
              AppRoutes.accountDevices,
            ]) {
              unawaited(router.push(route));
              await tester.pumpAndSettle();
              expect(
                tester.takeException(),
                isNull,
                reason: '$route overflowed at 2.0x ($label, ${mode.name})',
              );
            }

            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pump(Duration.zero);
          },
        );
      }
    }
  });
}
