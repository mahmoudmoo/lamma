import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';
import '../friends/friends_test_helpers.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final lang = locale.languageCode;

    group('Home ($lang)', () {
      late FakeBackend backend;
      late Me nour;
      late Me salma;
      late Me omar;

      setUp(() {
        backend = FakeBackend();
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
          displayName: 'Nour Adel',
        );
      });

      Future<void> open(WidgetTester tester) =>
          pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);

      testWidgets('greets the player; a card opens a room, a code joins one; nobody online yet', (
        tester,
      ) async {
        backend.friendsApi.befriend(nour, omar);
        await open(tester);

        expect(find.byKey(const Key('home-name')), findsOneWidget);
        expect(find.text('Nour Adel'), findsOneWidget);
        expect(find.text('N'), findsOneWidget, reason: 'the initial avatar');
        expect(find.text(l10n.homeNoInvites), findsOneWidget);
        expect(find.byKey(const Key('home-play-ESTIMATION')), findsOneWidget);
        expect(find.byKey(const Key('home-play-TARNEEB')), findsOneWidget);
        expect(
          tester.widget<OutlinedButton>(find.byKey(const Key('home-join-code'))).onPressed,
          isNotNull,
        );
        expect(find.text(l10n.homeNoFriendsOnline), findsOneWidget);
        expect(find.byKey(ValueKey('online-${omar.id}')), findsNothing);
        expect(
          directionAt(tester, find.byKey(const Key('home-name'))),
          lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
      });

      testWidgets('the strip shows friends who are online, and follows the socket', (tester) async {
        backend.friendsApi
          ..befriend(nour, omar)
          ..befriend(nour, salma)
          ..presence[salma.id] = PresenceStatus.inMatch;
        await open(tester);

        expect(find.byKey(ValueKey('online-${salma.id}')), findsOneWidget);
        expect(find.byKey(ValueKey('online-${omar.id}')), findsNothing);
        expect(find.text(l10n.homeBusyLegend), findsOneWidget);

        backend.sockets.last
          ..serverSends('presence:update', {'userId': omar.id, 'status': 'ONLINE'})
          ..serverSends('presence:update', {'userId': salma.id, 'status': 'OFFLINE'});
        await tester.pumpAndSettle();

        expect(find.byKey(ValueKey('online-${omar.id}')), findsOneWidget);
        expect(find.byKey(ValueKey('online-${salma.id}')), findsNothing);
        expect(
          find.descendant(
            of: find.byKey(ValueKey('online-${omar.id}')),
            matching: find.byKey(const Key('presence-dot')),
          ),
          findsOneWidget,
        );
      });

      testWidgets('"Add" opens the search, "See all" opens the friends list', (tester) async {
        await open(tester);

        Future<void> tap(String key) async {
          await tester.ensureVisible(find.byKey(Key(key)));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(Key(key)));
          await tester.pumpAndSettle();
        }

        await tap('home-add-friend');
        expect(find.byType(FriendsScreen), findsOneWidget);
        expect(find.byKey(const Key('friend-search-field')), findsOneWidget);

        await tap('nav-home');
        await tap('home-see-all');
        expect(find.byType(FriendsScreen), findsOneWidget);
        expect(find.text(l10n.friendsEmpty), findsOneWidget);
      });
    });
  }
}
