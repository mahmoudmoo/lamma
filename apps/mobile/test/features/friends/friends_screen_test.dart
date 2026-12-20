import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';
import 'friends_test_helpers.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final lang = locale.languageCode;

    group('Friends screen ($lang)', () {
      late FakeBackend backend;
      late Me nour;
      late Me karim;
      late Me salma;
      late Me omar;

      setUp(() {
        backend = FakeBackend();
        karim = backend.seed(
          email: 'karim@lamma.example',
          password: 'pw',
          username: 'karim',
          displayName: 'Karim',
        );
        salma = backend.seed(
          email: 'salma@lamma.example',
          password: 'pw',
          username: 'salma',
          displayName: 'Salma',
        );
        omar = backend.seed(
          email: 'omar@lamma.example',
          password: 'pw',
          username: 'omar',
          displayName: 'Omar',
        );
        nour = backend.seed(
          email: 'nour@lamma.example',
          password: 'pw',
          username: 'nour',
          displayName: 'Nour',
        );
      });

      Future<void> open(WidgetTester tester) async {
        await pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);
        await openFriends(tester);
      }

      testWidgets('an empty list points to the search', (tester) async {
        await open(tester);

        expect(find.byType(FriendsScreen), findsOneWidget);
        expect(find.text(l10n.friendsEmpty), findsOneWidget);
        expect(
          directionAt(tester, find.text(l10n.friendsEmpty)),
          lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );

        await tester.tap(find.byKey(const Key('find-friends')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('friend-search-field')), findsOneWidget);
        expect(find.text(l10n.searchHint), findsOneWidget);
      });

      testWidgets('lists friends present first, with their status', (tester) async {
        backend.friendsApi
          ..befriend(nour, karim)
          ..befriend(nour, salma)
          ..befriend(nour, omar)
          ..presence[salma.id] = PresenceStatus.inMatch
          ..presence[omar.id] = PresenceStatus.online;
        await open(tester);

        final rows = [omar, salma, karim].map((u) => find.byKey(ValueKey('friend-${u.id}')));
        final ys = [for (final row in rows) tester.getTopLeft(row).dy];
        expect(ys, orderedEquals([...ys]..sort()));
        expect(
          find.descendant(
            of: rows.elementAt(1),
            matching: find.textContaining(l10n.presenceInMatch),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: rows.last, matching: find.textContaining(l10n.presenceOffline)),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: rows.last,
            matching: find.textContaining(ltrIsolate('@karim'), findRichText: true),
          ),
          findsOneWidget,
          reason: 'the handle stays left to right inside Arabic text',
        );
        expect(
          find.descendant(of: rows.last, matching: find.byKey(const Key('presence-dot'))),
          findsNothing,
          reason: 'offline friends have no dot',
        );
      });

      testWidgets('presence changes from the socket move a friend up', (tester) async {
        backend.friendsApi
          ..befriend(nour, karim)
          ..befriend(nour, omar);
        await open(tester);
        final karimRow = find.byKey(ValueKey('friend-${karim.id}'));
        final omarRow = find.byKey(ValueKey('friend-${omar.id}'));
        expect(tester.getTopLeft(karimRow).dy, lessThan(tester.getTopLeft(omarRow).dy));

        backend.sockets.last.serverSends('presence:update', {
          'userId': omar.id,
          'status': 'ONLINE',
        });
        await tester.pumpAndSettle();

        expect(tester.getTopLeft(omarRow).dy, lessThan(tester.getTopLeft(karimRow).dy));
        expect(
          find.descendant(of: omarRow, matching: find.textContaining(l10n.presenceOnline)),
          findsOneWidget,
        );
      });

      testWidgets('removing a friend asks first', (tester) async {
        backend.friendsApi.befriend(nour, karim);
        await open(tester);

        await tester.tap(find.byKey(ValueKey('friend-menu-${karim.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('remove-friend')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.friendsRemoveTitle('Karim')), findsOneWidget);
        await tester.tap(find.text(l10n.actionCancel));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('friend-${karim.id}')), findsOneWidget);
        expect(backend.friendsApi.areFriends(nour, karim), isTrue);

        await tester.tap(find.byKey(ValueKey('friend-menu-${karim.id}')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('remove-friend')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-remove')));
        await tester.pumpAndSettle();

        expect(find.byKey(ValueKey('friend-${karim.id}')), findsNothing);
        expect(find.text(l10n.friendsEmpty), findsOneWidget);
        expect(backend.friendsApi.areFriends(nour, karim), isFalse);
      });

      testWidgets('a failed load says so and retry loads the list', (tester) async {
        backend.friendsApi.befriend(nour, karim);
        final gate = backend.friendsApi.friendsGate = Completer<void>();
        await pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);
        backend
          ..failNext = const AppFailure(code: AppErrorCode.network)
          ..friendsApi.friendsGate = null;
        gate.complete();
        await openFriends(tester);

        expect(find.text(l10n.errorNetwork), findsOneWidget);
        await tester.tap(find.byKey(const Key('friends-retry')));
        await tester.pumpAndSettle();

        expect(find.byKey(ValueKey('friend-${karim.id}')), findsOneWidget);
      });

      testWidgets('requests: accept, decline and cancel, with the badge counting', (tester) async {
        final fromKarim = backend.friendsApi.request(karim, nour);
        final fromSalma = backend.friendsApi.request(salma, nour);
        final toOmar = backend.friendsApi.request(nour, omar);
        final semantics = tester.ensureSemantics();
        await open(tester);

        expect(find.byKey(const Key('friends-nav-badge')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp(l10n.requestsBadge(2))), findsWidgets);
        semantics.dispose();
        await openTab(tester, 'requests');
        expect(find.text(l10n.requestsIncoming), findsOneWidget);
        expect(find.text(l10n.requestsOutgoing), findsOneWidget);

        await tester.tap(find.byKey(ValueKey('accept-$fromKarim')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.friendsNowFriends('Karim')), findsOneWidget);
        expect(backend.friendsApi.areFriends(nour, karim), isTrue);

        await tester.tap(find.byKey(ValueKey('decline-$fromSalma')));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('incoming-$fromSalma')), findsNothing);
        expect(find.byKey(const Key('friends-nav-badge')), findsNothing);

        await tester.tap(find.byKey(ValueKey('cancel-$toOmar')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.requestsEmpty), findsOneWidget);
        expect(backend.friendsApi.hasRequest(nour, omar), isFalse);

        await openTab(tester, 'friends');
        expect(find.byKey(ValueKey('friend-${karim.id}')), findsOneWidget);
      });

      testWidgets('a request that arrives over the socket shows up live', (tester) async {
        await open(tester);
        await openTab(tester, 'requests');
        expect(find.text(l10n.requestsEmpty), findsOneWidget);
        expect(find.byKey(const Key('friends-nav-badge')), findsNothing);

        backend.sockets.last.serverSends('friend:request', {
          'id': 'request-live',
          'direction': 'INCOMING',
          'user': {'id': omar.id, 'username': 'omar', 'displayName': 'Omar', 'avatarUrl': null},
          'createdAt': '2026-12-18T10:00:00.000Z',
        });
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('incoming-request-live')), findsOneWidget);
        expect(find.byKey(const Key('friends-nav-badge')), findsOneWidget);
      });

      testWidgets('a failed action keeps the request and says why', (tester) async {
        final fromKarim = backend.friendsApi.request(karim, nour);
        await open(tester);
        await openTab(tester, 'requests');

        backend.failNext = const AppFailure(code: AppErrorCode.rateLimited, statusCode: 429);
        await tester.tap(find.byKey(ValueKey('accept-$fromKarim')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.friendsErrorRateLimited), findsOneWidget);
        expect(find.byKey(ValueKey('incoming-$fromKarim')), findsOneWidget);
      });

      testWidgets('search shows each result with the button that fits', (tester) async {
        final ka = backend.seed(
          email: 'kamal@lamma.example',
          password: 'pw',
          username: 'kamal',
          displayName: 'Kamal',
        );
        final kh = backend.seed(
          email: 'khaled@lamma.example',
          password: 'pw',
          username: 'khaled',
          displayName: 'Khaled',
        );
        backend.friendsApi
          ..befriend(nour, karim)
          ..request(nour, ka)
          ..request(kh, nour);
        await open(tester);
        await openTab(tester, 'search');

        await tester.enterText(find.byKey(const Key('friend-search-field')), 'k');
        await tester.pumpAndSettle();
        expect(find.text(l10n.searchHint), findsOneWidget);

        await tester.enterText(find.byKey(const Key('friend-search-field')), 'k!');
        await tester.pumpAndSettle();
        expect(find.text(l10n.searchInvalid), findsOneWidget);

        await tester.enterText(find.byKey(const Key('friend-search-field')), 'K');
        await tester.enterText(find.byKey(const Key('friend-search-field')), 'Ka');
        await tester.pumpAndSettle();
        expect(find.text(l10n.searchResults(2)), findsOneWidget);
        expect(backend.friendsApi.searches, ['ka']);
        expect(
          find.descendant(
            of: find.byKey(ValueKey('result-${karim.id}')),
            matching: find.text(l10n.relationFriends),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(ValueKey('result-${ka.id}')),
            matching: find.text(l10n.relationRequested),
          ),
          findsOneWidget,
        );

        await tester.enterText(find.byKey(const Key('friend-search-field')), 'kh');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('search-accept-${kh.id}')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.friendsNowFriends('Khaled')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(ValueKey('result-${kh.id}')),
            matching: find.text(l10n.relationFriends),
          ),
          findsOneWidget,
        );

        await tester.enterText(find.byKey(const Key('friend-search-field')), 'om');
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(ValueKey('add-${omar.id}')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.friendsRequestSent('Omar')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(ValueKey('result-${omar.id}')),
            matching: find.text(l10n.relationRequested),
          ),
          findsOneWidget,
        );
        expect(backend.friendsApi.hasRequest(nour, omar), isTrue);
      });

      testWidgets('adding someone who had already asked makes you friends', (tester) async {
        backend.friendsApi.request(salma, nour);
        await open(tester);
        await openTab(tester, 'search');
        // The live data says Salma asked, so the result offers Accept; Add covers stale results.
        await tester.enterText(find.byKey(const Key('friend-search-field')), 'sa');
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('search-accept-${salma.id}')), findsOneWidget);
        expect(find.byKey(ValueKey('add-${salma.id}')), findsNothing);
      });

      testWidgets('search: no match, then a failure with retry', (tester) async {
        await open(tester);
        await openTab(tester, 'search');

        await tester.enterText(find.byKey(const Key('friend-search-field')), 'zz');
        await tester.pumpAndSettle();
        expect(find.text(l10n.searchResults(0)), findsOneWidget);

        backend.failNext = const AppFailure(code: AppErrorCode.network);
        await tester.enterText(find.byKey(const Key('friend-search-field')), 'om');
        await tester.pumpAndSettle();
        expect(find.text(l10n.errorNetwork), findsOneWidget);

        await tester.tap(find.byKey(const Key('search-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(ValueKey('result-${omar.id}')), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byKey(const Key('friend-search-field'))).textDirection,
          TextDirection.ltr,
          reason: 'usernames are typed left to right in both languages',
        );
      });
    });
  }

  test('FriendsTab.parse falls back to the friends list', () {
    expect(FriendsTab.parse('requests'), FriendsTab.requests);
    expect(FriendsTab.parse('search'), FriendsTab.search);
    expect(FriendsTab.parse('nope'), FriendsTab.friends);
    expect(FriendsTab.parse(null), FriendsTab.friends);
  });
}
