import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/profile/presentation/profile_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('profile placeholder signs the player out (${locale.languageCode})', (
      tester,
    ) async {
      final l10n = lookupAppLocalizations(locale);
      final backend =
          FakeBackend()
            ..seed(email: 'nour@lamma.example', password: 'pw-12345678', username: 'nour');
      final store = MemorySecureStore();
      final stored = store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
      await tester.pumpLammaApp(deviceLocale: locale, backend: backend, store: store);
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(OutlinedButton, l10n.screenProfile));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text(l10n.profileSignedInAs('nour')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sign-out-button')));
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(store.values, isEmpty, reason: 'the refresh token is forgotten');
      expect(backend.loggedOut, hasLength(greaterThanOrEqualTo(1)));
      expect(backend.loggedOut.contains(stored), isFalse, reason: 'it was rotated on restore');
    });
  }

  test('the profile route is /profile', () {
    expect(AppRoutes.profile, '/profile');
  });
}
