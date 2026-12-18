import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/placeholder_screen.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/startup.dart';
import 'package:lamma/features/startup/presentation/splash_screen.dart';

/// The app router. Built once; startup (and, from LAM-49, session) changes re-run [redirectFor]
/// through `refreshListenable` instead of recreating the router, which would reset navigation.
///
/// Every screen except the splash is a placeholder until its feature issue replaces it.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref
    ..listen(appStartupProvider, (_, _) => refresh.value++)
    ..onDispose(refresh.dispose);

  final router = GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: refresh,
    redirect:
        (context, state) =>
            redirectFor(startup: ref.read(appStartupProvider), location: state.matchedLocation),
    routes: [
      GoRoute(path: AppRoutes.splash, builder: (context, state) => const SplashScreen()),
      GoRoute(
        path: AppRoutes.signIn,
        builder:
            (context, state) => PlaceholderScreen(
              title: (l10n) => l10n.screenSignIn,
              links: [
                PlaceholderLink((l10n) => l10n.screenOnboarding, AppRoutes.onboarding),
                PlaceholderLink((l10n) => l10n.screenHome, AppRoutes.home),
              ],
            ),
      ),
      GoRoute(
        path: AppRoutes.onboarding,
        builder:
            (context, state) => PlaceholderScreen(
              title: (l10n) => l10n.screenOnboarding,
              links: [PlaceholderLink((l10n) => l10n.screenHome, AppRoutes.home)],
            ),
      ),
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
      GoRoute(
        path: AppRoutes.profile,
        builder: (context, state) => PlaceholderScreen(title: (l10n) => l10n.screenProfile),
      ),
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
