import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'features/account/application/cloud_account_controller.dart';
import 'features/pulse/application/pulse_providers.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    ProviderScope(
      overrides: [
        pulseAccountKeyCheckHookProvider.overrideWith((ref) {
          return () =>
              ref.read(pulseRecoveryServiceProvider).checkAccountKeyState();
        }),
      ],
      child: const StreakBuddyApp(),
    ),
  );
}
