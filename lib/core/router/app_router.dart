import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/account/presentation/account_claim_screen.dart';
import '../../features/account/presentation/account_devices_screen.dart';
import '../../features/account/presentation/account_hub_screen.dart';
import '../../features/account/presentation/account_sign_in_screen.dart';
import '../../features/badges/presentation/badges_screen.dart';
import '../../features/groups/presentation/group_forms.dart';
import '../../features/groups/presentation/group_overview_screen.dart';
import '../../features/groups/presentation/groups_screen.dart';
import '../../features/habits/presentation/habit_detail_screen.dart';
import '../../features/habits/presentation/habit_form_screen.dart';
import '../../features/habits/presentation/today_dashboard_screen.dart';
import '../../features/onboarding/application/identity_providers.dart';
import '../../features/onboarding/presentation/onboarding_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/pulse/presentation/pulse_heatmap_screen.dart';
import '../../features/pulse/presentation/pulse_methodology_screen.dart';
import '../../features/pulse/presentation/pulse_my_writings_screen.dart';
import '../../features/pulse/presentation/pulse_questions_screen.dart';
import '../../features/pulse/presentation/pulse_recovery_screen.dart';
import '../../features/pulse/presentation/pulse_topic_drilldown_screen.dart';
import '../../features/pulse/presentation/pulse_writing_editor_screen.dart';
import '../../features/pulse/presentation/ritual_home_screen.dart';
import '../crypto/identity_service.dart';

/// Canonical Slice 1, Slice 2 & Slice 3 route paths.
abstract final class AppRoutes {
  static const String onboarding = '/onboarding';
  static const String today = '/';
  static const String ritual = '/ritual';
  static const String newHabit = '/habits/new';
  static const String habitDetail = '/habits/:id';
  static const String editHabit = '/habits/:id/edit';
  static const String badges = '/badges';
  static const String profile = '/profile';
  static const String groups = '/groups';
  static const String newGroup = '/groups/new';
  static const String joinGroup = '/groups/join';
  static const String group = '/groups/:id';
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
  static const String pulseHeatmap = '/pulse/heatmap';
  static const String pulseHeatmapTopic = '/pulse/heatmap/:topicId';
  static const String pulseMethodology = '/pulse/methodology';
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

  // Ensure imperative `push` routes (e.g. `/pulse/questions`) are reflected in
  // browser URLs so reloads and back/forward navigation keep the current route.
  GoRouter.optionURLReflectsImperativeAPIs = true;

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
      final isResolved = identityState.hasValue || identityState.hasError;
      final isAcknowledged =
          identityState.asData?.value.isDisclosureAcknowledged ?? false;
      final location = state.matchedLocation;
      final uri = state.uri;

      if (!isAcknowledged) {
        if (location == AppRoutes.onboarding) {
          return null;
        }
        // Identity is resolved only after secure-storage bootstrap. If the
        // app was cold-started on a deep link, remember the requested route
        // instead of losing it when an already-acknowledged user is bounced
        // through onboarding while identity is still loading.
        final shouldPreserveReturnLocation =
            !isResolved &&
            location != AppRoutes.today &&
            location != AppRoutes.onboarding;
        if (shouldPreserveReturnLocation) {
          return Uri(
            path: AppRoutes.onboarding,
            queryParameters: {'from': uri.toString()},
          ).toString();
        }
        return AppRoutes.onboarding;
      }

      if (location == AppRoutes.onboarding) {
        return _safeReturnLocation(uri.queryParameters['from']) ??
            AppRoutes.today;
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
        path: AppRoutes.ritual,
        builder: (context, state) => const RitualHomeScreen(),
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
        path: AppRoutes.groups,
        builder: (context, state) => GroupsScreen(
          resultMessage: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.newGroup,
        builder: (context, state) => const CreateGroupScreen(),
      ),
      GoRoute(
        path: AppRoutes.joinGroup,
        builder: (context, state) => const JoinGroupScreen(),
      ),
      GoRoute(
        path: AppRoutes.group,
        builder: (context, state) => GroupOverviewScreen(
          groupId: state.pathParameters['id']!,
          resultMessage: state.extra is String ? state.extra as String : null,
        ),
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
        builder: (context, state) =>
            PulseWritingEditorScreen(writingId: state.pathParameters['id']),
      ),
      GoRoute(
        path: AppRoutes.pulseRecovery,
        builder: (context, state) => const PulseRecoveryScreen(),
      ),
      GoRoute(
        path: AppRoutes.pulseHeatmap,
        builder: (context, state) => const PulseHeatmapScreen(),
      ),
      GoRoute(
        path: AppRoutes.pulseHeatmapTopic,
        builder: (context, state) {
          final topicId = state.pathParameters['topicId']!;
          final rawWindow = state.uri.queryParameters['window'];
          return PulseTopicDrilldownScreen(
            // Keyed by both route params so deep links/back-forward/hash
            // changes between topics or windows recreate the screen state and
            // issue a fresh query instead of reusing stale state.
            key: ValueKey<String>(
              'pulse-drilldown-$topicId-${rawWindow ?? ''}',
            ),
            topicId: topicId,
            initialWindow: pulseHeatmapWindowFromQuery(rawWindow),
          );
        },
      ),
      GoRoute(
        path: AppRoutes.pulseMethodology,
        builder: (context, state) => const PulseMethodologyScreen(),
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

/// Validates an internal return path captured during identity bootstrap.
/// Rejects external URLs, scheme/authority tricks, and onboarding loops.
String? _safeReturnLocation(String? raw) {
  if (raw == null || raw.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.hasScheme || uri.hasAuthority) {
    return null;
  }
  if (!uri.path.startsWith('/') || uri.path.startsWith('//')) {
    return null;
  }
  if (uri.path == AppRoutes.onboarding) {
    return null;
  }
  return uri.toString();
}
