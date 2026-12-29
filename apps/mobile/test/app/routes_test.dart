import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/domain/me.dart';

void main() {
  group('AppRoutes', () {
    test('room and match paths encode their id', () {
      expect(AppRoutes.room('abc'), '/room/abc');
      expect(AppRoutes.match('a b/c'), '/match/a%20b%2Fc');
    });
  });

  group('redirectFor', () {
    const loading = AsyncLoading<void>();
    const done = AsyncData<void>(null);
    const signedOut = SessionState();
    const newcomer = SessionState(user: Me(id: 'u1', displayName: 'nour', needsOnboarding: true));
    const player = SessionState(
      user: Me(id: 'u1', displayName: 'nour', username: 'nour', needsOnboarding: false),
    );

    String? redirect(
      AsyncValue<void> startup,
      SessionState session,
      String location, {
      String? wanted,
    }) => redirectFor(startup: startup, session: session, location: location, wanted: wanted);

    test('the install page is open in every state (LAM-66)', () {
      for (final startup in [loading, done]) {
        for (final session in [signedOut, newcomer, player]) {
          expect(redirect(startup, session, AppRoutes.install), isNull);
        }
      }
    });

    test('while starting, everything goes to the splash', () {
      expect(redirect(loading, signedOut, AppRoutes.home), AppRoutes.splash);
      expect(redirect(loading, player, AppRoutes.profile), AppRoutes.splash);
      expect(redirect(loading, signedOut, AppRoutes.splash), isNull);
    });

    test('a failed startup still leaves the splash', () {
      final failed = AsyncError<void>(Exception('x'), StackTrace.empty);
      expect(redirect(failed, signedOut, AppRoutes.splash), AppRoutes.signIn);
    });

    test('signed out: only sign-in', () {
      expect(redirect(done, signedOut, AppRoutes.splash), AppRoutes.signIn);
      expect(redirect(done, signedOut, AppRoutes.home), AppRoutes.signIn);
      expect(redirect(done, signedOut, AppRoutes.onboarding), AppRoutes.signIn);
      expect(redirect(done, signedOut, AppRoutes.room('1')), AppRoutes.signIn);
      expect(redirect(done, signedOut, AppRoutes.signIn), isNull);
    });

    test('signed in without a username: only onboarding', () {
      expect(redirect(done, newcomer, AppRoutes.splash), AppRoutes.onboarding);
      expect(redirect(done, newcomer, AppRoutes.signIn), AppRoutes.onboarding);
      expect(redirect(done, newcomer, AppRoutes.home), AppRoutes.onboarding);
      expect(redirect(done, newcomer, AppRoutes.onboarding), isNull);
    });

    test('signed in and onboarded: the entry screens forward to home, the rest stays', () {
      expect(redirect(done, player, AppRoutes.splash), AppRoutes.home);
      expect(redirect(done, player, AppRoutes.signIn), AppRoutes.home);
      expect(redirect(done, player, AppRoutes.onboarding), AppRoutes.home);
      expect(redirect(done, player, AppRoutes.home), isNull);
      expect(redirect(done, player, AppRoutes.room('1')), isNull);
    });

    test('the splash goes on to the page the app was opened on, for a player only', () {
      final match = AppRoutes.match('1');
      expect(redirect(loading, player, AppRoutes.splash, wanted: match), isNull);
      expect(redirect(done, player, AppRoutes.splash, wanted: match), match);
      expect(redirect(done, player, AppRoutes.signIn, wanted: match), AppRoutes.home);
      expect(redirect(done, signedOut, AppRoutes.splash, wanted: match), AppRoutes.signIn);
      expect(redirect(done, newcomer, AppRoutes.splash, wanted: match), AppRoutes.onboarding);
    });

    test('only a room or a match is come back to', () {
      expect(isGameLocation(AppRoutes.room('1')), isTrue);
      expect(isGameLocation(AppRoutes.match('1')), isTrue);
      for (final other in [AppRoutes.home, AppRoutes.friends, AppRoutes.historyMatch('1'), '/']) {
        expect(isGameLocation(other), isFalse, reason: other);
      }
    });
  });
}
