import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/clock/clock_provider.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/config/supabase_providers.dart';
import 'package:streak_buddy/core/crypto/secure_key_store.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/core/router/app_router.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';

void main() {
  group('OnboardingScreen', () {
    late AppDatabase db;
    late InMemorySecureKeyStore keyStore;
    late FakeLocalDateClock clock;

    setUp(() {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      keyStore = InMemorySecureKeyStore();
      clock = FakeLocalDateClock(today: LocalDate(2026, 12, 26));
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
      'renders generated displayHandle and device-loss warning',
      (tester) async {
        final container = await pumpApp(tester);
        final identity = container.read(identityControllerProvider).requireValue;

        expect(
          find.text('Track streaks privately, completely offline'),
          findsOneWidget,
        );
        expect(find.text(identity.displayHandle), findsOneWidget);
        expect(
          RegExp(r'^[A-Za-z]+-[A-Za-z]+-[0-9A-F]{4}$')
              .hasMatch(identity.displayHandle),
          isTrue,
        );
        expect(find.text('Important: No cloud recovery'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'primary CTA stays disabled until checkbox is checked, then acknowledges and navigates to /',
      (tester) async {
        final container = await pumpApp(tester);
        final router = container.read(appRouterProvider);

        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Start Tracking Offline',
        );
        expect(ctaFinder, findsOneWidget);

        // Initially disabled.
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNull);

        // Toggle checkbox on -> CTA becomes enabled.
        final checkboxFinder = find.byType(CheckboxListTile);
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNotNull);

        // Toggle checkbox off -> CTA disables again.
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNull);

        // Re-check and tap CTA -> acknowledges disclosure and navigates to '/'.
        await tester.tap(checkboxFinder);
        await tester.pumpAndSettle();
        await tester.tap(ctaFinder);
        await tester.pumpAndSettle();

        expect(
          container
              .read(identityControllerProvider)
              .requireValue
              .isDisclosureAcknowledged,
          isTrue,
        );
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );
        // Header "Today" + bottom nav "Today" tab.
        expect(find.text('Today'), findsNWidgets(2));

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'secure-storage failure renders error banner with Retry, blocks bypass, and recovers on Retry',
      (tester) async {
        keyStore.failOnRead = true;
        final container = await pumpApp(tester);
        final router = container.read(appRouterProvider);

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );
        expect(
          find.text("Couldn't set up secure storage on this device"),
          findsOneWidget,
        );
        expect(find.text('Retry'), findsOneWidget);

        // Primary CTA remains disabled and navigating to '/' stays gated.
        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Start Tracking Offline',
        );
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNull);
        router.go(AppRoutes.today);
        await tester.pumpAndSettle();
        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.onboarding,
        );

        // Recover secure storage and tap Retry.
        keyStore.failOnRead = false;
        await tester.ensureVisible(find.text('Retry'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Retry'));
        await tester.pumpAndSettle();

        final identity = container.read(identityControllerProvider).requireValue;
        expect(find.text(identity.displayHandle), findsOneWidget);
        expect(find.text('Retry'), findsNothing);

        // User can now check acknowledgment and enter the app.
        await tester.tap(find.byType(CheckboxListTile));
        await tester.pumpAndSettle();
        await tester.tap(ctaFinder);
        await tester.pumpAndSettle();

        expect(
          router.routerDelegate.currentConfiguration.uri.path,
          AppRoutes.today,
        );

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );

    testWidgets(
      'CloudMode.available shows 3-part disclosure and gates CTA',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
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
            ],
            child: const StreakBuddyApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('PRIVACY-FIRST'), findsOneWidget);
        expect(
          find.text('How your data is stored & recovered'),
          findsOneWidget,
        );
        expect(find.textContaining('1. Local by default:'), findsOneWidget);
        expect(
          find.textContaining('2. Optional Anonymous Cloud Sync:'),
          findsOneWidget,
        );
        expect(
          find.textContaining('3. Claim Account (optional):'),
          findsOneWidget,
        );

        final ctaFinder = find.widgetWithText(
          FilledButton,
          'Start Tracking Offline',
        );
        expect(tester.widget<FilledButton>(ctaFinder).onPressed, isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(Duration.zero);
      },
    );
  });
}
