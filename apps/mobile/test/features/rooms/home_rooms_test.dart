import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../friends/friends_test_helpers.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final lang = locale.languageCode;

    group('Rooms from Home ($lang)', () {
      late FakeBackend backend;
      late Me nour;
      late Me sara;
      late Me omar;

      setUp(() {
        backend = FakeBackend();
        sara = backend.seed(
          email: 'sara@lamma.example',
          password: 'pw',
          username: 'sara',
          displayName: 'Sara',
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
        backend.friendsApi
          ..befriend(nour, sara)
          ..befriend(nour, omar);
      });

      Future<void> signIn(WidgetTester tester) =>
          pumpSignedIn(tester, backend: backend, email: 'nour@lamma.example', locale: locale);

      /// Opens a new room of Estimation.
      Future<void> newRoom(WidgetTester tester) async {
        final card = find.byKey(const Key('home-play-ESTIMATION'));
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        await tester.tap(card);
        // The card shows it is busy for as long as a question is open, so it does not settle.
        for (var i = 0; i < 5; i++) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      testWidgets('pending invitations show on Home; Decline and Join answer them', (tester) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        final omarRoom = backend.rooms.openRoomAs(omar);
        backend.rooms
          ..inviteAs(from: sara, to: nour, roomId: saraRoom)
          ..inviteAs(from: omar, to: nour, roomId: omarRoom);
        await signIn(tester);

        expect(find.text(l10n.homeNoInvites), findsNothing);
        expect(find.text(l10n.homeInviteFromGame('Sara', l10n.gameEstimation)), findsOneWidget);
        expect(find.text(l10n.homeInviteFromGame('Omar', l10n.gameEstimation)), findsOneWidget);
        expect(find.byKey(const Key('invite-banner')), findsNothing, reason: 'not new');

        await tester.tap(find.byKey(Key('invite-decline-$omarRoom')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.homeInviteFromGame('Omar', l10n.gameEstimation)), findsNothing);

        await tester.tap(find.byKey(Key('invite-accept-$saraRoom')));
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.text(l10n.lobbyTitle('Sara')), findsOneWidget);
      });

      testWidgets('an invitation that arrives shows a banner; Later keeps it on Home', (
        tester,
      ) async {
        await signIn(tester);
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
        await tester.pumpAndSettle();

        final banner = find.byKey(const Key('invite-banner'));
        expect(banner, findsOneWidget);
        expect(
          find.descendant(
            of: banner,
            matching: find.text(l10n.homeInviteFromGame('Sara', l10n.gameEstimation)),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const Key('invite-banner-later')));
        await tester.pumpAndSettle();
        expect(banner, findsNothing);
        expect(find.text(l10n.homeInviteFromGame('Sara', l10n.gameEstimation)), findsOneWidget);

        // Answered from Home while a new banner shows: the banner goes too.
        final omarRoom = backend.rooms.openRoomAs(omar);
        backend.rooms.inviteAs(from: omar, to: nour, roomId: omarRoom);
        await tester.pumpAndSettle();
        expect(banner, findsOneWidget);
        await tester.tap(find.byKey(Key('invite-decline-$omarRoom')));
        await tester.pumpAndSettle();
        expect(banner, findsNothing);
      });

      testWidgets('Join on the banner opens the lobby from any screen', (tester) async {
        await signIn(tester);
        await openFriends(tester);
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('invite-banner-join')));
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.byKey(const Key('invite-banner')), findsNothing);
        expect(backend.rooms.lobby(saraRoom).seatOf(nour.id), isNotNull);
      });

      testWidgets('an invitation to a room that filled up says so and goes away', (tester) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
        await signIn(tester);
        backend.rooms.failNext = AppErrorCode.roomFull;

        await tester.tap(find.byKey(Key('invite-accept-$saraRoom')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.roomErrorFull), findsOneWidget);
        expect(find.text(l10n.homeNoInvites), findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('an invitation to a game this version does not have says to update', (
        tester,
      ) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
        await signIn(tester);
        backend.rooms.failNext = AppErrorCode.appUpdateRequired;

        await tester.tap(find.byKey(Key('invite-accept-$saraRoom')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.errorAppUpdateRequired), findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('a failed decline keeps the invitation and says why', (tester) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
        await signIn(tester);
        backend.rooms.failNext = AppErrorCode.rateLimited;

        await tester.tap(find.byKey(Key('invite-decline-$saraRoom')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.authErrorRateLimited), findsOneWidget);
        expect(find.text(l10n.homeInviteFromGame('Sara', l10n.gameEstimation)), findsOneWidget);
      });

      testWidgets('already in another room: leave it and continue, or stay', (tester) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, saraRoom);
        await signIn(tester);

        await newRoom(tester);
        expect(find.text(l10n.roomErrorAlreadyIn), findsOneWidget);
        await tester.tap(find.text(l10n.actionCancel));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(backend.rooms.myRoom?.id, saraRoom);

        await newRoom(tester);
        await tester.tap(find.byKey(const Key('room-leave-other')));
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.text(l10n.lobbyTitle('Nour')), findsOneWidget);
        expect(backend.rooms.lobby(saraRoom).seatOf(nour.id), isNull);
      });

      testWidgets('Dec 31: a game still going shows on Home, and one tap goes back to it', (
        tester,
      ) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, saraRoom);
        backend.rooms.startMatch(saraRoom);
        await signIn(tester);

        expect(find.text(l10n.homeBackGame), findsOneWidget);
        await tester.tap(find.byKey(const Key('home-back-to-game-go')));
        await tester.pump();
        await tester.pump();
        expect(find.byType(TableScreen), findsOneWidget);
      });

      testWidgets('Dec 31: a new room while a game is going offers to go back to it', (
        tester,
      ) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, saraRoom);
        backend.rooms.startMatch(saraRoom);
        await signIn(tester);

        await newRoom(tester);
        expect(find.text(l10n.roomErrorInGame), findsOneWidget);
        await tester.tap(find.byKey(const Key('room-back-to-game')));
        await tester.pump();
        await tester.pump();
        expect(find.byType(TableScreen), findsOneWidget);
      });

      testWidgets('Dec 31: the lobby a finished game left behind does not stop a new room', (
        tester,
      ) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, saraRoom);
        backend.rooms.startMatch(saraRoom);
        backend.rooms.finishMatch(saraRoom);
        await signIn(tester);
        expect(find.text(l10n.homeBackRoom(backend.rooms.lobby(saraRoom).code)), findsOneWidget);

        await newRoom(tester);
        expect(find.text(l10n.roomErrorAlreadyIn), findsNothing);
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.text(l10n.lobbyTitle('Nour')), findsOneWidget);
        expect(backend.rooms.lobby(saraRoom).seatOf(nour.id), isNull);
      });

      testWidgets('leaving the other room can fail too', (tester) async {
        final saraRoom = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, saraRoom);
        await signIn(tester);

        await newRoom(tester);
        backend.rooms.failNext = AppErrorCode.rateLimited;
        await tester.tap(find.byKey(const Key('room-leave-other')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.authErrorRateLimited), findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('a failed new room says why', (tester) async {
        await signIn(tester);
        backend.rooms.failNext = AppErrorCode.network;
        await newRoom(tester);
        expect(find.text(l10n.errorNetwork), findsOneWidget);
        expect(backend.rooms.rooms.values.where((r) => r.status == RoomStatus.lobby), isEmpty);
      });
    });
  }
}
