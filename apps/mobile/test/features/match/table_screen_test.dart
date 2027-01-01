import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/home/presentation/home_screen.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/presentation/live/motion/fan_hand.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/minus_sign.dart';
import '../friends/friends_test_helpers.dart';
import 'match_fixtures.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Table (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);
      late FakeBackend backend;

      setUp(() {
        backend =
            FakeBackend()..seed(
              email: 'mahmoud@lamma.example',
              password: 'pw',
              username: 'mahmoud',
              displayName: 'Mahmoud',
            );
      });

      /// Signs in and opens the match with [view] as its first view.
      Future<void> openTable(WidgetTester tester, Map<String, Object?> view) async {
        tester.view.physicalSize = const Size(412, 915) * 3;
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        backend.match.open(matchId, samplePlayers(), view);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'mahmoud@lamma.example',
          locale: locale,
        );
        container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pumpAndSettle();
        expect(find.byType(TableScreen), findsOneWidget);
      }

      /// Lets a move that got no answer time out, so no timer outlives the test.
      Future<void> letMovesTimeOut(WidgetTester tester) async {
        await tester.pump(TableController.answerTimeout);
        await tester.pump(const Duration(seconds: 4));
      }

      Future<void> send(WidgetTester tester, Map<String, Object?> view) async {
        backend.match.sendView(view);
        await tester.pumpAndSettle();
      }

      /// The text a widget shows (a drawn suit reads as U+FFFC).
      String textOf(WidgetTester tester, Key key) {
        final text = tester.widget<Text>(
          find.descendant(of: find.byKey(key), matching: find.byType(Text), matchRoot: true).first,
        );
        return text.data ?? text.textSpan!.toPlainText();
      }

      /// Everything written under [key], drawn suits as U+FFFC.
      String textIn(WidgetTester tester, Key key) => tester
          .widgetList<RichText>(
            find.descendant(of: find.byKey(key), matching: find.byType(RichText), matchRoot: true),
          )
          .map((text) => text.text.toPlainText())
          .join(' ');

      bool enabled(WidgetTester tester, Key key) {
        final widget = tester.widget(find.byKey(key));
        return switch (widget) {
          final ButtonStyleButton button => button.onPressed != null,
          final InkWell ink => ink.onTap != null,
          final IconButton icon => icon.onPressed != null,
          _ => throw StateError('Not a button: $widget'),
        };
      }

      final callView = viewJson(
        legal: [pass(), dashCall(), ...callsAbove(4, 'hearts')],
        seats: [
          seatStatus(),
          seatStatus(),
          seatStatus(passed: true),
          seatStatus(lastCall: bid(4, 'hearts')),
        ],
        highestCall: {...bid(4, 'hearts'), 'seat': 3},
      );

      testWidgets('the call phase: seats, the highest call and only legal calls', (tester) async {
        await openTable(tester, callView);
        expect(textOf(tester, const Key('table-round')), l10n.tableRound(3, 18));
        expect(find.text(l10n.tableCalling), findsOneWidget);
        expect(find.text('Ahmed'), findsOneWidget);
        expect(find.text('Sara'), findsWidgets);
        expect(find.text(l10n.tableBotName(1)), findsOneWidget);
        expect(textOf(tester, const ValueKey('seat-badge-2')), l10n.tablePassed);
        expect(textOf(tester, const ValueKey('seat-badge-3')), contains('4'));
        expect(find.byKey(const ValueKey('seat-badge-1')), findsNothing);
        expect(find.text(l10n.tableHighestCall), findsOneWidget);

        // Four is allowed only above hearts: spades or Sans.
        expect(find.byKey(const Key('call-panel')), findsOneWidget);
        expect(tester.widget<Text>(find.byKey(const Key('call-count'))).data, '4');
        expect(enabled(tester, const Key('call-fewer')), isFalse);
        expect(enabled(tester, const Key('call-trump-hearts')), isFalse);
        expect(enabled(tester, const Key('call-trump-clubs')), isFalse);
        expect(enabled(tester, const Key('call-trump-spades')), isTrue);
        expect(enabled(tester, const Key('call-trump-sans')), isTrue);

        await tester.tap(find.byKey(const Key('call-more')));
        await tester.pump();
        expect(tester.widget<Text>(find.byKey(const Key('call-count'))).data, '5');
        expect(enabled(tester, const Key('call-trump-clubs')), isTrue);
        await tester.tap(find.byKey(const Key('call-trump-hearts')));
        await tester.pump();
        await tester.tap(find.byKey(const Key('call-fewer')));
        await tester.pump();
        // Hearts can't be called at 4, so the choice falls back to the lowest that can.
        await tester.tap(find.byKey(const Key('call-submit')));
        await tester.pump();
        expect(backend.match.moves.single['action'], call(4, 'spades'));
        expect(find.text(l10n.tablePending), findsOneWidget);
        expect(enabled(tester, const Key('call-pass')), isFalse);

        // The server moves on: the panel goes, the player's own line shows.
        await send(
          tester,
          viewJson(
            version: 2,
            turn: 1,
            seats: [
              seatStatus(lastCall: bid(4, 'spades')),
              seatStatus(),
              seatStatus(passed: true),
              seatStatus(lastCall: bid(4, 'hearts')),
            ],
            highestCall: {...bid(4, 'spades'), 'seat': 0},
          ),
        );
        expect(find.byKey(const Key('call-panel')), findsNothing);
        expect(find.byKey(const Key('table-me')), findsOneWidget);
        expect(
          textOf(tester, const Key('table-turn')),
          l10n.tableTheirTurn(l10n.tableBotName(1), '0:30'),
        );
      });

      // GAME_RULES §3.3: the Dash Call is asked first, on its own, before any call.
      testWidgets('the Dash Call question comes first, with its own yes and no', (tester) async {
        await openTable(tester, viewJson(phase: 'DASH_CALLING', legal: [dashCall(), noDashCall()]));
        expect(find.byKey(const Key('dash-panel')), findsOneWidget);
        expect(find.byKey(const Key('call-panel')), findsNothing);
        expect(find.text(l10n.tableDashQuestion), findsOneWidget);
        expect(find.text(l10n.tableDashQuestionHint), findsOneWidget);
        await tester.tap(find.byKey(const Key('dash-yes')));
        await tester.pump();
        expect(backend.match.moves.last['action'], dashCall());
        backend.match.refuse(1);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('dash-no')));
        await tester.pump();
        expect(backend.match.moves.last['action'], noDashCall());
        await letMovesTimeOut(tester);
      });

      testWidgets('with the Dash Call limit reached, only "no" is offered', (tester) async {
        await openTable(tester, viewJson(phase: 'DASH_CALLING', legal: [noDashCall()]));
        expect(find.byKey(const Key('dash-no')), findsOneWidget);
        expect(find.byKey(const Key('dash-yes')), findsNothing);
      });

      // Play goes counter-clockwise: the next seat sits on my right, the one before it on my left.
      testWidgets('the next seat sits on the right, the one before on the left', (tester) async {
        await openTable(tester, viewJson(phase: 'DASH_CALLING', legal: [noDashCall()]));
        final next = tester.getCenter(find.byKey(const ValueKey('seat-score-1')));
        final before = tester.getCenter(find.byKey(const ValueKey('seat-score-3')));
        final across = tester.getCenter(find.byKey(const ValueKey('seat-score-2')));
        expect(next.dx, greaterThan(across.dx));
        expect(before.dx, lessThan(across.dx));
        for (var me = 0; me < 4; me++) {
          for (var seat = 0; seat < 4; seat++) {
            expect(seatAtSide(sideOf(seat, me), me), seat);
          }
        }
      });

      testWidgets('Pass goes out as it is, and the call panel has no Dash Call', (tester) async {
        await openTable(tester, callView);
        expect(find.byKey(const Key('call-dash')), findsNothing);
        await tester.tap(find.byKey(const Key('call-pass')));
        await tester.pump();
        expect(backend.match.moves.last['action'], pass());
        backend.match.refuse(1);
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableMoveRefused), findsOneWidget);
        expect(find.byKey(const Key('table-notice')), findsOneWidget);
        await letMovesTimeOut(tester);
        expect(find.byKey(const Key('table-notice')), findsNothing);
      });

      testWidgets('without Dash Call or calls left, only Pass shows', (tester) async {
        await openTable(tester, viewJson(legal: [pass()]));
        expect(find.byKey(const Key('call-pass')), findsOneWidget);
        expect(find.byKey(const Key('call-dash')), findsNothing);
        expect(find.byKey(const Key('call-submit')), findsNothing);
        expect(find.text(l10n.tableMinCall(4)), findsOneWidget);
        expect(find.text(l10n.tableNoCallYet), findsOneWidget);
      });

      // The first live game: a bot called 13 Sans first, and the panel showed a bare Pass.
      testWidgets('when nothing beats the highest call, the panel says why only Pass is left', (
        tester,
      ) async {
        await openTable(
          tester,
          viewJson(legal: [pass()], highestCall: {...bid(13, 'sans'), 'seat': 3}),
        );
        expect(find.byKey(const Key('call-none-left')), findsOneWidget);
        expect(
          textOf(tester, const Key('call-none-left')),
          l10n.tableNoHigherCall('13 ${l10n.tableSans}'),
        );
        expect(find.byKey(const Key('call-pass')), findsOneWidget);
        expect(find.byKey(const Key('call-submit')), findsNothing);
      });

      testWidgets('while a higher call is left, the panel shows no such line', (tester) async {
        await openTable(tester, callView);
        expect(find.byKey(const Key('call-none-left')), findsNothing);
      });

      testWidgets('estimation: 0 to the call, With and Dash, the risk rule says why', (
        tester,
      ) async {
        await openTable(
          tester,
          viewJson(
            phase: 'ESTIMATING',
            caller: 3,
            contract: bid(5, 'spades'),
            legal: [
              for (var n = 0; n <= 5; n++)
                if (n != 3) estimate(n),
            ],
            seats: [
              seatStatus(),
              seatStatus(estimate: 0),
              seatStatus(estimate: 4),
              seatStatus(lastCall: bid(5, 'spades'), estimate: 5),
            ],
          ),
        );
        expect(find.byKey(const Key('estimate-panel')), findsOneWidget);
        expect(find.byKey(const Key('table-trump')), findsOneWidget);
        expect(find.text(l10n.tableWith), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('estimate-panel')),
            matching: find.text(l10n.tableDash),
          ),
          findsOneWidget,
        );
        expect(textIn(tester, const ValueKey('seat-badge-1')), contains(l10n.tableDash));
        expect(textIn(tester, const ValueKey('seat-badge-2')), contains(l10n.seatSaid(4)));
        expect(textIn(tester, const ValueKey('seat-badge-3')), contains('5'));
        expect(enabled(tester, const Key('estimate-3')), isFalse);
        expect(find.byKey(const Key('estimate-risk-note')), findsOneWidget);
        expect(enabled(tester, const Key('estimate-submit')), isFalse);

        // The disabled number explains itself when tapped.
        await tester.tap(find.byKey(const Key('estimate-3')), warnIfMissed: false);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(l10n.tableRiskRule), findsNWidgets(2));
        await tester.pumpAndSettle(const Duration(seconds: 2));

        await tester.tap(find.byKey(const Key('estimate-5')));
        await tester.pump();
        expect(find.text(l10n.tableEstimateButton(5)), findsOneWidget);
        await tester.tap(find.byKey(const Key('estimate-submit')));
        await tester.pump();
        expect(backend.match.moves.single['action'], estimate(5));
        await letMovesTimeOut(tester);
      });

      final playView = viewJson(
        phase: 'PLAYING',
        caller: 0,
        contract: bid(5, 'spades'),
        totalEstimate: 14,
        balance: 'over',
        seats: [
          seatStatus(lastCall: bid(5, 'spades'), estimate: 5),
          seatStatus(estimate: 0),
          seatStatus(estimate: 3),
          seatStatus(estimate: 5),
        ],
        currentTrick: [
          {'seat': 1, 'card': card(9, 'h')},
          {'seat': 2, 'card': card(13, 'h')},
          {'seat': 3, 'card': card(2, 'h')},
        ],
        tricksWon: [2, 0, 1, 2],
        hand: [card(14, 's'), card(14, 'h'), card(3, 'h'), card(12, 'c')],
        legal: [play(card(14, 'h')), play(card(3, 'h'))],
      );

      // Dec 30: the table plays sideways on the phone, and the rest of the app turns again after.
      testWidgets('the table asks for landscape on a phone and lets go when left', (tester) async {
        final asked = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'SystemChrome.setPreferredOrientations') asked.add(call.arguments);
          return null;
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await openTable(tester, callView);
        expect(asked.first, [
          'DeviceOrientation.landscapeLeft',
          'DeviceOrientation.landscapeRight',
        ]);
        await tester.tap(find.byKey(const Key('table-leave')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('table-leave-confirm')));
        await tester.pumpAndSettle();
        expect(asked.last, <Object?>[]);
      });

      // Jan 1 (LAM-94): full screen at the table, the status and navigation bars back after.
      testWidgets('the table goes full screen on a phone and shows the bars again when left', (
        tester,
      ) async {
        final modes = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
          call,
        ) async {
          if (call.method == 'SystemChrome.setEnabledSystemUIMode') modes.add(call.arguments);
          if (call.method == 'SystemChrome.setEnabledSystemUIOverlays') modes.add(call.arguments);
          return null;
        });
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await openTable(tester, callView);
        expect(modes.first, 'SystemUiMode.immersiveSticky');
        await tester.tap(find.byKey(const Key('table-leave')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('table-leave-confirm')));
        await tester.pumpAndSettle();
        expect(modes.last, isNot('SystemUiMode.immersiveSticky'));
      });

      // Dec 30: the hand runs along the whole bottom with every card in full, and a move to choose
      // pops up in the middle of the screen, above the hand.
      for (final (orientation, size) in const [
        ('upright', Size(412, 915)),
        ('sideways', Size(915, 412)),
      ]) {
        for (final (name, view, panel) in [
          (
            'the Dash Call question',
            viewJson(phase: 'DASH_CALLING', legal: [dashCall(), noDashCall()]),
            'dash-panel',
          ),
          ('a call', callView, 'call-panel'),
        ]) {
          testWidgets('$orientation, $name pops up in the middle, above the hand', (tester) async {
            await openTable(tester, view);
            tester.view.physicalSize = size * 3;
            tester.view.devicePixelRatio = 3;
            await tester.pumpAndSettle();
            final popup = find.byKey(const Key('table-popup'));
            expect(find.descendant(of: popup, matching: find.byKey(Key(panel))), findsOneWidget);
            final box = tester.getRect(popup);
            expect((box.center.dx - size.width / 2).abs(), lessThan(1));
            final cards = find.byWidgetPredicate(
              (w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('hand-card-'),
            );
            for (final card in cards.evaluate()) {
              expect(tester.getRect(find.byWidget(card.widget)).top, greaterThan(box.bottom));
            }
            await letMovesTimeOut(tester);
          });
        }

        testWidgets('$orientation, the 13 cards span the bottom, straight and in order', (
          tester,
        ) async {
          await openTable(tester, viewJson(phase: 'DASH_CALLING', legal: [noDashCall()]));
          tester.view.physicalSize = size * 3;
          tester.view.devicePixelRatio = 3;
          await tester.pumpAndSettle();
          final cards = [
            for (final element
                in find
                    .byWidgetPredicate(
                      (w) =>
                          w.key is ValueKey &&
                          '${(w.key! as ValueKey).value}'.startsWith('hand-card-'),
                    )
                    .evaluate())
              tester.getRect(find.byWidget(element.widget)),
          ]..sort((a, b) => a.left.compareTo(b.left));
          expect(cards, hasLength(13));
          final sideways = orientation == 'sideways';
          expect(cards.first.width, FanHand.cardWidthOf(low: sideways));
          // From one edge of the screen to the other, all at one height (nothing tilted).
          expect(cards.first.left, lessThan(size.width * 0.12));
          expect(cards.last.right, greaterThan(size.width * 0.88));
          expect(cards.map((card) => card.top).toSet(), hasLength(1));
          if (sideways) {
            // Dec 31: bigger cards, overlapping a little: every card's corner shows in full, and
            // the cards may run off the bottom of the screen but their corners never do.
            for (var i = 1; i < cards.length; i++) {
              expect(cards[i].left - cards[i - 1].left, greaterThan(40));
            }
            expect(cards.first.top + 50, lessThan(size.height));
          }
        });
      }

      PlayingCardView handCard(WidgetTester tester, int id) => tester.widget<PlayingCardView>(
        find.descendant(
          of: find.byKey(ValueKey('hand-card-$id')),
          matching: find.byType(PlayingCardView),
        ),
      );

      testWidgets('estimates under 13 show their minus sign before the number', (tester) async {
        await openTable(
          tester,
          viewJson(
            phase: 'PLAYING',
            caller: 0,
            contract: bid(5, 'spades'),
            seats: [
              for (final n in [5, 0, 3, 4]) seatStatus(estimate: n),
            ],
            totalEstimate: 12,
            balance: 'under',
          ),
        );
        final chip = find.byKey(const Key('table-balance'));
        expect(textOf(tester, const Key('table-balance')), l10n.tableUnder(ltrIsolate('\u22121')));
        expectMinusFirst(tester, chip);
      });

      testWidgets('play: legal cards raised, the rest dimmed; tap twice to play', (tester) async {
        await openTable(tester, playView);
        expect(textOf(tester, const Key('table-balance')), l10n.tableOver(ltrIsolate('+1')));
        expect(textOf(tester, const Key('table-round')), l10n.tableRoundShort(3, 18));
        for (final id in [card(9, 'h'), card(13, 'h'), card(2, 'h')]) {
          expect(find.byKey(ValueKey('trick-card-$id')), findsOneWidget);
        }
        expect(handCard(tester, card(14, 'h')).dimmed, isFalse);
        expect(handCard(tester, card(14, 's')).dimmed, isTrue);
        expect(textOf(tester, const Key('table-turn')), contains('0:30'));
        expect(textOf(tester, const Key('table-me')), contains(l10n.tableYou));
        expect(
          textIn(tester, const ValueKey('seat-badge-3')),
          allOf(contains(l10n.seatWith(5)), contains(l10n.tarneebTook(2))),
        );

        // A card that can't be played does nothing.
        await tester.tap(find.byKey(ValueKey('hand-card-${card(14, 's')}')));
        await tester.tap(find.byKey(ValueKey('hand-card-${card(14, 's')}')));
        await tester.pump();
        expect(backend.match.moves, isEmpty);

        await tester.tap(find.byKey(ValueKey('hand-card-${card(14, 'h')}')));
        await tester.pump();
        expect(handCard(tester, card(14, 'h')).selected, isTrue);
        expect(backend.match.moves, isEmpty);
        await tester.tap(find.byKey(ValueKey('hand-card-${card(14, 'h')}')));
        await tester.pump();
        expect(backend.match.moves.single['action'], play(card(14, 'h')));
        expect(handCard(tester, card(14, 'h')).selected, isTrue);
        await letMovesTimeOut(tester);
      });

      testWidgets('a swipe up plays a card at once', (tester) async {
        await openTable(tester, playView);
        await tester.fling(
          find.byKey(ValueKey('hand-card-${card(3, 'h')}')),
          const Offset(0, -120),
          1000,
        );
        await tester.pump();
        expect(backend.match.moves.single['action'], play(card(3, 'h')));
        await letMovesTimeOut(tester);
      });

      testWidgets('a finished trick stays a moment, then goes to its winner', (tester) async {
        await openTable(tester, playView);
        backend.match.sendView(
          viewJson(
            version: 2,
            phase: 'PLAYING',
            caller: 0,
            contract: bid(5, 'spades'),
            turn: 2,
            completedTricks: [
              {
                'plays': [
                  {'seat': 1, 'card': card(9, 'h')},
                  {'seat': 2, 'card': card(13, 'h')},
                  {'seat': 3, 'card': card(2, 'h')},
                  {'seat': 0, 'card': card(14, 'h')},
                ],
                'winner': 0,
              },
            ],
            tricksWon: [3, 0, 1, 2],
            hand: [card(14, 's'), card(3, 'h'), card(12, 'c')],
          ),
        );
        await tester.pump();
        await tester.pump();
        // The finished trick stays on the felt, then goes to its winner.
        expect(find.byKey(ValueKey('trick-card-${card(14, 'h')}')), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(ValueKey('trick-card-${card(14, 'h')}')), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump(const Duration(milliseconds: 300));
        expect(find.byKey(ValueKey('trick-card-${card(14, 'h')}')), findsNothing);
        expect(find.byKey(const Key('trick-area')), findsOneWidget);
      });

      testWidgets('the next lead while a trick slides away replaces it at once', (tester) async {
        await openTable(tester, playView);
        Map<String, Object?> after(int version, List<Map<String, Object?>> current) => viewJson(
          version: version,
          phase: 'PLAYING',
          caller: 0,
          contract: bid(5, 'spades'),
          currentTrick: current,
          completedTricks: [
            {
              'plays': [
                {'seat': 1, 'card': card(9, 'h')},
                {'seat': 2, 'card': card(13, 'h')},
                {'seat': 3, 'card': card(2, 'h')},
                {'seat': 0, 'card': card(14, 'h')},
              ],
              'winner': 0,
            },
          ],
          hand: [card(14, 's'), card(3, 'h'), card(12, 'c')],
        );
        backend.match.sendView(after(2, const []));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1000));
        // Mid-slide, the winner leads again.
        backend.match.sendView(
          after(3, [
            {'seat': 0, 'card': card(12, 'c')},
          ]),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(tester.takeException(), isNull);
        expect(find.byKey(ValueKey('trick-card-${card(12, 'c')}')), findsOneWidget);
        expect(find.byKey(ValueKey('trick-card-${card(14, 'h')}')), findsNothing);
      });

      testWidgets('the clock counts down; "auto" shows while a bot covers', (tester) async {
        await openTable(
          tester,
          viewJson(
            legal: [pass()],
            deadline: clock.now().add(const Duration(seconds: 21, milliseconds: 500)),
          ),
        );
        int secondsLeft() {
          final text = textOf(tester, const Key('table-turn'));
          final clock = RegExp(r'(\d+):(\d\d)').firstMatch(text)!;
          return int.parse(clock[1]!) * 60 + int.parse(clock[2]!);
        }

        final first = secondsLeft();
        expect(first, inInclusiveRange(19, 21));
        await tester.pump(const Duration(seconds: 5));
        expect(secondsLeft(), first - 5);
        await tester.pump(const Duration(seconds: 30));
        expect(textOf(tester, const Key('table-turn')), l10n.tableYourTurn('0:00'));

        backend.match
          ..sendEvent(matchId, 2, {'type': 'AUTO_PLAYED', 'seat': 3, 'reason': 'AWAY'})
          ..sendEvent(matchId, 2, {'type': 'PASSED', 'seat': 3});
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('seat-auto-3')), findsOneWidget);
        expect(find.text(l10n.tableAuto), findsOneWidget);
      });

      testWidgets('a dropped connection shows the reconnecting banner', (tester) async {
        await openTable(tester, callView);
        backend.sockets.lastMatch.serverDisconnect();
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('table-reconnecting')), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 2));
        expect(find.byKey(const Key('table-reconnecting')), findsNothing);
      });

      testWidgets('everyone passed: a new deal is coming', (tester) async {
        await openTable(tester, viewJson(status: 'BETWEEN_ROUNDS', phase: 'REDEAL', turn: null));
        expect(find.byKey(const Key('table-redeal')), findsOneWidget);
        expect(find.byKey(const Key('round-over')), findsNothing);
      });

      final scoredView = viewJson(
        status: 'BETWEEN_ROUNDS',
        phase: 'ENDED',
        turn: null,
        caller: 0,
        contract: bid(5, 'spades'),
        totalEstimate: 14,
        balance: 'over',
        history: [roundRecord()],
        totals: [25, 23, -1, -11],
        hand: const [],
      );

      testWidgets('after a round: the points at the seats, how the call went, the next deal', (
        tester,
      ) async {
        await openTable(tester, callView);
        backend.match.sendView({...scoredView, 'version': 2});
        await tester.pump();
        await tester.pump();
        expect(find.byKey(const Key('round-over')), findsOneWidget);
        expect(textIn(tester, const Key('round-outcome')), l10n.estimationYouMade('5 \uFFFC'));
        for (final (seat, points) in ['+25', '+23', '\u22121', '\u221211'].indexed) {
          expect(textIn(tester, ValueKey('seat-points-$seat')), points);
        }
        expect(find.text(l10n.tableNextRound(4)), findsOneWidget);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text(l10n.tableNextRound(2)), findsOneWidget);

        // The strip has the round and the check of its deal.
        await tester.tap(find.byKey(const Key('score-strip-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('deal-verified')), findsOneWidget);
        await tester.tap(find.byKey(const Key('deal-details')));
        await tester.pumpAndSettle();
        expect(find.textContaining('ae0500e5', findRichText: true), findsOneWidget);
        await tester.tap(
          find.text(
            MaterialLocalizations.of(tester.element(find.byType(AlertDialog))).closeButtonLabel,
          ),
        );
        await tester.pumpAndSettle();
      });

      testWidgets('the strip lists every round and the totals', (tester) async {
        await openTable(tester, callView);
        await tester.tap(find.byKey(const Key('score-strip-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('score-strip-empty')), findsOneWidget);
        // It stays open and takes the next round in.

        await send(
          tester,
          viewJson(
            version: 2,
            legal: [pass()],
            history: [roundRecord()],
            totals: [25, 23, -1, -11],
          ),
        );
        expect(find.byKey(const ValueKey('strip-round-3')), findsOneWidget);
        expect(textIn(tester, const ValueKey('strip-total-3')), '\u221211');
        expect(find.text('+23'), findsOneWidget);
      });

      testWidgets('the match is over: places, totals and the way home', (tester) async {
        await openTable(
          tester,
          viewJson(
            status: 'ENDED',
            phase: 'ENDED',
            turn: null,
            totals: [120, 80, 80, 40],
            ranking: [
              {'seat': 0, 'total': 120, 'place': 1},
              {'seat': 1, 'total': 80, 'place': 2},
              {'seat': 2, 'total': 80, 'place': 2},
              {'seat': 3, 'total': 40, 'place': 4},
            ],
          ),
        );
        expect(find.text(l10n.resultsYouWon), findsOneWidget);
        expect(find.byKey(const ValueKey('standing-2')), findsOneWidget);
        expect(find.text(l10n.resultsNameTotal(l10n.tableYou, ltrIsolate('120'))), findsOneWidget);
        await tester.tap(find.byKey(const Key('match-back-home')));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('leaving asks first, then a bot takes the seat', (tester) async {
        await openTable(tester, callView);
        backend.rooms.openRoomAs(backend.currentUser);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(l10n.tableLeaveTitle), findsOneWidget);
        await tester.tap(find.text(l10n.actionCancel));
        await tester.pumpAndSettle();
        expect(find.byType(TableScreen), findsOneWidget);

        await tester.tap(find.byKey(const Key('table-leave')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('table-leave-confirm')));
        await tester.pumpAndSettle();
        expect(backend.rooms.received.last.$1, 'room:leave');
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('a match of a game this version does not have says to update', (tester) async {
        backend.match.refuseJoin = 'APP_UPDATE_REQUIRED';
        await openTable(tester, callView);
        expect(find.text(l10n.errorAppUpdateRequired), findsOneWidget);
        expect(find.byKey(const Key('call-panel')), findsNothing);
        await tester.tap(find.byKey(const Key('table-back-home')));
        await tester.pumpAndSettle();
        expect(find.byType(HomeScreen), findsOneWidget);
      });

      testWidgets('a match that does not open offers a retry and the way home', (tester) async {
        backend.match.refuseJoin = 'MATCH_NOT_FOUND';
        await openTable(tester, callView);
        expect(find.byKey(const Key('table-load-failed')), findsOneWidget);
        await tester.tap(find.byKey(const Key('table-retry')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('call-panel')), findsOneWidget);
        expect(sideOf(1, 0), TableSide.right);
      });
    });
  }
}
