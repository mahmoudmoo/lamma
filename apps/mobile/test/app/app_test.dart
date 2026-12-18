import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/startup/presentation/splash_screen.dart';

import '../helpers/fake_backend.dart';
import '../helpers/pump_app.dart';

void main() {
  group('boot', () {
    testWidgets('boots to the splash in English, left to right', (tester) async {
      await tester.pumpLammaApp(holdStartup: true);

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Lamma'), findsWidgets);
      expect(find.textContaining('Estimation with your friends'), findsOneWidget);
      expect(directionAt(tester, find.byType(SplashScreen)), TextDirection.ltr);
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });

    testWidgets('boots to the splash in Arabic, right to left', (tester) async {
      await tester.pumpLammaApp(deviceLocale: const Locale('ar', 'EG'), holdStartup: true);

      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('لمّة'), findsWidgets);
      expect(find.textContaining('استيميشن مع صحابك'), findsOneWidget);
      expect(directionAt(tester, find.byType(SplashScreen)), TextDirection.rtl);
      expect(find.bySemanticsLabel('جاري التحميل'), findsOneWidget);
    });

    testWidgets('leaves the splash for sign-in once startup completes', (tester) async {
      await tester.pumpLammaApp();
      await tester.pumpAndSettle();

      expect(find.byType(SplashScreen), findsNothing);
      expect(find.byType(SignInScreen), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });
  });

  group('language switch', () {
    testWidgets('flips to Arabic (RTL), persists, and flips back', (tester) async {
      final container = await tester.pumpLammaApp();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('language-switch')));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'دخول'), findsOneWidget);
      expect(directionAt(tester, find.byType(SignInScreen)), TextDirection.rtl);
      expect(container.read(sharedPreferencesProvider).getString(localePreferenceKey), 'ar');

      await tester.tap(find.byKey(const Key('language-switch')));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
      expect(directionAt(tester, find.byType(SignInScreen)), TextDirection.ltr);
    });

    testWidgets('a saved language wins over the device language', (tester) async {
      await tester.pumpLammaApp(
        deviceLocale: const Locale('ar'),
        preferences: {localePreferenceKey: 'en'},
      );
      await tester.pumpAndSettle();

      expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    });
  });

  group('placeholder routes', () {
    for (final locale in const [Locale('en'), Locale('ar')]) {
      testWidgets('every route is reachable from home (${locale.languageCode})', (tester) async {
        final backend =
            FakeBackend()
              ..seed(email: 'nour@lamma.example', password: 'pw-12345678', username: 'nour');
        final store = MemorySecureStore();
        store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
        await tester.pumpLammaApp(deviceLocale: locale, backend: backend, store: store);
        await tester.pumpAndSettle();
        final ar = locale.languageCode == 'ar';

        Future<void> open(String label) async {
          await tester.tap(find.widgetWithText(OutlinedButton, label));
          await tester.pumpAndSettle();
          expect(find.widgetWithText(AppBar, label), findsOneWidget);
        }

        Future<void> back() async {
          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
        }

        expect(find.widgetWithText(AppBar, ar ? 'الرئيسية' : 'Home'), findsOneWidget);
        await open(ar ? 'الأصحاب' : 'Friends');
        await back();
        await open(ar ? 'البروفايل' : 'Profile');
        await back();
        await open(ar ? 'أوضة demo' : 'Room demo');
        await back();
        await open(ar ? 'ماتش demo' : 'Match demo');
        // The back arrow sits at the start edge: right in Arabic, left in English.
        final backX = tester.getCenter(find.byType(BackButton)).dx;
        expect(ar ? backX > 206 : backX < 206, isTrue);
      });
    }
  });
}
