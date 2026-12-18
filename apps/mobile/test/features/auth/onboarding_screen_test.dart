import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/onboarding_controller.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/presentation/onboarding_screen.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';

/// Opens the app signed in as a brand-new account (no username yet).
Future<({AppLocalizations l10n, FakeBackend backend})> _open(
  WidgetTester tester,
  Locale locale, {
  String email = 'mahmoud@lamma.example',
}) async {
  final backend = FakeBackend();
  final account = backend.seed(email: email, password: 'pw-12345678');
  expect(account.needsOnboarding, isTrue);
  final store = MemorySecureStore();
  store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
  await tester.pumpLammaApp(deviceLocale: locale, backend: backend, store: store);
  await tester.pumpAndSettle();
  return (l10n: lookupAppLocalizations(locale), backend: backend);
}

String _status(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('username-status'))).data!;

Future<void> _type(WidgetTester tester, String username) async {
  await tester.enterText(find.byKey(const Key('username-field')), username);
  await tester.pump(usernameDebounce);
  await tester.pumpAndSettle();
}

FilledButton _continue(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const Key('onboarding-continue')));

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final lang = locale.languageCode;

    group('onboarding screen ($lang)', () {
      testWidgets('shows the prototype layout with the pre-filled, available name', (tester) async {
        final (:l10n, backend: _) = await _open(tester, locale);

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.text(l10n.onboardingStep), findsOneWidget);
        expect(find.text(l10n.onboardingTitle), findsOneWidget);
        expect(find.text(l10n.onboardingSubtitle), findsOneWidget);
        expect(find.text(l10n.usernameLabel), findsOneWidget);
        expect(find.text(l10n.displayNameLabel), findsOneWidget);
        expect(find.text(l10n.usernameRules), findsOneWidget);
        expect(find.text(l10n.usernameSuggestions), findsOneWidget);
        expect(find.byKey(const Key('suggestion-mahmoud.estim')), findsOneWidget);
        expect(find.byKey(const Key('suggestion-mahmoud_10')), findsOneWidget);
        expect(find.text('mahmoud'), findsOneWidget);
        expect(_status(tester), l10n.usernameAvailable);
        expect(_continue(tester).onPressed, isNotNull);
        expect(
          directionAt(tester, find.byType(OnboardingScreen)),
          lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        // The username is Latin text: always left-to-right, with the @ prefix.
        final field = tester.widget<TextField>(find.byKey(const Key('username-field')));
        expect(field.textDirection, TextDirection.ltr);
        expect(find.text('@'), findsOneWidget);
      });

      testWidgets('an invalid name is flagged instantly and blocks Continue', (tester) async {
        final (:l10n, :backend) = await _open(tester, locale);
        backend.availabilityQueries.clear();

        await _type(tester, 'no spaces!');

        expect(_status(tester), l10n.usernameInvalid);
        expect(_continue(tester).onPressed, isNull);
        expect(backend.availabilityQueries, isEmpty, reason: 'no request for a malformed name');
      });

      testWidgets('a taken name is flagged and blocks Continue', (tester) async {
        final (:l10n, backend: _) = await _open(tester, locale);

        await _type(tester, 'taken_one');

        expect(_status(tester), l10n.usernameTaken);
        expect(_continue(tester).onPressed, isNull);
      });

      testWidgets('a reserved name is flagged', (tester) async {
        final (:l10n, backend: _) = await _open(tester, locale);

        await _type(tester, 'admin');

        expect(_status(tester), l10n.usernameReserved);
      });

      testWidgets('clearing the field hides the status', (tester) async {
        await _open(tester, locale);

        await _type(tester, '');

        expect(find.byKey(const Key('username-status')), findsNothing);
      });

      testWidgets('shows "checking" until the debounce passed and the answer arrived', (
        tester,
      ) async {
        final (:l10n, backend: _) = await _open(tester, locale);

        await tester.enterText(find.byKey(const Key('username-field')), 'brand_new');
        await tester.pump();
        expect(_status(tester), l10n.usernameChecking);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await tester.pump(usernameDebounce);
        await tester.pumpAndSettle();
        expect(_status(tester), l10n.usernameAvailable);
      });

      testWidgets('a failed check says so', (tester) async {
        final (:l10n, :backend) = await _open(tester, locale);
        backend.failNext = const AppFailure(code: AppErrorCode.network);

        await _type(tester, 'brand_new');

        expect(_status(tester), l10n.usernameCheckFailed);
        expect(_continue(tester).onPressed, isNull);
      });

      testWidgets('tapping a suggestion fills the field and checks it', (tester) async {
        final (:l10n, backend: _) = await _open(tester, locale);

        await tester.tap(find.byKey(const Key('suggestion-mahmoud.estim')));
        await tester.pump(usernameDebounce);
        await tester.pumpAndSettle();

        expect(find.text('mahmoud.estim'), findsOneWidget);
        expect(_status(tester), l10n.usernameAvailable);
        // The chip for the name now in the field disappears.
        expect(find.byKey(const Key('suggestion-mahmoud.estim')), findsNothing);
      });

      testWidgets('an empty display name shows an error and blocks Continue', (tester) async {
        final (:l10n, backend: _) = await _open(tester, locale);

        await tester.enterText(find.byKey(const Key('display-name-field')), '  ');
        await tester.pump();

        expect(find.text(l10n.displayNameRequired), findsOneWidget);
        expect(_continue(tester).onPressed, isNull);
      });

      testWidgets('Continue saves the profile and lands on Home', (tester) async {
        final (:l10n, :backend) = await _open(tester, locale);
        await tester.enterText(find.byKey(const Key('display-name-field')), 'محمود');
        await tester.pump();

        await tester.tap(find.byKey(const Key('onboarding-continue')));
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsNothing);
        expect(find.byType(HomeScreen), findsOneWidget);
        final saved = backend.accounts['mahmoud@lamma.example']!.me;
        expect(saved.username, 'mahmoud');
        expect(saved.displayName, 'محمود');
      });

      testWidgets('a name claimed meanwhile is reported and the player stays', (tester) async {
        final (:l10n, :backend) = await _open(tester, locale);
        backend.takenUsernames.add('mahmoud');

        await tester.tap(find.byKey(const Key('onboarding-continue')));
        await tester.pumpAndSettle();

        expect(find.byType(OnboardingScreen), findsOneWidget);
        expect(find.byKey(const Key('onboarding-error')), findsOneWidget);
        expect(_status(tester), l10n.usernameTaken);
      });

      testWidgets('a server failure while saving shows a message', (tester) async {
        final (:l10n, :backend) = await _open(tester, locale);
        backend.failNext = const AppFailure(code: AppErrorCode.network);

        await tester.tap(find.byKey(const Key('onboarding-continue')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.errorNetwork), findsOneWidget);
        expect(_continue(tester).onPressed, isNotNull);
      });

      testWidgets('a too-short email name starts empty but still offers suggestions', (
        tester,
      ) async {
        await _open(tester, locale, email: 'x@lamma.example');

        expect(find.byKey(const Key('username-status')), findsNothing);
        expect(find.byKey(const Key('suggestion-x.estim')), findsOneWidget);
        expect(_continue(tester).onPressed, isNull);
      });
    });
  }
}
