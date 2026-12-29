import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/match/application/match_start.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';
import '../friends/friends_test_helpers.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final lang = locale.languageCode;

    group('Lobby ($lang)', () {
      late FakeBackend backend;
      late Me nour;
      late Me sara;
      late Me omar;
      late Me karim;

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
        karim = backend.seed(
          email: 'karim@lamma.example',
          password: 'pw',
          username: 'karim',
          displayName: 'Karim',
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

      /// Signs in and opens a new room from Home; returns its id.
      Future<String> hostRoom(WidgetTester tester) async {
        await signIn(tester);
        final card = find.byKey(const Key('home-play-ESTIMATION'));
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
        return backend.rooms.myRoom!.id;
      }

      String status(WidgetTester tester) =>
          tester.widget<Text>(find.byKey(const Key('lobby-status'))).data!;

      Finder seat(int n) => find.byKey(ValueKey('seat-$n'));

      Future<void> chooseOnSeat(WidgetTester tester, int n, String action) async {
        await tester.tap(seat(n));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(Key(action)));
        await tester.pumpAndSettle();
      }

      testWidgets('a new room: the host alone, the code, empty seats and Start', (tester) async {
        final roomId = await hostRoom(tester);
        final code = backend.rooms.rooms[roomId]!.code;

        expect(find.text(l10n.lobbyTitle('Nour')), findsOneWidget);
        expect(find.text(l10n.lobbySeated(1)), findsOneWidget);
        expect(find.text(code), findsOneWidget);
        expect(find.text('Nour · ${l10n.lobbyYou}'), findsOneWidget);
        expect(find.text(l10n.lobbyHost), findsOneWidget);
        expect(find.text(l10n.lobbyAddBot), findsNWidgets(3));
        expect(status(tester), '${l10n.lobbyAllReady} · ${l10n.lobbyEmptyGetBots}');
        expect(
          tester.widget<FilledButton>(find.byKey(const Key('lobby-start'))).onPressed,
          isNotNull,
        );
        expect(find.byKey(const Key('lobby-ready')), findsNothing);
        expect(find.byKey(const Key('lobby-reconnecting')), findsNothing);
        expect(
          directionAt(tester, find.byKey(const Key('lobby-title'))),
          lang == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
        expect(
          tester.widget<Text>(find.byKey(const Key('lobby-code'))).textDirection,
          TextDirection.ltr,
        );

        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await tester.tap(find.byKey(const Key('lobby-copy-code')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyCodeCopied), findsOneWidget);
        expect(copied, code);
      });

      testWidgets('the host adds and removes bots, and moves seats', (tester) async {
        await hostRoom(tester);

        await chooseOnSeat(tester, 1, 'seat-add-bot');
        expect(find.text(l10n.lobbyBotNormal), findsOneWidget);
        await chooseOnSeat(tester, 2, 'seat-add-easy-bot');
        expect(find.text(l10n.lobbyBotEasy), findsOneWidget);
        expect(find.text(l10n.lobbySeated(3)), findsOneWidget);

        await tester.longPress(seat(1));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('seat-remove-bot')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyBotNormal), findsNothing);

        await chooseOnSeat(tester, 3, 'seat-sit');
        expect(
          find.descendant(of: seat(3), matching: find.text('Nour · ${l10n.lobbyYou}')),
          findsOneWidget,
        );

        // A seat someone took a moment ago.
        backend.rooms.failNext = AppErrorCode.seatTaken;
        await chooseOnSeat(tester, 0, 'seat-add-bot');
        expect(find.text(l10n.roomErrorSeatTaken), findsOneWidget);
      });

      testWidgets('Start waits for every player, then opens the match', (tester) async {
        final roomId = await hostRoom(tester);
        backend.rooms.joinAs(sara, roomId);
        await tester.pumpAndSettle();

        expect(find.text(l10n.lobbySeated(2)), findsOneWidget);
        expect(find.text(l10n.lobbyNotReady), findsOneWidget);
        expect(status(tester), '${l10n.lobbyWaitingFor('Sara')} · ${l10n.lobbyEmptyGetBots}');
        expect(tester.widget<FilledButton>(find.byKey(const Key('lobby-start'))).onPressed, isNull);

        backend.rooms.readyAs(sara);
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyReady), findsOneWidget);
        await tester.tap(find.byKey(const Key('lobby-start')));
        await tester.pumpAndSettle();

        expect(find.byType(LobbyScreen), findsNothing);
        // The table opens for match-2 (the fake server has no such match to show).
        expect(tester.widget<TableScreen>(find.byType(TableScreen)).matchId, 'match-2');
        expect(backend.rooms.rooms[roomId]!.status, RoomStatus.playing);
        // It opens as a match that starts now, so its first deal is shown (LAM-82).
        final app = ProviderScope.containerOf(tester.element(find.byType(TableScreen)));
        expect(app.read(matchStartProvider).take('match-2'), isTrue);
      });

      testWidgets('a guest joins by code, readies up, and becomes host when the host leaves', (
        tester,
      ) async {
        final roomId = backend.rooms.openRoomAs(sara);
        final code = backend.rooms.rooms[roomId]!.code;
        await signIn(tester);

        await tester.tap(find.byKey(const Key('home-join-code')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('join-code-field')), 'abc');
        await tester.tap(find.byKey(const Key('join-code-submit')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.joinCodeInvalid), findsOneWidget);
        await tester.enterText(find.byKey(const Key('join-code-field')), code.toLowerCase());
        await tester.pumpAndSettle();
        expect(find.text(l10n.joinCodeInvalid), findsNothing);
        await tester.tap(find.byKey(const Key('join-code-submit')));
        await tester.pumpAndSettle();

        expect(find.text(l10n.lobbyTitle('Sara')), findsOneWidget);
        expect(find.byKey(const Key('lobby-start')), findsNothing);
        expect(status(tester), l10n.lobbyPressReady);

        // A guest can only move to an empty seat.
        await chooseOnSeat(tester, 3, 'seat-sit');
        expect(backend.rooms.myRoom!.seatIndexOf(nour.id), 3);
        await tester.longPress(seat(0));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('seat-kick')), findsNothing);

        await tester.tap(find.byKey(const Key('lobby-ready')));
        await tester.pumpAndSettle();
        expect(status(tester), l10n.lobbyWaitingForHost('Sara'));
        await tester.tap(find.byKey(const Key('lobby-unready')));
        await tester.pumpAndSettle();
        expect(status(tester), l10n.lobbyPressReady);

        backend.rooms.leaveAs(sara);
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyNowHost), findsOneWidget);
        expect(find.text(l10n.lobbyTitle('Nour')), findsOneWidget);
        expect(find.byKey(const Key('lobby-start')), findsOneWidget);
      });

      testWidgets('joining by an unknown code says so and stays home', (tester) async {
        await signIn(tester);
        await tester.tap(find.byKey(const Key('home-join-code')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byKey(const Key('join-code-field')), 'ZZZZZZ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();

        expect(find.text(l10n.roomErrorNotFound), findsOneWidget);
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('the host removes a player; the removed player goes home', (tester) async {
        final roomId = await hostRoom(tester);
        backend.rooms.joinAs(sara, roomId);
        await tester.pumpAndSettle();

        await tester.longPress(seat(1));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('seat-kick')));
        await tester.pumpAndSettle();
        expect(find.text('Sara'), findsNothing);
        expect(find.text(l10n.lobbySeated(1)), findsOneWidget);

        backend.rooms.kickFromApp(roomId);
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text(l10n.lobbyKicked), findsOneWidget);
      });

      testWidgets('a closed room sends everyone home', (tester) async {
        final roomId = await hostRoom(tester);
        backend.rooms.closeForApp(roomId);
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
        expect(find.text(l10n.lobbyClosed), findsOneWidget);
      });

      testWidgets('leaving asks first; Back asks too', (tester) async {
        final roomId = await hostRoom(tester);

        await tester.tap(find.byKey(const Key('lobby-leave')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyLeaveHostBody), findsOneWidget);
        await tester.tap(find.text(l10n.actionCancel));
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyLeaveTitle), findsOneWidget);
        await tester.tap(find.byKey(const Key('lobby-leave-confirm')));
        await tester.pumpAndSettle();

        expect(find.byType(HomeScreen), findsOneWidget);
        expect(backend.rooms.rooms[roomId]!.status, RoomStatus.closed);
      });

      testWidgets('invite friends: online first, several at once; seated ones are marked', (
        tester,
      ) async {
        final roomId = await hostRoom(tester);
        backend.rooms.joinAs(sara, roomId);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const Key('lobby-invite')));
        await tester.pumpAndSettle();
        expect(find.textContaining(l10n.inviteSheetInRoom, findRichText: true), findsOneWidget);
        final send = find.byKey(const Key('invite-sheet-send'));
        expect(tester.widget<FilledButton>(send).onPressed, isNull);

        await tester.tap(find.byKey(ValueKey('invite-${omar.id}')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.inviteSheetSend(1)), findsOneWidget);
        await tester.tap(find.byKey(ValueKey('invite-${sara.id}')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.inviteSheetSend(1)), findsOneWidget, reason: 'Sara is seated');
        await tester.tap(send);
        await tester.pumpAndSettle();

        expect(find.text(l10n.invitesSent(1)), findsOneWidget);
        expect(backend.rooms.invites.single.toId, omar.id);
      });

      testWidgets('the invite sheet with no friends says what to do', (tester) async {
        backend = FakeBackend();
        nour = backend.seed(
          email: 'nour@lamma.example',
          password: 'pw',
          username: 'nour',
          displayName: 'Nour',
        );
        await hostRoom(tester);
        await tester.tap(find.byKey(const Key('lobby-invite')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('invite-sheet-empty')), findsOneWidget);
      });

      testWidgets('a full room has no Invite; a lost connection shows a banner', (tester) async {
        final roomId = await hostRoom(tester);
        backend.friendsApi.befriend(nour, karim);
        backend.rooms
          ..joinAs(sara, roomId)
          ..joinAs(omar, roomId)
          ..joinAs(karim, roomId);
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbySeated(4)), findsOneWidget);
        expect(
          tester.widget<OutlinedButton>(find.byKey(const Key('lobby-invite'))).onPressed,
          isNull,
        );
        expect(
          status(tester),
          l10n.lobbyWaitingFor(lang == 'ar' ? 'Sara، Omar، Karim' : 'Sara, Omar, Karim'),
        );

        backend.sockets.lastRooms.serverDisconnect();
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('lobby-reconnecting')), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('lobby-reconnecting')), findsNothing);
      });

      testWidgets('a room the player is not in offers the way home', (tester) async {
        final roomId = backend.rooms.openRoomAs(sara);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'nour@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go('/room/$roomId');
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyLoadFailed), findsOneWidget);
        expect(find.text(l10n.roomErrorNotFound), findsOneWidget);
        await tester.tap(find.byKey(const Key('lobby-back-home')));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });
    });
  }
}
