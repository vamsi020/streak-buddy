import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/account/presentation/account_claim_screen.dart';
import '../../features/account/presentation/account_devices_screen.dart';
import '../../features/account/presentation/account_hub_screen.dart';
import '../../features/account/presentation/account_sign_in_screen.dart';
import '../../features/badges/presentation/badges_screen.dart';
import '../../features/habits/presentation/habit_detail_screen.dart';
import '../../features/habits/presentation/habit_form_screen.dart';
import '../../features/habits/presentation/today_dashboard_screen.dart';
import '../../features/onboarding/application/identity_providers.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/pulse/presentation/pulse_my_writings_screen.dart';
import '../../features/pulse/presentation/pulse_questions_screen.dart';
import '../../features/pulse/presentation/pulse_recovery_screen.dart';
import '../../features/pulse/presentation/pulse_writing_editor_screen.dart';
import '../crypto/identity_service.dart';

/// Canonical Slice 1, Slice 2 & Slice 3 route paths.
abstract final class AppRoutes {
  static const String onboarding = '/onboarding';
  static const String today = '/';
  static const String newHabit = '/habits/new';
  static const String habitDetail = '/habits/:id';
  static const String editHabit = '/habits/:id/edit';
  static const String badges = '/badges';
  static const String profile = '/profile';
  static const String account = '/account';
  static const String accountClaim = '/account/claim';
  static const String accountSignIn = '/account/sign-in';
  static const String accountDevices = '/account/devices';
  static const String pulse = '/pulse';
  static const String pulseQuestions = '/pulse/questions';
  static const String pulseWrite = '/pulse/write';
  static const String pulseWritings = '/pulse/writings';
  static const String pulseWritingDetail = '/pulse/writings/:id';
  static const String pulseRecovery = '/pulse/recovery';
}

/// Provides the application [GoRouter] configured with the mandatory
/// Device-Loss Disclosure redirect guard.
///
/// While [AnonymousIdentity.isDisclosureAcknowledged] is `false` (including
/// loading and secure-storage error states), every route other than
/// [AppRoutes.onboarding] redirects to [AppRoutes.onboarding]. Once
/// acknowledged, [AppRoutes.onboarding] redirects to [AppRoutes.today].
final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier();

  ref.listen<AsyncValue<AnonymousIdentity>>(
    identityControllerProvider,
    (_, _) => refreshNotifier.notify(),
  );

  final router = GoRouter(
    initialLocation: AppRoutes.today,
    refreshListenable: refreshNotifier,
    errorBuilder: (context, state) => const _RouteNotFoundScreen(),
    redirect: (context, state) {
      final identityState = ref.read(identityControllerProvider);
      final isAcknowledged =
          identityState.asData?.value.isDisclosureAcknowledged ?? false;
      final location = state.matchedLocation;

      if (!isAcknowledged) {
        return location == AppRoutes.onboarding ? null : AppRoutes.onboarding;
      }

      if (location == AppRoutes.onboarding) {
        return AppRoutes.today;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: AppRoutes.today,
        builder: (context, state) => const TodayDashboardScreen(),
      ),
      GoRoute(
        path: AppRoutes.newHabit,
        builder: (context, state) => const HabitFormScreen(),
      ),
      GoRoute(
        path: AppRoutes.habitDetail,
        builder: (context, state) =>
            HabitDetailScreen(habitId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.editHabit,
        builder: (context, state) =>
            HabitFormScreen(habitId: state.pathParameters['id']),
      ),
      GoRoute(
        path: AppRoutes.badges,
        builder: (context, state) => const BadgesScreen(),
      ),
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => const ProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.account,
        builder: (context, state) => const AccountHubScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountClaim,
        builder: (context, state) => const AccountClaimScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountSignIn,
        builder: (context, state) => const AccountSignInScreen(),
      ),
      GoRoute(
        path: AppRoutes.accountDevices,
        builder: (context, state) => const AccountDevicesScreen(),
      ),
      GoRoute(
        path: AppRoutes.pulse,
        builder: (context, state) => const PulseQuestionsScreen(),
      ),
      GoRoute(
        path: AppRoutes.pulseQuestions,
        builder: (context, state) => const PulseQuestionsScreen(),
      ),
      GoRoute(
        path: AppRoutes.pulseWrite,
        builder: (context, state) => PulseWritingEditorScreen(
          questionId: state.uri.queryParameters['questionId'],
        ),
      ),
      GoRoute(
        path: AppRoutes.pulseWritings,
        builder: (context, state) => const PulseMyWritingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.pulseWritingDetail,
        builder: (context, state) => PulseWritingEditorScreen(
          writingId: state.pathParameters['id'],
        ),
      ),
      GoRoute(
        path: AppRoutes.pulseRecovery,
        builder: (context, state) => const PulseRecoveryScreen(),
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refreshNotifier.dispose();
  });
  return router;
});

class _RouteNotFoundScreen extends StatelessWidget {
  const _RouteNotFoundScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('That page is not available.'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => context.go(AppRoutes.today),
              child: const Text('Back to Today'),
            ),
          ],
        ),
      ),
    );
  }
}

final class _RouterRefreshNotifier extends ChangeNotifier {
  void notify() => notifyListeners();
}
