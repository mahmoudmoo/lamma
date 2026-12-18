import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/routes.dart';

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

    test('while starting, everything goes to the splash', () {
      expect(redirectFor(startup: loading, location: AppRoutes.home), AppRoutes.splash);
      expect(redirectFor(startup: loading, location: AppRoutes.splash), isNull);
    });

    test('once started, the splash forwards to sign-in', () {
      expect(redirectFor(startup: done, location: AppRoutes.splash), AppRoutes.signIn);
    });

    test('a failed startup still leaves the splash', () {
      final failed = AsyncError<void>(Exception('x'), StackTrace.empty);
      expect(redirectFor(startup: failed, location: AppRoutes.splash), AppRoutes.signIn);
    });

    test('once started, other routes stay', () {
      expect(redirectFor(startup: done, location: AppRoutes.room('1')), isNull);
      expect(redirectFor(startup: done, location: AppRoutes.signIn), isNull);
    });
  });
}
