import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Every route path in one place, so links and redirects cannot drift apart.
abstract final class AppRoutes {
  /// Shown while the app starts (session restore from LAM-49 on).
  static const splash = '/splash';
  static const signIn = '/sign-in';
  static const onboarding = '/onboarding';
  static const home = '/home';
  static const friends = '/friends';
  static const profile = '/profile';

  /// A room's lobby (invite friends, fill seats with bots).
  static String room(String id) => '/room/${Uri.encodeComponent(id)}';

  /// A match in progress (the card table).
  static String match(String id) => '/match/${Uri.encodeComponent(id)}';
}

/// Route guard used by go_router's `redirect`; returns where to go instead, or `null` to stay.
///
/// While the app is starting only the splash shows; once started, the splash forwards to
/// sign-in. Auth rules (signed-out users only see sign-in, onboarding until a username exists)
/// arrive with LAM-49 and stay UX only — the API enforces auth on every request (Standards §10).
String? redirectFor({required AsyncValue<void> startup, required String location}) {
  if (startup.isLoading) return location == AppRoutes.splash ? null : AppRoutes.splash;
  if (location == AppRoutes.splash) return AppRoutes.signIn;
  return null;
}
