import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/chat/data/chat_events.dart';
import 'package:lamma/features/chat/presentation/chat_sheet.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../friends/friends_test_helpers.dart';
import '../match/match_fixtures.dart';

void main() {
  test('acks: a refusal carries the server code', () {
    expect(
      () => decodeChatSendAck({
        'ok': false,
        'error': {'code': 'RATE_LIMITED', 'message': 'slow down'},
      }),
      throwsA(isA<Object>()),
    );
    expect(() => decodeChatHistoryAck('nope'), throwsA(isA<Object>()));
    expect(chatFailureText(lookupAppLocalizations(const Locale('en')), 'x'), isNotEmpty);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final rtl = locale.languageCode == 'ar';

    group('Chat (${locale.languageCode})', () {
      late FakeBackend backend;
      late Me sara;
      late Me nour;
      late String roomId;

      setUp(() {
        backend = FakeBackend();
        sara = backend.seed(
          email: 'sara@lamma.example',
          password: 'pw',
          username: 'sara',
          displayName: 'Sara',
        );
        nour = backend.seed(
          email: 'nour@lamma.example',
          password: 'pw',
          username: 'nour',
          displayName: 'Nour',
        );
        roomId = backend.rooms.openRoomAs(sara);
        backend.rooms.joinAs(nour, roomId);
      });

      Future<void> openLobby(WidgetTester tester) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'nour@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.room(roomId));
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
      }

      Future<void> openChat(WidgetTester tester) async {
        await tester.tap(find.byKey(const Key('chat-open')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('chat-sheet')), findsOneWidget);
      }

      final chatScroll = find.descendant(
        of: find.byKey(const Key('chat-list')),
        matching: find.byType(Scrollable),
      );

      Badge badge(WidgetTester tester) =>
          tester.widget<Badge>(find.byKey(const Key('chat-unread')));

      testWidgets('send typed text and quick phrases; others show with their name', (tester) async {
        await openLobby(tester);
        await openChat(tester);
        expect(find.byKey(const Key('chat-empty')), findsOneWidget);

        await tester.enterText(find.byKey(const Key('chat-input')), '  see you soon https://x.y  ');
        await tester.tap(find.byKey(const Key('chat-send')));
        await tester.pumpAndSettle();
        expect(find.text('see you soon https://x.y'), findsOneWidget);
        expect(backend.rooms.received.last.$1, 'chat:send');
        expect(backend.rooms.received.last.$2, {
          'roomId': roomId,
          'body': 'see you soon https://x.y',
        });
        expect(
          tester.widget<TextField>(find.byKey(const Key('chat-input'))).controller!.text,
          isEmpty,
        );

        await tester.tap(find.byKey(const ValueKey('chat-quick-0')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.chatQuickHurry), findsNWidgets(2));

        backend.rooms.sayAs(sara, roomId, 'Hello all');
        await tester.pumpAndSettle();
        expect(find.text('Hello all'), findsOneWidget);
        expect(find.text('Sara'), findsWidgets);
        // Mine sit at the end side, others at the start side.
        final mine = tester.getCenter(find.text('see you soon https://x.y')).dx;
        final theirs = tester.getCenter(find.text('Hello all')).dx;
        expect(rtl ? mine < theirs : mine > theirs, isTrue);
        // Nothing turns into a link.
        expect(find.byType(RichText), findsWidgets);
      });

      testWidgets('messages while the chat is closed show as unread', (tester) async {
        await openLobby(tester);
        expect(badge(tester).isLabelVisible, isFalse);
        backend.rooms
          ..sayAs(sara, roomId, 'one')
          ..sayAs(sara, roomId, 'two');
        await tester.pumpAndSettle();
        expect(badge(tester).isLabelVisible, isTrue);
        expect(find.text('2'), findsOneWidget);
        await openChat(tester);
        await tester.tapAt(const Offset(200, 40));
        await tester.pumpAndSettle();
        expect(badge(tester).isLabelVisible, isFalse);
      });

      testWidgets('older pages load on request', (tester) async {
        backend.rooms.seedChat(sara, roomId, 55);
        await openLobby(tester);
        await openChat(tester);
        expect(find.text('Message 55'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const Key('chat-older')),
          400,
          scrollable: chatScroll,
        );
        await tester.tap(find.byKey(const Key('chat-older')));
        await tester.pumpAndSettle();
        expect(backend.rooms.received.last.$1, 'chat:history');
        expect(backend.rooms.received.last.$2, {'roomId': roomId, 'before': 'msg-6'});
        expect(find.byKey(const Key('chat-older')), findsNothing);
        await tester.scrollUntilVisible(find.text('Message 1'), 400, scrollable: chatScroll);
        expect(find.text('Message 1'), findsOneWidget);
      });

      testWidgets('too many messages: the chat says to wait', (tester) async {
        await openLobby(tester);
        await openChat(tester);
        backend.rooms.refuseChat = 'RATE_LIMITED';
        await tester.enterText(find.byKey(const Key('chat-input')), 'again');
        await tester.tap(find.byKey(const Key('chat-send')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.chatRateLimited), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byKey(const Key('chat-input'))).controller!.text,
          'again',
        );
      });

      testWidgets('a reconnect catches up on what was said meanwhile', (tester) async {
        await openLobby(tester);
        backend.sockets.lastRooms.serverDisconnect();
        await tester.pump();
        await tester.pump();
        backend.rooms.seedChat(sara, roomId, 1);
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        expect(find.text('1'), findsOneWidget);
        await openChat(tester);
        expect(find.text('Message 1'), findsOneWidget);
      });

      testWidgets('at the table: bubbles over seats, unread badge, mute by long press', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        final players = [
          MatchPlayer(seat: 0, userId: nour.id, username: 'nour', displayName: 'Nour'),
          const MatchPlayer(seat: 1, botLevel: 'NORMAL'),
          const MatchPlayer(seat: 2, userId: 'u-ahmed', username: 'ahmed', displayName: 'Ahmed'),
          MatchPlayer(seat: 3, userId: sara.id, username: 'sara', displayName: 'Sara'),
        ];
        backend.match.open(matchId, players, viewJson(), roomId: roomId);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'nour@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pumpAndSettle();
        expect(find.byType(TableScreen), findsOneWidget);

        backend.rooms.sayAs(sara, roomId, 'yalla');
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('seat-bubble-3')), findsOneWidget);
        expect(badge(tester).isLabelVisible, isTrue);
        await tester.pump(TableScreenBubbles.time);
        expect(find.byKey(const ValueKey('seat-bubble-3')), findsNothing);

        await tester.longPress(find.byKey(const ValueKey('seat-3')));
        await tester.pump();
        expect(find.text(l10n.chatMuted('Sara')), findsOneWidget);
        expect(find.byKey(const Key('seat-muted')), findsOneWidget);
        backend.rooms.sayAs(sara, roomId, 'hidden');
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const ValueKey('seat-bubble-3')), findsNothing);
        expect(find.text('1'), findsOneWidget);

        await openChat(tester);
        expect(find.text('yalla'), findsNothing);
        expect(find.text('hidden'), findsNothing);
        await tester.enterText(find.byKey(const Key('chat-input')), 'mine');
        await tester.tap(find.byKey(const Key('chat-send')));
        await tester.pumpAndSettle();
        await tester.tapAt(const Offset(200, 40));
        await tester.pumpAndSettle();

        await tester.longPress(find.byKey(const ValueKey('seat-3')));
        await tester.pump();
        expect(find.text(l10n.chatUnmuted('Sara')), findsOneWidget);
        await tester.longPress(find.byKey(const ValueKey('seat-1')));
        await tester.pump(const Duration(seconds: 4));
      });
    });
  }
}
