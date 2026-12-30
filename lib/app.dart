import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/supabase_config.dart';
import 'core/config/supabase_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/account/application/account_providers.dart';
import 'features/pulse/application/pulse_providers.dart';
import 'features/sync/application/sync_providers.dart';

/// Root Flutter widget for Streak Buddy wired to Riverpod, GoRouter, and the
/// "Slate Kinetic" Light & Dark Material 3 themes.
class StreakBuddyApp extends ConsumerStatefulWidget {
  const StreakBuddyApp({super.key});

  @override
  ConsumerState<StreakBuddyApp> createState() => _StreakBuddyAppState();
}

class _StreakBuddyAppState extends ConsumerState<StreakBuddyApp>
    with WidgetsBindingObserver {
  /// Becomes true only after startup session restore finishes, so a resume
  /// event delivered before bootstrap cannot start a pre-session sync or
  /// consume/duplicate the startup trigger.
  bool _bootstrapReady = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_bootstrapCloud());
    });
  }

  @override
  void dispose() {
    _bootstrapReady = false;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _bootstrapCloud() async {
    if (!mounted) return;
    if (ref.read(supabaseConfigProvider).cloudMode != CloudMode.available) {
      return;
    }
    // (Root widget listens to pendingOutboxCountProvider to trigger sync on
    // local mutations.)
    try {
      await ref
          .read(cloudAccountControllerProvider.notifier)
          .restoreSessionOnStartup();
    } catch (_) {
      // Startup restoration must never block or crash local-only usage.
    }
    if (!mounted) return;
    _bootstrapReady = true;
    ref.read(syncEngineProvider).onAppStarted();
    // Pulse sync restores date-only reflection activity on a new device and
    // drains isolated Pulse outbox rows; local_only accounts no-op internally.
    ref.read(pulseSyncEngineProvider).onAppStarted();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _bootstrapReady) {
      if (ref.read(supabaseConfigProvider).cloudMode == CloudMode.available) {
        ref.read(syncEngineProvider).onAppResumed();
        ref.read(pulseSyncEngineProvider).onAppResumed();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    final cloudMode = ref.watch(supabaseConfigProvider).cloudMode;

    // Root-level subscription keeps pending-outbox streams alive (Riverpod 3
    // auto-disposes unobserved providers) and schedules a debounced sync when
    // local mutations enqueue new events. Offline/unconfigured builds avoid
    // opening any cloud-related database streams.
    if (cloudMode == CloudMode.available) {
      ref.listen<AsyncValue<int>>(pendingOutboxCountProvider, (previous, next) {
        final previousCount = previous?.asData?.value;
        final nextCount = next.asData?.value;
        if (previousCount != null &&
            nextCount != null &&
            nextCount > previousCount) {
          ref.read(syncEngineProvider).scheduleMutationSync();
        }
      });
    }

    return MaterialApp.router(
      title: 'Streak Buddy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
