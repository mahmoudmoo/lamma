import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/features/auth/data/google_auth_client.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'support/memory_secure_store.dart';
import 'support/pump_until.dart';
import 'support/test_app.dart';

/// Stands in for Google's account picker only (Standards §7: no real Google sign-in in tests). It
/// returns the unsigned test token that the API's fake verifier accepts
/// (`GOOGLE_TOKEN_VERIFIER=fake`, set by `pnpm mobile:integration` and refused outside
/// NODE_ENV=test). Everything after the picker is real: `POST /auth/google`, Postgres, the
/// session, the router.
class _PickerStandIn implements GoogleAuthClient {
  _PickerStandIn(this.email, this.subject);

  final String email;
  final String subject;

  @override
  bool get isEnabled => true;

  // Our own button on every platform, so the journey can tap it in Chrome too.
  @override
  bool get supportsButtonTap => true;

  @override
  Future<String?> signIn() async {
    final claims = {
      'sub': subject,
      'email': email,
      'email_verified': true,
      'name': 'Google Player',
    };
    return 'fake-google.${base64Url.encode(utf8.encode(jsonEncode(claims))).replaceAll('=', '')}';
  }

  @override
  Stream<String> get idTokens => const Stream.empty();

  @override
  Widget webButton({required String locale}) => const SizedBox.shrink();

  @override
  Future<void> signOut() async {}
}

/// LAM-48 journey: Continue with Google → onboarding (first time) → Home; sign out; Continue with
/// Google again → straight to Home (the account is found by its Google `sub`).
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final locale in const [Locale('en'), Locale('ar', 'EG')]) {
    final l10n = lookupAppLocalizations(locale);

    testWidgets('a new Google player onboards, and comes back to Home (${locale.languageCode})', (
      tester,
    ) async {
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final google = _PickerStandIn('g${locale.languageCode}$stamp@gmail.example', 'sub-$stamp');
      final username = 'g_${locale.languageCode}_${stamp % 100000000}';
      final overrides = [googleAuthClientProvider.overrideWithValue(google)];
      final store = MemorySecureStore();

      await TestApp.launch(tester, deviceLocale: locale, store: store, overrides: overrides);
      await tester.tap(find.byKey(const Key('google-button')));

      // First time: the real API created the account without a username.
      await pumpUntilFound(tester, find.text(l10n.onboardingTitle));
      await tester.pump(const Duration(seconds: 1));
      // The field starts with a checked suggestion (the email's local part): wait past the
      // debounce so "available" is the answer for the name typed here, not for the suggestion.
      await tester.enterText(find.byKey(const Key('username-field')), username);
      await tester.pump(const Duration(seconds: 1));
      await pumpUntilFound(tester, find.text(l10n.usernameAvailable));
      await tester.enterText(find.byKey(const Key('display-name-field')), 'Google Player');
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('onboarding-continue')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('onboarding-continue')));
      await pumpUntilFound(tester, find.byKey(const Key('home-name')));

      // Sign out, then Continue with Google again: the same account, onboarding already done.
      await tester.tap(find.byKey(const Key('nav-profile')));
      await tester.pumpAndSettle();
      final shown = tester.widget<Text>(find.byKey(const Key('profile-username')));
      expect(shown.data, contains(username));
      await tester.tap(find.byKey(const Key('sign-out-button')));
      await pumpUntilFound(tester, find.byKey(const Key('google-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('google-button')));
      await pumpUntilFound(tester, find.byKey(const Key('home-name')));
    });
  }

  testWidgets('a build without a Google client id shows the button disabled, with the reason', (
    tester,
  ) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    await TestApp.launch(tester);

    final button = tester.widget<OutlinedButton>(find.byKey(const Key('google-button')));
    expect(button.onPressed, isNull);
    expect(find.text(l10n.authGoogleNotConfigured), findsOneWidget);
  });
}
