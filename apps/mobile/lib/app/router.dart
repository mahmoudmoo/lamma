import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/placeholder_screen.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/startup.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/presentation/onboarding_screen.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/profile/presentation/profile_screen.dart';
import 'package:lamma/features/startup/presentation/splash_screen.dart';

/// The app router. Built once; startup and session changes re-run [redirectFor]
/// through `refreshListenable` instead of recreating the router, which would reset navigation.
///
/// Home, friends, rooms and matches are placeholders until their feature issues replace them.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(appStartupProvider, (_, _) => refresh.value++)
    ..listen(sessionControllerProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect:
        (context, state) => redirectFor(
          startup: ref.read(appStartupProvider),
          session: ref.read(sessionControllerProvider),
          location: state.matchedLocation,
        ),
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(path: AppRoutes.signIn, builder: (context, state) => const SignInScreen()),
      GoRoute(path: AppRoutes.onboarding, builder: (context, state) => const OnboardingScreen()),
      GoRoute(
        path: AppRoutes.home,
        builder:
            (context, state) => PlaceholderScreen(
              title: (l10n) => l10n.screenHome,
              links: [
                PlaceholderLink((l10n) => l10n.screenFriends, AppRoutes.friends),
                PlaceholderLink((l10n) => l10n.screenProfile, AppRoutes.profile),
                PlaceholderLink((l10n) => l10n.screenRoom(_demoId), AppRoutes.room(_demoId)),
                PlaceholderLink((l10n) => l10n.screenMatch(_demoId), AppRoutes.match(_demoId)),
              ],
            ),
      ),
      GoRoute(
        path: AppRoutes.friends,
        builder: (context, state) => PlaceholderScreen(title: (l10n) => l10n.screenFriends),
      ),
      GoRoute(path: AppRoutes.profile, builder: (context, state) => const ProfileScreen()),
      GoRoute(
        path: '/room/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PlaceholderScreen(title: (l10n) => l10n.screenRoom(id));
        },
      ),
      GoRoute(
        path: '/match/:id',
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          return PlaceholderScreen(title: (l10n) => l10n.screenMatch(id));
        },
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

/// Sample id for the placeholder links to the room and match screens.
const _demoId = 'demo';
