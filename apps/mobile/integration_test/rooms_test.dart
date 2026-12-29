import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/chat/application/chat_controller.dart';
import 'package:lamma/features/chat/data/chat_events.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/features/stickers/data/sticker_events.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import 'support/memory_secure_store.dart';
import 'support/pump_until.dart';
import 'support/scripted_player.dart';
import 'support/table_steps.dart';
import 'support/test_app.dart';

/// LAM-60 journey, in the real app on Chrome against the real API and Postgres: the host opens a
/// room and invites a friend, the friend (scripted over its own socket) accepts, the host fills
/// the empty seats with two bots, the friend gets ready, and Start opens the match for both.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a host fills a room with a friend and two bots, then starts', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final host = await ScriptedPlayer.signUp(
      email: 'host$stamp@lamma.example',
      username: 'host_${stamp % 100000000}',
      displayName: 'Host Player',
    );
    final friend = await ScriptedPlayer.signUp(
      email: 'friend$stamp@lamma.example',
      username: 'friend_${stamp % 100000000}',
      displayName: 'Friend Player',
    );
    addTearDown(host.dispose);
    addTearDown(friend.dispose);
    final request = await host.friends.sendRequest(friend.me.id);
    await friend.friends.accept((request as FriendRequestPending).request.id);

    final friendRooms = await friend.rooms();
    final invited = friendRooms.client.on(RoomsEvents.inviteReceived).first;
    final matchForFriend = friendRooms.client.on(RoomsEvents.matchStarting).first;
    // Both close without an event if a step fails first; keep that from hiding the real failure.
    invited.ignore();
    matchForFriend.ignore();

    // The host's app, already signed in (the refresh token is in its keystore).
    final store = MemorySecureStore();
    await store.write(RefreshTokenStorage.key, host.session.refreshToken);
    final app = await TestApp.launch(tester, store: store);
    await pumpUntilFound(tester, find.byKey(const Key('home-name')));

    // Open a room.
    await openRoom(tester, 'ESTIMATION');
    await pumpUntilFound(tester, find.text(l10n.lobbyTitle('Host Player')));
    expect(find.byType(LobbyScreen), findsOneWidget);

    // Invite the friend. A short browser window can leave the button below the fold.
    final lobbyList = find.descendant(
      of: find.byType(LobbyScreen),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('lobby-invite')),
      200,
      scrollable: lobbyList.first,
    );
    await tester.tap(find.byKey(const Key('lobby-invite')));
    await pumpUntilFound(tester, find.byKey(ValueKey('invite-${friend.me.id}')));
    await tester.tap(find.byKey(ValueKey('invite-${friend.me.id}')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('invite-sheet-send')));
    await pumpUntilFound(tester, find.text(l10n.invitesSent(1)));

    // The friend hears of it live and accepts; the host sees them sit down.
    final invite = await invited.timeout(const Duration(seconds: 20));
    expect(invite.from.id, host.me.id);
    final joined = await friendRooms.send(RoomsEvents.respondToInvite, (
      roomId: invite.roomId,
      accept: true,
    ));
    expect(joined?.seatOf(friend.me.id), isNotNull);
    await pumpUntilFound(tester, find.text('Friend Player'));
    expect(find.text(l10n.lobbyNotReady), findsOneWidget);

    // Two bots in the empty seats.
    for (final seat in [2, 3]) {
      await tester.ensureVisible(find.byKey(ValueKey('seat-$seat')));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(ValueKey('seat-$seat')));
      await pumpUntilFound(tester, find.byKey(const Key('seat-add-bot')));
      await tester.tap(find.byKey(const Key('seat-add-bot')));
      // The seat count sits above the fold here, so watch the seat itself.
      await pumpUntilFound(
        tester,
        find.descendant(
          of: find.byKey(ValueKey('seat-$seat')),
          matching: find.text(l10n.lobbyBotNormal),
        ),
      );
    }
    expect(find.text(l10n.lobbyBotNormal), findsNWidgets(2));

    // The friend gets ready; Start opens the table for both.
    await friendRooms.send(RoomsEvents.ready, true);
    await pumpUntilFound(tester, find.text(l10n.lobbyAllReady));
    // Start stays disabled while the host's own last action is still waiting for its answer.
    await pumpUntilFound(
      tester,
      find.byWidgetPredicate(
        (widget) =>
            widget is FilledButton &&
            widget.key == const Key('lobby-start') &&
            widget.onPressed != null,
      ),
    );
    await tester.tap(find.byKey(const Key('lobby-start')));
    await pumpUntilFound(tester, find.byKey(const Key('table-round')));
    final started = await matchForFriend.timeout(const Duration(seconds: 20));
    expect(started.roomId, invite.roomId);
    // The host's table shows the first round with both bots and the friend around it.
    expect(find.text(l10n.tableRound(1, 18)), findsOneWidget);
    expect(find.text('Friend Player'), findsOneWidget);

    // LAM-63: chat in the match. The friend's line flashes over their seat and counts as unread;
    // the host answers from the chat sheet and the friend hears it live.
    // The table's chat has loaded its history first, so the friend's line arrives live.
    for (var i = 0; i < 100; i++) {
      if (app.container.read(chatControllerProvider(invite.roomId)).hasValue) break;
      await tester.pump(const Duration(milliseconds: 100));
    }
    final heard = friendRooms.client
      .on(ChatEvents.message)
      .firstWhere((message) => message.userId == host.me.id)..ignore();
    decodeChatSendAck(
      await friendRooms.client.request(ChatEvents.send, (
        roomId: invite.roomId,
        body: 'Good luck!',
      )),
    );
    await pumpUntilFound(tester, find.text('Good luck!'));
    await tester.tap(find.byKey(const Key('chat-open')));
    await pumpUntilFound(tester, find.byKey(const Key('chat-sheet')));
    await tester.enterText(find.byKey(const Key('chat-input')), 'Thanks, you too');
    await tester.tap(find.byKey(const Key('chat-send')));
    final reply = await heard.timeout(const Duration(seconds: 20));
    expect(reply.body, 'Thanks, you too');
    expect(reply.roomId, invite.roomId);
    await pumpUntilFound(tester, find.text('Thanks, you too'));

    // LAM-65: stickers in the match. The host sends a built-in one from the sticker sheet and the
    // friend gets it live; the friend's sticker pops over the friend's seat on the host's table.
    Navigator.of(tester.element(find.byKey(const Key('chat-sheet')))).pop();
    await tester.pumpAndSettle();
    final pack = (await friend.stickers.list()).builtIn;
    expect(pack, hasLength(16));
    final stickerHeard = friendRooms.client
      .on(ChatEvents.message)
      .firstWhere((message) => message.userId == host.me.id && message.stickerSent)..ignore();
    await tester.tap(find.byKey(const Key('sticker-open')));
    await pumpUntilFound(tester, find.byKey(ValueKey('sticker-${pack[2].id}')));
    await tester.tap(find.byKey(ValueKey('sticker-${pack[2].id}')));
    final hostSticker = await stickerHeard.timeout(const Duration(seconds: 20));
    expect(hostSticker.sticker?.key, pack[2].key);

    final friendSeat =
        app.container
            .read(tableControllerProvider(started.matchId))
            .value!
            .players
            .firstWhere((player) => player.userId == friend.me.id)
            .seat;
    decodeChatSendAck(
      await friendRooms.client.request(StickerEvents.send, (
        roomId: invite.roomId,
        stickerId: pack[0].id,
      )),
    );
    await pumpUntilFound(tester, find.byKey(ValueKey('seat-sticker-$friendSeat')));
  });

  // LAM-80, behind the milestone's flag: Home has a card per game, and one tap opens its room.
  testWidgets('in the new look, the Tarneeb card opens a Tarneeb room', (tester) async {
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final player = await ScriptedPlayer.signUp(
      email: 'card$stamp@lamma.example',
      username: 'card_${stamp % 100000000}',
      displayName: 'Card Player',
    );
    addTearDown(player.dispose);
    final store = MemorySecureStore();
    await store.write(RefreshTokenStorage.key, player.session.refreshToken);
    await TestApp.launch(
      tester,
      store: store,
      overrides: [newLookEnabledProvider.overrideWithValue(true)],
    );
    final card = find.byKey(const Key('home-play-TARNEEB'));
    await pumpUntilFound(tester, card);
    await tester.ensureVisible(card);
    await tester.pump();
    await tester.tap(card);
    await pumpUntilFound(tester, find.byKey(const Key('lobby-teams')));
    expect(find.byType(LobbyScreen), findsOneWidget);
  });
}
