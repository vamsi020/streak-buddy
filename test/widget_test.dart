import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:streak_buddy/app.dart';
import 'package:streak_buddy/core/crypto/secure_key_store.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/core/database/database_provider.dart';
import 'package:streak_buddy/features/onboarding/application/identity_providers.dart';

void main() {
  testWidgets(
    'StreakBuddyApp boots into onboarding disclosure gate on fresh install',
    (tester) async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      final keyStore = InMemorySecureKeyStore();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            secureKeyStoreProvider.overrideWithValue(keyStore),
          ],
          child: const StreakBuddyApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Start Tracking Offline'), findsOneWidget);
      expect(keyStore.storedSeed, isNotNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await db.close();
    },
  );
}
