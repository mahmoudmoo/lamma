import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import 'friends_test_helpers.dart';

/// The LAM-52 journey on one shared backend: A finds B and asks, B accepts, A sees B online.
///
/// Mobile CI has no API server, so the backend is the in-memory one, and the socket events that
/// the server would send are played through the fake socket of whoever is signed in.
void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('A adds B, B accepts, A sees B online (${locale.languageCode})', (tester) async {
      final l10n = lookupAppLocalizations(locale);
      final backend = FakeBackend();
      final karim = backend.seed(
        email: 'karim@lamma.example',
        password: 'pw',
        username: 'karim',
        displayName: 'Karim',
      );
      final nour = backend.seed(
        email: 'nour@lamma.example',
        password: 'pw',
        username: 'nour',
        displayName: 'Nour',
      );

      // A (Nour) searches for B and sends a request.
      await pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);
      await openFriends(tester);
      await openTab(tester, 'search');
      await tester.enterText(find.byKey(const Key('friend-search-field')), 'kar');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('add-${karim.id}')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.friendsRequestSent('Karim')), findsOneWidget);
      expect(backend.friendsApi.hasRequest(nour, karim), isTrue);

      // B (Karim) opens the app: the badge counts the request, and B accepts it.
      await pumpSignedIn(tester, backend: backend, email: 'karim@lamma.example', locale: locale);
      expect(find.byKey(const Key('friends-nav-badge')), findsOneWidget);
      await openFriends(tester);
      await openTab(tester, 'requests');
      await tester.tap(find.byKey(const ValueKey('accept-request-1')));
      await tester.pumpAndSettle();
      expect(find.text(l10n.friendsNowFriends('Nour')), findsOneWidget);
      expect(backend.friendsApi.areFriends(nour, karim), isTrue);

      // A is back; the server tells A's socket that B is online.
      await pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);
      backend.sockets.last.serverSends('presence:update', {'userId': karim.id, 'status': 'ONLINE'});
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('online-${karim.id}')), findsOneWidget);

      await openFriends(tester);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('friend-${karim.id}')),
          matching: find.textContaining(l10n.presenceOnline),
        ),
        findsOneWidget,
      );
    });
  }
}
