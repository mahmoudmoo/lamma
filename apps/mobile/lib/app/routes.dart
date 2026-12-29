import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/auth/application/session_controller.dart';

/// Every route path in one place, so links and redirects cannot drift apart.
abstract final class AppRoutes {
  /// Shown while the app starts and restores the stored session.
  static const splash = '/splash';
  static const signIn = '/sign-in';
  static const onboarding = '/onboarding';
  static const home = '/home';
  static const friends = '/friends';
  static const profile = '/profile';

  /// How to download and install the Android app (LAM-66). Open to everyone.
  static const install = '/install';

  /// A room's lobby (invite friends, fill seats with bots).
  static String room(String id) => '/room/${Uri.encodeComponent(id)}';

  /// The player's finished matches (LAM-62).
  static const history = '/history';

  /// One past match, round by round.
  static String historyMatch(String id) => '/history/${Uri.encodeComponent(id)}';

  /// Picks how the player's own table looks (LAM-78).
  static const tableLook = '/table-look';

  /// A match in progress (the card table).
  static String match(String id) => '/match/${Uri.encodeComponent(id)}';
}

/// Route guard used by go_router's `redirect`; returns where to go instead, or `null` to stay.
///
/// - The install page is open in every state, even while the app starts.
/// - While the app starts only the splash shows. Then a player goes on to [wanted], the page the app
///   was opened on: refreshing the browser in a match brings its table back.
/// - Signed out: only sign-in.
/// - Signed in without a username: only onboarding.
/// - Signed in and onboarded: never sign-in, onboarding or the splash.
///
/// This is UX only; the API enforces auth on every request (Standards §10).
String? redirectFor({
  required AsyncValue<void> startup,
  required SessionState session,
  required String location,
  String? wanted,
}) {
  if (location == AppRoutes.install) return null;
  if (startup.isLoading) return location == AppRoutes.splash ? null : AppRoutes.splash;
  if (!session.isSignedIn) return location == AppRoutes.signIn ? null : AppRoutes.signIn;
  if (session.needsOnboarding) {
    return location == AppRoutes.onboarding ? null : AppRoutes.onboarding;
  }
  const entryScreens = {AppRoutes.splash, AppRoutes.signIn, AppRoutes.onboarding};
  if (location == AppRoutes.splash) return wanted ?? AppRoutes.home;
  return entryScreens.contains(location) ? AppRoutes.home : null;
}

/// Whether the app comes back to [location] when it is opened there: a room's lobby or a match.
bool isGameLocation(String location) =>
    location.startsWith('/room/') || location.startsWith('/match/');
