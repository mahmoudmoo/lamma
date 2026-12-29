import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/app_shell.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/startup.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/presentation/onboarding_screen.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/features/history/presentation/history_screen.dart';
import 'package:lamma/features/history/presentation/match_detail_screen.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/install/presentation/install_screen.dart';
import 'package:lamma/features/looks/presentation/look_picker_screen.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/profile/presentation/profile_screen.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/features/startup/presentation/splash_screen.dart';

/// The app router. Built once; startup and session changes re-run [redirectFor]
/// through `refreshListenable` instead of recreating the router, which would reset navigation.
///
/// Home, Friends and Me share the bottom bar ([AppShell]). A room's lobby and a match's card table
/// open full screen on top of it.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(appStartupProvider, (_, _) => refresh.value++)
    ..listen(sessionControllerProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  /// The room or match the app was opened on. Forgotten once the splash is left, so whoever signs in
  /// next does not land on it.
  String? wanted;

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect: (context, state) {
      final startup = ref.read(appStartupProvider);
      final location = state.matchedLocation;
      if (location != AppRoutes.splash) {
        wanted = startup.isLoading && isGameLocation(location) ? location : null;
      }
      return redirectFor(
        startup: startup,
        session: ref.read(sessionControllerProvider),
        location: location,
        wanted: wanted,
      );
    },
    routes: [
      // The "Page Not Found" screen's Home button goes here.
      GoRoute(path: '/', redirect: (context, state) => AppRoutes.home),
      GoRoute(path: AppRoutes.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: AppRoutes.signIn, builder: (context, state) => const SignInScreen()),
      GoRoute(path: AppRoutes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(path: AppRoutes.install, builder: (context, state) => const InstallScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: AppRoutes.home, builder: (context, state) => const HomeScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.friends,
                builder:
                    (context, state) =>
                        FriendsScreen(tab: FriendsTab.parse(state.uri.queryParameters['tab'])),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: AppRoutes.profile, builder: (context, state) => const ProfileScreen()),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/room/:id',
        builder: (context, state) => LobbyScreen(roomId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: AppRoutes.history,
        builder: (context, state) => const HistoryScreen(),
        routes: [
          GoRoute(
            path: ':id',
            builder: (context, state) => MatchDetailScreen(matchId: state.pathParameters['id']!),
          ),
        ],
      ),
      GoRoute(path: AppRoutes.tableLook, builder: (context, state) => const LookPickerScreen()),
      GoRoute(
        path: '/match/:id',
        builder: (context, state) => TableScreen(matchId: state.pathParameters['id']!),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
