import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/widgets/google_logo.dart';
import 'package:lamma/features/auth/presentation/onboarding_screen.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';

const _locales = [Locale('en'), Locale('ar')];

Future<AppLocalizations> _open(WidgetTester tester, Locale locale, {FakeBackend? backend}) async {
  await tester.pumpLammaApp(deviceLocale: locale, backend: backend);
  await tester.pumpAndSettle();
  return lookupAppLocalizations(locale);
}

Future<void> _fill(WidgetTester tester, {String email = '', String password = ''}) async {
  await tester.enterText(find.byKey(const Key('email-field')), email);
  await tester.enterText(find.byKey(const Key('password-field')), password);
}

/// The screen scrolls on short phones and the mode toggle sits at the bottom.
Future<void> _tapToggle(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('auth-mode-toggle')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('auth-mode-toggle')));
  await tester.pumpAndSettle();
}

Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('submit-button')));
  await tester.tap(find.byKey(const Key('submit-button')));
  await tester.pumpAndSettle();
}

void main() {
  for (final locale in _locales) {
    final lang = locale.languageCode;

    group('sign-in screen ($lang)', () {
      testWidgets('shows the prototype layout in the right direction', (tester) async {
        final l10n = await _open(tester, locale);
        final isRtl = lang == 'ar';

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(find.text(l10n.brandWordmark), findsWidgets);
        expect(find.textContaining(l10n.appTagline.split('\n').first), findsOneWidget);
        expect(find.text(l10n.authEmailLabel), findsOneWidget);
        expect(find.text(l10n.authPasswordLabel), findsOneWidget);
        expect(find.text(l10n.authOr), findsOneWidget);
        expect(find.widgetWithText(FilledButton, l10n.authSignInAction), findsOneWidget);
        expect(find.text(l10n.authCreateAccountLink), findsOneWidget);
        expect(
          directionAt(tester, find.byType(SignInScreen)),
          isRtl ? TextDirection.rtl : TextDirection.ltr,
        );
        // The language switch sits at the end edge: left in Arabic, right in English.
        final switchX = tester.getCenter(find.byKey(const Key('language-switch'))).dx;
        expect(isRtl ? switchX < 206 : switchX > 206, isTrue);
        // The email stays left-to-right even in Arabic.
        final email = tester.widget<TextField>(
          find.descendant(
            of: find.byKey(const Key('email-field')),
            matching: find.byType(TextField),
          ),
        );
        expect(email.textDirection, TextDirection.ltr);
      });

      group('Continue with Google', () {
        Future<void> tapGoogle(WidgetTester tester) async {
          await tester.tap(find.byKey(const Key('google-button')));
          await tester.pumpAndSettle();
        }

        testWidgets('without a client id the button is disabled and says why', (tester) async {
          final l10n = await _open(tester, locale);

          final button = tester.widget<OutlinedButton>(find.byKey(const Key('google-button')));
          expect(button.onPressed, isNull);
          expect(find.text(l10n.authContinueWithGoogle), findsOneWidget);
          expect(find.text(l10n.authGoogleNotConfigured), findsOneWidget);
          expect(find.byType(GoogleLogo), findsOneWidget);
        });

        testWidgets('a new Google player lands on onboarding', (tester) async {
          final backend = FakeBackend();
          backend.google
            ..isEnabled = true
            ..nextIdToken = 'google:new@gmail.example';
          final l10n = await _open(tester, locale, backend: backend);
          expect(find.text(l10n.authGoogleNotConfigured), findsNothing);

          await tapGoogle(tester);

          expect(backend.googleTokens, ['google:new@gmail.example']);
          expect(find.byType(OnboardingScreen), findsOneWidget);
        });

        testWidgets('a returning Google player lands on Home', (tester) async {
          final backend =
              FakeBackend()
                ..seed(email: 'back@gmail.example', password: '', username: 'back_again');
          backend.google
            ..isEnabled = true
            ..nextIdToken = 'google:back@gmail.example';
          await _open(tester, locale, backend: backend);

          await tapGoogle(tester);

          expect(find.byKey(const Key('home-name')), findsOneWidget);
        });

        testWidgets("closing Google's picker is not an error", (tester) async {
          final backend = FakeBackend();
          backend.google
            ..isEnabled = true
            ..nextIdToken = null;
          await _open(tester, locale, backend: backend);

          await tapGoogle(tester);

          expect(backend.google.signInCalls, 1);
          expect(backend.googleTokens, isEmpty);
          expect(find.byKey(const Key('auth-error')), findsNothing);
          final button = tester.widget<OutlinedButton>(find.byKey(const Key('google-button')));
          expect(button.onPressed, isNotNull);
        });

        testWidgets('the button is disabled while Google is open', (tester) async {
          final backend = FakeBackend();
          backend.google
            ..isEnabled = true
            ..signInGate = Completer<void>();
          await _open(tester, locale, backend: backend);

          await tester.tap(find.byKey(const Key('google-button')));
          await tester.pump();

          OutlinedButton button() =>
              tester.widget<OutlinedButton>(find.byKey(const Key('google-button')));
          expect(button().onPressed, isNull);
          expect(
            tester.widget<FilledButton>(find.byKey(const Key('submit-button'))).onPressed,
            isNull,
          );
          backend.google.signInGate!.complete();
          await tester.pumpAndSettle();
          expect(find.byType(OnboardingScreen), findsOneWidget);
        });

        for (final (failure, text) in <(AppFailure, String Function(AppLocalizations))>[
          (
            const AppFailure(code: AppErrorCode.googleMisconfigured),
            (l) => l.authErrorGoogleMisconfigured,
          ),
          (
            const AppFailure(code: AppErrorCode.googleInterrupted),
            (l) => l.authErrorGoogleInterrupted,
          ),
          (const AppFailure(code: AppErrorCode.googleUnavailable), (l) => l.authErrorGoogleFailed),
        ]) {
          testWidgets('a device-side ${failure.code.name} failure is shown', (tester) async {
            final backend = FakeBackend();
            backend.google
              ..isEnabled = true
              ..nextFailure = failure;
            final l10n = await _open(tester, locale, backend: backend);

            await tapGoogle(tester);

            expect(find.text(text(l10n)), findsOneWidget);
            expect(find.byType(SignInScreen), findsOneWidget);
          });
        }

        for (final (code, text) in <(AppErrorCode, String Function(AppLocalizations))>[
          (AppErrorCode.googleTokenInvalid, (l) => l.authErrorGoogleFailed),
          (AppErrorCode.googleEmailUnverified, (l) => l.authErrorGoogleEmailUnverified),
          (AppErrorCode.googleSignInDisabled, (l) => l.authErrorGoogleDisabled),
          (AppErrorCode.googleAccountConflict, (l) => l.authErrorGoogleConflict),
          (AppErrorCode.network, (l) => l.errorNetwork),
        ]) {
          testWidgets('the API answer ${code.name} is shown', (tester) async {
            final backend = FakeBackend()..failNext = AppFailure(code: code);
            backend.google.isEnabled = true;
            final l10n = await _open(tester, locale, backend: backend);

            await tapGoogle(tester);

            expect(find.text(text(l10n)), findsOneWidget);
            expect(find.byType(SignInScreen), findsOneWidget);
          });
        }

        testWidgets('on the web Google draws its button and its token signs in', (tester) async {
          final backend = FakeBackend();
          backend.google
            ..isEnabled = true
            ..supportsButtonTap = false;
          await _open(tester, locale, backend: backend);

          expect(find.byKey(const Key('google-button')), findsNothing);
          expect(find.byKey(const Key('google-web-button')), findsOneWidget);
          // Google's button is localized like the app.
          expect(find.byKey(ValueKey('fake-gis-button-$lang')), findsOneWidget);

          backend.google.emitWebToken('google:web@gmail.example');
          await tester.pumpAndSettle();

          expect(backend.googleTokens, ['google:web@gmail.example']);
          expect(find.byType(OnboardingScreen), findsOneWidget);
        });

        testWidgets("a failure of Google's web button is shown", (tester) async {
          final backend = FakeBackend();
          backend.google
            ..isEnabled = true
            ..supportsButtonTap = false;
          final l10n = await _open(tester, locale, backend: backend);

          backend.google.emitWebError(const AppFailure(code: AppErrorCode.googleMisconfigured));
          await tester.pumpAndSettle();
          expect(find.text(l10n.authErrorGoogleMisconfigured), findsOneWidget);

          backend.google.emitWebError(StateError('popup blocked'));
          await tester.pumpAndSettle();
          expect(find.text(l10n.authErrorGoogleFailed), findsOneWidget);
        });
      });

      testWidgets('an empty form shows field errors and sends nothing', (tester) async {
        final backend = FakeBackend();
        final l10n = await _open(tester, locale, backend: backend);

        await _tapSubmit(tester);

        expect(find.text(l10n.authEmailInvalid), findsOneWidget);
        expect(find.text(l10n.authPasswordTooShort), findsOneWidget);
        expect(backend.accounts, isEmpty);
        expect(find.byType(SignInScreen), findsOneWidget);
      });

      testWidgets('a too long password is rejected before sending', (tester) async {
        final l10n = await _open(tester, locale);

        await _fill(tester, email: 'a@lamma.example', password: 'x' * 73);
        await _tapSubmit(tester);

        expect(find.text(l10n.authPasswordTooLong), findsOneWidget);
      });

      testWidgets('the password can be shown and hidden', (tester) async {
        final l10n = await _open(tester, locale);
        TextField field() => tester.widget<TextField>(
          find.descendant(
            of: find.byKey(const Key('password-field')),
            matching: find.byType(TextField),
          ),
        );

        expect(field().obscureText, isTrue);
        await tester.tap(find.byTooltip(l10n.authShowPassword));
        await tester.pump();
        expect(field().obscureText, isFalse);
        await tester.tap(find.byTooltip(l10n.authHidePassword));
        await tester.pump();
        expect(field().obscureText, isTrue);
      });

      testWidgets('a wrong password shows the server error and stays', (tester) async {
        final backend = FakeBackend()..seed(email: 'a@lamma.example', password: 'right-password');
        final l10n = await _open(tester, locale, backend: backend);

        await _fill(tester, email: 'a@lamma.example', password: 'wrong-password');
        await _tapSubmit(tester);

        expect(find.text(l10n.authErrorInvalidCredentials), findsOneWidget);
        expect(find.byType(SignInScreen), findsOneWidget);
      });

      testWidgets('typing clears the error', (tester) async {
        final backend = FakeBackend()..seed(email: 'a@lamma.example', password: 'right-password');
        final l10n = await _open(tester, locale, backend: backend);
        await _fill(tester, email: 'a@lamma.example', password: 'wrong-password');
        await _tapSubmit(tester);
        expect(find.text(l10n.authErrorInvalidCredentials), findsOneWidget);

        await tester.enterText(find.byKey(const Key('password-field')), 'right-passwor');
        await tester.pump();

        expect(find.text(l10n.authErrorInvalidCredentials), findsNothing);
      });

      testWidgets('network and rate-limit failures have their own messages', (tester) async {
        final backend = FakeBackend()..seed(email: 'a@lamma.example', password: 'right-password');
        final l10n = await _open(tester, locale, backend: backend);
        await _fill(tester, email: 'a@lamma.example', password: 'right-password');

        backend.failNext = const AppFailure(code: AppErrorCode.network);
        await _tapSubmit(tester);
        expect(find.text(l10n.errorNetwork), findsOneWidget);

        backend.failNext = const AppFailure(code: AppErrorCode.rateLimited);
        await _tapSubmit(tester);
        expect(find.text(l10n.authErrorRateLimited), findsOneWidget);

        backend.failNext = const AppFailure(code: AppErrorCode.internalError);
        await _tapSubmit(tester);
        expect(find.text(l10n.errorGeneric), findsOneWidget);
      });

      testWidgets('signing in as a returning player lands on Home', (tester) async {
        final backend =
            FakeBackend()
              ..seed(email: 'a@lamma.example', password: 'right-password', username: 'a_player');
        await _open(tester, locale, backend: backend);

        await _fill(tester, email: 'a@lamma.example', password: 'right-password');
        await _tapSubmit(tester);

        expect(find.byType(SignInScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('the toggle switches to sign-up and a new account lands on onboarding', (
        tester,
      ) async {
        final backend = FakeBackend();
        final l10n = await _open(tester, locale, backend: backend);

        await _tapToggle(tester);
        expect(find.widgetWithText(FilledButton, l10n.authSignUpAction), findsOneWidget);
        expect(find.text(l10n.authSignInLink), findsOneWidget);

        await _fill(tester, email: 'new@lamma.example', password: 'pw-12345678');
        await _tapSubmit(tester);

        expect(backend.accounts.keys, ['new@lamma.example']);
        expect(find.byType(OnboardingScreen), findsOneWidget);
      });

      testWidgets('sign-up with a used email shows "already an account"', (tester) async {
        final backend = FakeBackend()..seed(email: 'used@lamma.example', password: 'pw-12345678');
        final l10n = await _open(tester, locale, backend: backend);
        await _tapToggle(tester);

        await _fill(tester, email: 'used@lamma.example', password: 'pw-12345678');
        await _tapSubmit(tester);

        expect(find.text(l10n.authErrorEmailTaken), findsOneWidget);
      });

      testWidgets('toggling back to sign-in works', (tester) async {
        final l10n = await _open(tester, locale);
        await _tapToggle(tester);

        await _tapToggle(tester);

        expect(find.widgetWithText(FilledButton, l10n.authSignInAction), findsOneWidget);
      });
    });
  }
}
