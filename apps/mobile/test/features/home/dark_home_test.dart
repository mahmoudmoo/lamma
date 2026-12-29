import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/features/home/presentation/game_cards.dart';
import 'package:lamma/features/home/presentation/home_background.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/contrast.dart';
import '../../helpers/fake_backend.dart';
import '../../helpers/fonts.dart';
import '../friends/friends_test_helpers.dart';

const _phone = Size(360, 800);
const _largePhone = Size(412, 915);
const _desktop = Size(2000, 1000);

Finder _card(GameType game) => find.byKey(ValueKey('home-play-${game.wire}'));

/// The new look's home (LAM-80), behind the milestone's flag.
void main() {
  setUpAll(loadAppFonts);

  NavigationBar bar(WidgetTester tester) =>
      tester.widget<NavigationBar>(find.byType(NavigationBar));

  for (final locale in const [Locale('en'), Locale('ar')]) {
    final l10n = lookupAppLocalizations(locale);
    final rtl = locale.languageCode == 'ar';

    group('Dark home (${locale.languageCode})', () {
      late FakeBackend backend;
      late Me nour;
      late Me sara;
      late Me omar;

      setUp(() {
        backend = FakeBackend();
        Me seed(String name) => backend.seed(
          email: '${name.toLowerCase()}@lamma.example',
          password: 'pw',
          username: name.toLowerCase(),
          displayName: name,
        );
        sara = seed('Sara');
        omar = seed('Omar');
        nour = seed('Nour');
        backend.friendsApi
          ..befriend(nour, sara)
          ..befriend(nour, omar);
      });

      Future<void> open(WidgetTester tester, {Size size = _largePhone}) async {
        await pumpSignedIn(
          tester,
          backend: backend,
          email: 'nour@lamma.example',
          locale: locale,
          overrides: [newLookEnabledProvider.overrideWithValue(true)],
        );
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
      }

      for (final game in GameType.values) {
        testWidgets('the ${game.name} card opens a room of that game, with no question', (
          tester,
        ) async {
          await open(tester);
          expect(find.text(l10n.homePickGame), findsOneWidget);
          expect(find.byKey(const Key('home-new-room')), findsNothing);

          await tester.tap(_card(game));
          await tester.pumpAndSettle();

          expect(find.byKey(const Key('game-picker')), findsNothing);
          expect(find.byType(LobbyScreen), findsOneWidget);
          expect(backend.rooms.rooms, hasLength(1));
          expect(backend.rooms.lobby(backend.rooms.myRoom!.id).gameType, game);
        });
      }

      testWidgets('quick taps open one room, and nothing else starts meanwhile', (tester) async {
        await open(tester);
        final server = Completer<void>();
        backend.rooms.holdCreate = server.future;
        await tester.tap(_card(GameType.tarneeb));
        // The second tap lands before the next frame, the others after it.
        await tester.tap(_card(GameType.tarneeb));
        await tester.pump();
        await tester.tap(_card(GameType.tarneeb));
        await tester.tap(_card(GameType.estimation));
        await tester.pump();

        expect(
          find.descendant(
            of: _card(GameType.tarneeb),
            matching: find.byType(CircularProgressIndicator),
          ),
          findsOneWidget,
        );
        expect(
          tester.widget<OutlinedButton>(find.byKey(const Key('home-join-code'))).onPressed,
          isNull,
        );

        server.complete();
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(backend.rooms.createCalls, [GameType.tarneeb]);
      });

      testWidgets('a failed room says why, and the cards work again', (tester) async {
        await open(tester);
        backend.rooms.failNext = AppErrorCode.network;
        await tester.tap(_card(GameType.estimation));
        await tester.pumpAndSettle();
        expect(find.text(l10n.errorNetwork), findsOneWidget);
        expect(backend.rooms.rooms, isEmpty);
        expect(find.byType(CircularProgressIndicator), findsNothing);

        await tester.tap(_card(GameType.estimation));
        await tester.pumpAndSettle();
        expect(find.byType(LobbyScreen), findsOneWidget);
      });

      testWidgets('already in another room: leaving it opens the new one', (tester) async {
        backend.rooms.joinAs(nour, backend.rooms.openRoomAs(sara));
        await open(tester);
        await tester.tap(_card(GameType.tarneeb));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(l10n.roomErrorAlreadyIn), findsOneWidget);
        // The dialog keeps the app's light colours; only the page behind it is dark.
        expect(
          Theme.of(tester.element(find.byType(AlertDialog))).colorScheme.primary,
          LammaColors.felt,
        );

        await tester.tap(find.byKey(const Key('room-leave-other')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyTitle('Nour')), findsOneWidget);
      });

      testWidgets('a code still joins a room', (tester) async {
        final room = backend.rooms.openRoomAs(sara);
        await open(tester);
        await tester.tap(find.byKey(const Key('home-join-code')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), backend.rooms.lobby(room).code);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('join-code-submit')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.lobbyTitle('Sara')), findsOneWidget);
      });

      testWidgets('invites and online friends stay', (tester) async {
        final room = backend.rooms.openRoomAs(sara);
        backend.rooms.inviteAs(from: sara, to: nour, roomId: room);
        backend.friendsApi.presence[omar.id] = PresenceStatus.online;
        await open(tester);
        expect(find.byKey(ValueKey('online-${omar.id}')), findsOneWidget);

        await tester.tap(find.byKey(Key('invite-decline-$room')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.homeNoInvites), findsOneWidget);

        await tester.tap(find.byKey(const Key('home-see-all')));
        await tester.pumpAndSettle();
        expect(find.byType(FriendsScreen), findsOneWidget);
      });

      testWidgets('a screen reader reads each card as one button', (tester) async {
        final semantics = tester.ensureSemantics();
        await open(tester);
        for (final (game, hint) in [
          (GameType.estimation, l10n.homeEstimationHint),
          (GameType.tarneeb, l10n.homeTarneebHint),
        ]) {
          final label = l10n.homePlayGame(gameName(l10n, game), hint);
          expect(find.semantics.byLabel(label), findsOne);
          final node = tester.getSemantics(_card(game)).getSemanticsData();
          expect(node.label, label);
          expect(node.hasFlag(SemanticsFlag.isButton), isTrue);
          expect(node.hasAction(SemanticsAction.tap), isTrue);
          expect(tester.getSemantics(_card(game)).childrenCount, 0);
        }
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });

      testWidgets('the keyboard reaches a card and starts its game', (tester) async {
        await open(tester);
        Focus.of(tester.element(find.text(l10n.gameTarneeb))).requestFocus();
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(backend.rooms.lobby(backend.rooms.myRoom!.id).gameType, GameType.tarneeb);
      });

      for (final size in const [_phone, _largePhone, _desktop]) {
        for (final scale in const [1.0, 1.3]) {
          testWidgets('fits ${size.width.toInt()} px with text at $scale', (tester) async {
            backend.rooms.inviteAs(from: sara, to: nour, roomId: backend.rooms.openRoomAs(sara));
            backend.friendsApi.presence[omar.id] = PresenceStatus.online;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await open(tester, size: size);
            expect(tester.takeException(), isNull);

            // The invitation is not cut short.
            final invitation = find.text(l10n.homeInviteFromGame('Sara', l10n.gameEstimation));
            expect(tester.renderObject<RenderParagraph>(invitation).didExceedMaxLines, isFalse);

            final first = tester.getRect(_card(GameType.estimation));
            final second = tester.getRect(_card(GameType.tarneeb));
            expect(first.top, second.top);
            expect(first.size, second.size);
            expect(first.left > second.left, rtl, reason: 'the first game is where reading starts');
            final cards = first.expandToInclude(second);
            expect(cards.center.dx, moreOrLessEquals(size.width / 2, epsilon: 0.5));
            expect(cards.width, lessThanOrEqualTo(640));
            if (scale == 1) expect(first.height / first.width, inInclusiveRange(1, 2.2));
          });
        }
      }

      testWidgets('the bar is dark on Home only', (tester) async {
        await open(tester);
        expect(bar(tester).backgroundColor, const Color(0xFF083528));
        await openFriends(tester);
        expect(bar(tester).backgroundColor, LammaColors.surface);
        await tester.tap(find.byKey(const Key('nav-home')));
        await tester.pumpAndSettle();
        expect(bar(tester).backgroundColor, const Color(0xFF083528));
      });
    });
  }

  testWidgets('one more game takes its own place, without a new layout', (tester) async {
    Future<List<Rect>> cards(double width) async {
      final played = <GameType>[];
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Center(
                child: SizedBox(
                  width: width,
                  child: GameCards(
                    // Stands for a list of three.
                    games: const [GameType.estimation, GameType.tarneeb, GameType.estimation],
                    onPlay: played.add,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final all = [
        tester.getRect(_card(GameType.estimation).first),
        tester.getRect(_card(GameType.tarneeb)),
        tester.getRect(_card(GameType.estimation).last),
      ];
      await tester.ensureVisible(_card(GameType.estimation).last);
      await tester.tap(_card(GameType.estimation).last);
      expect(played, [GameType.estimation]);
      return all;
    }

    final phone = await cards(320);
    expect(phone[2].top, greaterThan(phone[0].bottom));
    expect(phone[2].width, phone[0].width);
    expect(phone[2].center.dx, moreOrLessEquals((phone[0].left + phone[1].right) / 2));

    final wide = await cards(640);
    expect({for (final card in wide) card.top}, hasLength(1));
  });

  testWidgets('with the flag off, Home is the light one', (tester) async {
    final backend =
        FakeBackend()
          ..seed(email: 'a@lamma.example', password: 'pw', username: 'a', displayName: 'A');
    await pumpSignedIn(tester, backend: backend, email: 'a@lamma.example');
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byKey(const Key('home-new-room')), findsOneWidget);
    expect(find.byType(GameCards), findsNothing);
    expect(find.byType(PaintedOnce), findsNothing);
    expect(bar(tester).backgroundColor, LammaColors.surface);
  });

  group('contrast (WCAG AA)', () {
    const tone = HomeTone.dark;
    for (final size in const [_phone, _largePhone, _desktop]) {
      test('on the painted table at ${size.width.toInt()} px', () async {
        final table = await brightest(LammaColors.feltDark, paintHomeBackground, size);
        for (final (what, colour, least) in [
          ('text', tone.text, text),
          ('quiet text', tone.muted, text),
          ('links', tone.link!, text),
          ('the wordmark', tone.brand, text),
          ('the edge of the code button', LammaColors.partner, shape),
          ('the circle that adds a friend', tone.addRing, shape),
          ('the game cards', LammaColors.ground, shape),
        ]) {
          expect(contrast(colour, table), greaterThanOrEqualTo(least), reason: what);
        }
      });
    }

    test('on the boxes and buttons', () {
      for (final (what, colour, under) in [
        ('an invitation', tone.text, tone.panel),
        ('no invitations', tone.muted, tone.panel),
        ('decline', tone.link!, tone.panel),
        ('join', tone.onButton!, tone.button!),
        ('play', LammaColors.ink, LammaColors.gold),
        ("a game's name", LammaColors.ink, LammaColors.ground),
        ("a game's line", LammaColors.muted, LammaColors.ground),
        ('the bar', LammaColors.partner, const Color(0xFF083528)),
        ('the bar, chosen', const Color(0xFFF0B94D), const Color(0xFF083528)),
      ]) {
        expect(contrast(colour, under), greaterThanOrEqualTo(text), reason: what);
      }
    });
  });
}
