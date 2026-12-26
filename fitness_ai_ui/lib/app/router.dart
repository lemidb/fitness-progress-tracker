import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/auth_state.dart';
import 'shell_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../features/auth/sign_up_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/profile/profile_screen.dart';
import '../features/workout/log_workout_screen.dart';
import '../features/history/history_screen.dart';
import '../features/progress/progress_screen.dart';
import '../features/calendar/presentation/calendar_screen.dart';
import '../features/ai_labs/presentation/ai_labs_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/recommendations/presentation/recommendations_screen.dart';

/// Where an auth change should send the user, or null to stay put.
///
/// An expired session carries the current location through sign-in as `from`; a
/// deliberate sign-out starts over at the dashboard.
String? authRedirect({
  required bool isSignedIn,
  required bool sessionExpired,
  required Uri uri,
}) {
  final isAuthRoute = uri.path == '/signin' || uri.path == '/signup';

  if (!isSignedIn && !isAuthRoute) {
    if (!sessionExpired || uri.path == '/') return '/signin';
    return Uri(path: '/signin', queryParameters: {'from': uri.toString()}).toString();
  }
  if (isSignedIn && isAuthRoute) return uri.queryParameters['from'] ?? '/';
  return null;
}

// Manually define the provider to avoid build_runner/generator crashes
final routerProvider = Provider<GoRouter>((ref) {
  // Re-run redirects on sign-in/sign-out only. Rebuilding the router, or
  // reacting to token refreshes, would reset the navigation stack.
  final authChanges = ValueNotifier(0);
  ref.listen(
    authStateControllerProvider.select((user) => user?.id),
    (_, _) => authChanges.value++,
  );

  final router = GoRouter(
    initialLocation: '/',
    refreshListenable: authChanges,
    redirect: (context, state) => authRedirect(
      isSignedIn: ref.read(authStateControllerProvider) != null,
      sessionExpired: ref.read(authStateControllerProvider.notifier).sessionExpired,
      uri: state.uri,
    ),
    routes: [
      GoRoute(
        path: '/signin',
        builder: (context, state) => const SignInScreen(),
      ),
      GoRoute(
        path: '/signup',
        builder: (context, state) => const SignUpScreen(),
      ),
      GoRoute(
        path: '/calendar',
        builder: (context, state) => const CalendarScreen(),
      ),
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingScreen(),
      ),
      GoRoute(
        path: '/recommendations',
        builder: (context, state) => const GoalRecommendationsScreen(),
      ),
      GoRoute(
        path: '/ai-labs',
        builder: (context, state) => const AiLabsScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/workout',
                builder: (context, state) => const LogWorkoutScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/history',
                builder: (context, state) => const HistoryScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/progress',
                builder: (context, state) => const ProgressScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    authChanges.dispose();
  });
  return router;
});
