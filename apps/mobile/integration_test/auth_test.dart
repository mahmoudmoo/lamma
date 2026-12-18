import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'support/memory_secure_store.dart';
import 'support/pump_until.dart';
import 'support/test_app.dart';

/// LAM-49 journey, in the real app on Chrome against the real API and Postgres:
/// sign up → onboarding (live username check) → Home → relaunch stays signed in → sign out →
/// sign in again.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in const [Locale('en'), Locale('ar', 'EG')]) {
    final l10n = lookupAppLocalizations(locale);

    testWidgets(
      'a new player signs up, picks a username and lands on Home (${locale.languageCode})',
      (tester) async {
        // Unique per run: the database is shared by every journey in the run.
        final stamp = DateTime.now().microsecondsSinceEpoch;
        final email = 'it${locale.languageCode}$stamp@lamma.example';
        final username = 'it_${locale.languageCode}_${stamp % 100000000}';
        const password = 'a-long-test-password';
        final store = MemorySecureStore();

        await TestApp.launch(tester, deviceLocale: locale, store: store);
        expect(find.widgetWithText(FilledButton, l10n.authSignInAction), findsOneWidget);

        // Sign up.
        // The screen scrolls on short phones; the toggle sits at the bottom.
        await tester.ensureVisible(find.byKey(const Key('auth-mode-toggle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('auth-mode-toggle')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('email-field')), email);
        await tester.enterText(find.byKey(const Key('password-field')), password);
        await tester.tap(find.byKey(const Key('submit-button')));

        // Onboarding: the real API answers the live availability check.
        await pumpUntilFound(tester, find.text(l10n.onboardingTitle));
        // Let the page transition finish: a field of a route that is still sliding in cannot take focus.
        await tester.pump(const Duration(seconds: 1));
        await tester.enterText(find.byKey(const Key('username-field')), 'admin');
        await pumpUntilFound(tester, find.text(l10n.usernameReserved));
        await tester.enterText(find.byKey(const Key('username-field')), username);
        await pumpUntilFound(tester, find.text(l10n.usernameAvailable));
        await tester.enterText(find.byKey(const Key('display-name-field')), 'Integration Player');
        await tester.pump();
        await tester.tap(find.byKey(const Key('onboarding-continue')));

        // Home.
        await pumpUntilFound(tester, find.widgetWithText(AppBar, l10n.screenHome));

        // Closing and reopening the app restores the session from the stored refresh token.
        await TestApp.launch(tester, deviceLocale: locale, store: store);
        await pumpUntilFound(tester, find.widgetWithText(AppBar, l10n.screenHome));

        // Sign out from the profile placeholder.
        await tester.tap(find.widgetWithText(OutlinedButton, l10n.screenProfile));
        await tester.pumpAndSettle();
        expect(find.text(l10n.profileSignedInAs(username)), findsOneWidget);
        await tester.tap(find.byKey(const Key('sign-out-button')));
        await pumpUntilFound(tester, find.widgetWithText(FilledButton, l10n.authSignInAction));

        // Sign in again with the same credentials: straight to Home, onboarding is done.
        await tester.enterText(find.byKey(const Key('email-field')), email);
        await tester.enterText(find.byKey(const Key('password-field')), password);
        await tester.tap(find.byKey(const Key('submit-button')));
        await pumpUntilFound(tester, find.widgetWithText(AppBar, l10n.screenHome));
      },
    );
  }

  testWidgets('a wrong password is refused by the real API', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await TestApp.launch(tester);

    await tester.enterText(find.byKey(const Key('email-field')), 'nobody@lamma.example');
    await tester.enterText(find.byKey(const Key('password-field')), 'not-the-password');
    await tester.tap(find.byKey(const Key('submit-button')));

    await pumpUntilFound(tester, find.text(l10n.authErrorInvalidCredentials));
  });
}
