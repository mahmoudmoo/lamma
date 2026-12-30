import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/results_view.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';
import 'package:lamma/features/rooms/presentation/lobby_screen.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/fonts.dart';
import '../friends/friends_test_helpers.dart';
import 'match_fixtures.dart';
import 'tarneeb_fixtures.dart';

/// LAM-76: the Tarneeb table. Seat 0 is the player, Ahmed (2) their partner; a bot (1) and
/// Sara (3) are the other team.
void main() {
  // Real glyph widths, so the layout checks mean something.
  setUpAll(loadAppFonts);

  test('a view reads its bids, contract, teams and scored rounds', () {
    final view =
        MatchView.fromJson(
              tarneebView(
                seat: 1,
                legal: [pass(), tarneebBid(7, 'spades')],
                seats: [
                  tarneebSeat(lastBid: bid(7, 'hearts')),
                  tarneebSeat(),
                  tarneebSeat(passed: true),
                  tarneebSeat(),
                ],
                highestBid: {...bid(7, 'hearts'), 'seat': 0},
                history: [
                  tarneebRecord(),
                  tarneebRecord(buyer: 3, teamTricks: const [7, 6], scores: const [7, -8]),
                ],
                totals: const [16, -8],
              ),
            )
            as TarneebMatchView;
    expect(view.legal, const [PassAction(), BidAction(7, Trump.spades)]);
    expect(MatchAction.fromJson(view.legal.last.toJson()).hashCode, view.legal.last.hashCode);
    expect(view.houseRules, TarneebRules.standard);
    expect(view.round.phase, RoundPhase.bidding);
    expect(view.round.highestBid, const Bid(7, Trump.hearts));
    expect(view.round.highestBidder, 0);
    expect(view.round.seats[2].passed, isTrue);
    expect((view.myTeam, view.otherTeam, partnerOf(1)), (1, 0, 3));
    expect(view.history.first.outcome.made, isTrue);
    expect(view.history.last.outcome.made, isFalse);
    expect(view.history.last.outcome.buyingTeam, 1);
    expect(view.history.last.outcome.kaboot, isFalse);
  });

  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Tarneeb table (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);
      late FakeBackend backend;
      late Me me;

      setUp(() {
        backend = FakeBackend();
        me = backend.seed(
          email: 'mahmoud@lamma.example',
          password: 'pw',
          username: 'mahmoud',
          displayName: 'Mahmoud',
        );
      });

      Future<void> openTable(
        WidgetTester tester,
        Map<String, Object?> view, {
        Size size = const Size(412, 915),
        double textScale = 1,
        List<MatchPlayer>? players,
        String roomId = 'room-x',
      }) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        backend.match.open(matchId, players ?? samplePlayers(), view, roomId: roomId);
        final container = await pumpSignedIn(
          tester,
          backend: backend,
          email: 'mahmoud@lamma.example',
          locale: locale,
        );
        // After the app is up: starting it sets the usual phone size.
        tester.view.physicalSize = size * 3;
        tester.view.devicePixelRatio = 3;
        container.read(routerProvider).go(AppRoutes.match(matchId));
        await tester.pumpAndSettle();
      }

      Future<void> send(WidgetTester tester, Map<String, Object?> view) async {
        backend.match.sendView(view);
        await tester.pumpAndSettle();
      }

      Future<void> letMovesTimeOut(WidgetTester tester) async {
        await tester.pump(TableController.answerTimeout);
        await tester.pump(const Duration(seconds: 4));
      }

      /// Everything written under [key], drawn suits as U+FFFC.
      String textIn(WidgetTester tester, Key key) => tester
          .widgetList<RichText>(
            find.descendant(of: find.byKey(key), matching: find.byType(RichText), matchRoot: true),
          )
          .map((text) => text.text.toPlainText())
          .join(' ');

      bool suitEnabled(WidgetTester tester, String suit) =>
          tester.widget<InkWell>(find.byKey(Key('call-trump-$suit'))).onTap != null;

      Set<String> suitsOn(WidgetTester tester) => {
        for (final suit in ['clubs', 'diamonds', 'hearts', 'spades'])
          if (suitEnabled(tester, suit)) suit,
      };

      String count(WidgetTester tester) =>
          tester.widget<Text>(find.byKey(const Key('call-count'))).data!;

      Future<void> tapKey(WidgetTester tester, String key) async {
        await tester.tap(find.byKey(Key(key)));
        await tester.pump();
      }

      final afterSevenHearts = tarneebView(
        legal: [pass(), ...bidsAbove(7, 'hearts')],
        seats: [
          tarneebSeat(),
          tarneebSeat(passed: true),
          tarneebSeat(),
          tarneebSeat(lastBid: bid(7, 'hearts')),
        ],
        highestBid: {...bid(7, 'hearts'), 'seat': 3},
      );

      Map<String, Object?> playing({
        int buyer = 3,
        Map<String, Object?>? contract,
        int version = 1,
        int? turn = 0,
        List<Map<String, Object?>> trick = const [],
      }) => tarneebView(
        version: version,
        phase: 'PLAYING',
        turn: turn,
        buyer: buyer,
        contract: contract ?? bid(8, 'spades'),
        totals: const [12, -9],
        teamTricks: const [2, 5],
        currentTrick: trick,
        legal: turn == 0 ? [for (final id in sampleHand) play(id)] : const [],
      );

      testWidgets('after 7♥ only 7♠ and the eights and up can be bid', (tester) async {
        await openTable(tester, afterSevenHearts);
        expect(find.byKey(const Key('bid-panel')), findsOneWidget);
        expect(textIn(tester, const Key('bid-highest')), allOf(contains('7'), contains('Sara')));
        expect(find.byKey(const Key('call-trump-sans')), findsNothing);
        expect(count(tester), '7');
        expect(suitsOn(tester), {'spades'});
        for (var tricks = 8; tricks <= 13; tricks++) {
          await tapKey(tester, 'call-more');
          expect(count(tester), '$tricks');
          expect(suitsOn(tester), {'clubs', 'diamonds', 'hearts', 'spades'});
        }
        // Thirteen is the end.
        await tapKey(tester, 'call-more');
        expect(count(tester), '13');
      });

      testWidgets('a bid is a number and a trump sent together', (tester) async {
        await openTable(tester, afterSevenHearts);
        await tapKey(tester, 'call-more');
        await tapKey(tester, 'call-trump-hearts');
        await tapKey(tester, 'bid-submit');
        expect(backend.match.moves.single['action'], tarneebBid(8, 'hearts'));
        expect(find.text(l10n.tablePending), findsOneWidget);
        expect(tester.widget<OutlinedButton>(find.byKey(const Key('bid-pass'))).enabled, isFalse);

        // Hearts can't be bid at 7: back there the choice falls to the one suit that can.
        await letMovesTimeOut(tester);
        await tapKey(tester, 'call-fewer');
        await tapKey(tester, 'bid-submit');
        expect(backend.match.moves.last['action'], tarneebBid(7, 'spades'));
        await letMovesTimeOut(tester);
      });

      testWidgets('passing is final: the seat says so and is not asked again', (tester) async {
        await openTable(tester, afterSevenHearts);
        await tapKey(tester, 'bid-pass');
        expect(backend.match.moves.single['action'], pass());
        await send(
          tester,
          tarneebView(
            version: 2,
            turn: 2,
            seats: [
              tarneebSeat(passed: true),
              tarneebSeat(passed: true),
              tarneebSeat(),
              tarneebSeat(lastBid: bid(7, 'hearts')),
            ],
            highestBid: {...bid(7, 'hearts'), 'seat': 3},
          ),
        );
        expect(find.byKey(const Key('bid-panel')), findsNothing);
        expect(textIn(tester, const Key('table-me')), contains(l10n.tablePassed));
        expect(textIn(tester, const ValueKey('seat-badge-1')), l10n.tablePassed);
        expect(textIn(tester, const Key('bid-box')), allOf(contains('7'), contains('Sara')));
        await letMovesTimeOut(tester);
      });

      testWidgets('the first bidder sees the lowest bid; a partner’s bid names them so', (
        tester,
      ) async {
        await openTable(tester, tarneebView(legal: [pass(), ...bidsAbove()]));
        expect(textIn(tester, const Key('bid-highest')), l10n.tableMinCall(7));
        expect(suitsOn(tester), hasLength(4));
        expect(find.byKey(const ValueKey('seat-tag-2')), findsOneWidget);
        expect(find.byKey(const ValueKey('seat-tag-1')), findsNothing);
        expect(find.byKey(const ValueKey('seat-tag-3')), findsNothing);

        await send(
          tester,
          tarneebView(
            version: 2,
            legal: [pass(), ...bidsAbove(9, 'clubs')],
            highestBid: {...bid(9, 'clubs'), 'seat': 2},
          ),
        );
        expect(textIn(tester, const Key('bid-highest')), contains(l10n.tarneebPartner));
        expect(count(tester), '9');
      });

      testWidgets('nobody bid yet while others think', (tester) async {
        await openTable(tester, tarneebView(turn: 1));
        expect(find.text(l10n.tarneebNoBidYet), findsOneWidget);
        expect(find.byKey(const Key('bid-panel')), findsNothing);
      });

      testWidgets('all four pass: the cards are dealt again', (tester) async {
        await openTable(tester, tarneebView(status: 'BETWEEN_ROUNDS', phase: 'REDEAL', turn: null));
        expect(find.text(l10n.tableRedeal), findsOneWidget);
        expect(find.byKey(const Key('round-over')), findsNothing);
        await send(tester, tarneebView(version: 2, legal: [pass(), ...bidsAbove()]));
        expect(find.byKey(const Key('bid-panel')), findsOneWidget);
      });

      testWidgets('13♠ ends the bidding and play starts at once', (tester) async {
        await openTable(
          tester,
          tarneebView(
            legal: [pass(), tarneebBid(13, 'spades')],
            highestBid: {...bid(13, 'hearts'), 'seat': 3},
          ),
        );
        expect(count(tester), '13');
        expect(suitsOn(tester), {'spades'});
        await tapKey(tester, 'bid-submit');
        expect(backend.match.moves.single['action'], tarneebBid(13, 'spades'));
        await send(tester, playing(buyer: 0, contract: bid(13, 'spades'), version: 2));
        expect(find.byKey(const Key('bid-panel')), findsNothing);
        expect(textIn(tester, const Key('table-buyer')), contains('13'));
        expect(textIn(tester, const Key('table-buyer')), contains(l10n.tableYou));
        await letMovesTimeOut(tester);
      });

      testWidgets('during play: trump, buyer, bid, tricks and totals per team', (tester) async {
        await openTable(tester, playing());
        expect(textIn(tester, const Key('table-buyer')), allOf(contains('Sara'), contains('8')));
        expect(find.byKey(const Key('table-trump')), findsOneWidget);
        expect(
          [for (var seat = 0; seat < 4; seat++) textIn(tester, ValueKey('seat-score-$seat'))],
          ['12', '−9', '12', '−9'],
        );
        expect(textIn(tester, const Key('table-round')), contains(l10n.rulesSummaryTarget(31)));
        expect(textIn(tester, const ValueKey('team-tricks-0')), l10n.tarneebTook(2));
        expect(textIn(tester, const ValueKey('team-tricks-1')), l10n.tarneebTookOf(5, 8));
        expect(find.byKey(const ValueKey('seat-badge-3')), findsOneWidget);
        expect(find.byKey(const ValueKey('seat-badge-1')), findsNothing);
        expect(find.byKey(const ValueKey('seat-tag-2')), findsOneWidget);
        // The player's team reads first.
        final mine = tester.getCenter(find.byKey(const ValueKey('team-0'))).dx;
        final others = tester.getCenter(find.byKey(const ValueKey('team-1'))).dx;
        expect(locale.languageCode == 'ar' ? mine > others : mine < others, isTrue);

        // Tap to raise, tap again to play, as in every game. The row overlaps on a narrow phone, so
        // the tap goes where the card shows: its left edge.
        final ace = find.byKey(ValueKey('hand-card-${card(14, 's')}'));
        await tester.tapAt(tester.getTopLeft(ace) + const Offset(8, 40));
        await tester.pump();
        await tester.tapAt(tester.getTopLeft(ace) + const Offset(8, 40));
        await tester.pump();
        expect(backend.match.moves.single['action'], play(card(14, 's')));
        await letMovesTimeOut(tester);
      });

      testWidgets('the clock runs, and a bot that plays for an away player is marked', (
        tester,
      ) async {
        final now = DateTime.utc(2026, 12, 29, 12);
        await withClock(Clock.fixed(now), () async {
          await openTable(
            tester,
            tarneebView(
              legal: [pass(), ...bidsAbove()],
              deadline: now.add(const Duration(seconds: 21)),
            ),
          );
          expect(find.textContaining('21'), findsWidgets);
          backend.match.sendEvent(matchId, 2, {'type': 'AUTO_PLAYED', 'seat': 2, 'reason': 'AWAY'});
          backend.match.sendEvent(matchId, 2, {
            'type': 'BID_MADE',
            'seat': 2,
            'bid': bid(7, 'clubs'),
          });
          await tester.pumpAndSettle();
          expect(find.text(l10n.tableAuto), findsOneWidget);
          // Back, and bidding by themself.
          backend.match.sendEvent(matchId, 2, {
            'type': 'BID_MADE',
            'seat': 2,
            'bid': bid(8, 'clubs'),
          });
          await tester.pumpAndSettle();
          expect(find.text(l10n.tableAuto), findsNothing);
        });
      });

      testWidgets('a reconnect picks up the bidding, then the play, where they are', (
        tester,
      ) async {
        await openTable(tester, afterSevenHearts);
        await tapKey(tester, 'call-more');

        Future<void> reconnect(Map<String, Object?> now) async {
          backend.sockets.lastMatch.serverDisconnect();
          await tester.pump();
          backend.match.views[matchId] = now;
          await tester.pump(const Duration(seconds: 2));
          await tester.pumpAndSettle();
        }

        // Still my turn with the same choices: what I was picking stays.
        await reconnect({...afterSevenHearts, 'version': 2});
        expect(find.byKey(const Key('bid-panel')), findsOneWidget);
        expect(count(tester), '8');
        expect(backend.match.joins, hasLength(2));

        await reconnect(
          playing(
            version: 9,
            trick: [
              {'seat': 3, 'card': card(5, 'd')},
            ],
          ),
        );
        expect(find.byKey(const Key('bid-panel')), findsNothing);
        expect(textIn(tester, const ValueKey('team-tricks-1')), l10n.tarneebTookOf(5, 8));
        expect(find.byType(PlayingCardView), findsNWidgets(sampleHand.length + 1));
      });

      Map<String, Object?> scored(Map<String, Object?> record, List<int> totals) => tarneebView(
        status: 'BETWEEN_ROUNDS',
        phase: 'ENDED',
        turn: null,
        roundNumber: 1,
        history: [record],
        totals: totals,
      );

      testWidgets('after a round the bid was made: the points, the next deal, the deal’s check', (
        tester,
      ) async {
        await openTable(tester, scored(tarneebRecord(), const [9, 0]));
        expect(find.byKey(const Key('round-over')), findsOneWidget);
        expect(textIn(tester, const Key('round-outcome')), l10n.tarneebYouMade('8 \uFFFC'));
        expect(find.byKey(const Key('round-over-next')), findsOneWidget);
        expect(
          [for (var seat = 0; seat < 4; seat++) textIn(tester, ValueKey('seat-score-$seat'))],
          ['9', '0', '9', '0'],
        );
        await tester.tap(find.byKey(const Key('score-strip-tab')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('deal-verified')), findsOneWidget);
        expect(find.text(l10n.tarneebDealVerifiedBody), findsOneWidget);
      });

      testWidgets('after a round the bid was missed: it comes off that team', (tester) async {
        await openTable(
          tester,
          scored(tarneebRecord(buyer: 3, teamTricks: const [7, 6], scores: const [7, -8]), const [
            7,
            -8,
          ]),
        );
        expect(textIn(tester, const Key('round-outcome')), l10n.tarneebMissed('Sara', '8 \uFFFC'));
        expect(textIn(tester, const ValueKey('seat-points-3')), '−8');
        expect(textIn(tester, const ValueKey('seat-points-0')), '+7');
      });

      for (final made in [true, false]) {
        testWidgets('after a round: a bid of 13 ${made ? 'made' : 'missed'}', (tester) async {
          await openTable(
            tester,
            scored(
              tarneebRecord(
                buyer: 2,
                contract: bid(13, 'hearts'),
                teamTricks: made ? const [13, 0] : const [12, 1],
                scores: made ? const [26, 0] : const [-26, 1],
              ),
              made ? const [26, 0] : const [-26, 1],
            ),
          );
          const call = '13 \uFFFC';
          expect(
            textIn(tester, const Key('round-outcome')),
            made ? l10n.tarneebMade('Ahmed', call) : l10n.tarneebMissed('Ahmed', call),
          );
          expect(textIn(tester, const ValueKey('seat-points-0')), made ? '+26' : '−26');
        });
      }

      testWidgets('the strip has a column per team', (tester) async {
        await openTable(
          tester,
          tarneebView(
            legal: [pass(), ...bidsAbove()],
            totals: const [16, -8],
            history: [
              tarneebRecord(),
              tarneebRecord(
                roundNumber: 2,
                buyer: 3,
                teamTricks: const [7, 6],
                scores: const [7, -8],
              ),
            ],
          ),
        );
        await tester.tap(find.byKey(const Key('score-strip-tab')));
        await tester.pumpAndSettle();
        expect(find.text(l10n.tarneebBidColumn), findsOneWidget);
        expect(textIn(tester, const ValueKey('strip-total-1')), '16');
        expect(textIn(tester, const ValueKey('strip-total-2')), '−8');
      });

      Map<String, Object?> ended(List<int> totals) => tarneebView(
        status: 'ENDED',
        phase: 'ENDED',
        turn: null,
        totals: totals,
        ranking: teamRanking(totals),
        history: [
          tarneebRecord(),
          tarneebRecord(roundNumber: 2, buyer: 3, teamTricks: const [4, 9], scores: const [0, 9]),
        ],
      );

      testWidgets('the player’s team won: both partners, the last round and their numbers', (
        tester,
      ) async {
        await openTable(tester, ended(const [33, 12]));
        expect(find.byType(ResultsView), findsOneWidget);
        expect(find.text(l10n.tarneebYourTeamWon), findsOneWidget);
        expect(textIn(tester, const ValueKey('team-result-0')), contains('Ahmed'));
        expect(textIn(tester, const ValueKey('team-result-total-0')), '33');
        expect(
          tester.getTopLeft(find.byKey(const ValueKey('team-result-0'))).dy,
          lessThan(tester.getTopLeft(find.byKey(const ValueKey('team-result-1'))).dy),
        );
        expect(textIn(tester, const Key('results-last-round')), contains('Sara'));
        expect(find.text(l10n.resultsBestRoundValue(1, ltrIsolate('+9'))), findsOneWidget);
        expect(find.text(l10n.resultsMadeItValue(1, 1)), findsOneWidget);
      });

      testWidgets('the other team won, and the player’s never bought', (tester) async {
        final view = ended(const [5, 31]);
        (view['view']! as Map)['history'] = [
          tarneebRecord(buyer: 1, teamTricks: const [4, 9], scores: const [0, 9]),
        ];
        await openTable(tester, view);
        expect(find.text(l10n.tarneebOtherTeamWon), findsOneWidget);
        expect(find.text(l10n.tarneebNeverBought), findsOneWidget);
      });

      testWidgets('the host asks for a rematch with the same partners', (tester) async {
        final roomId = backend.rooms.openRoomAs(me);
        backend.rooms.rooms[roomId]!.rules = TarneebRules.standard;
        backend.rooms.finishMatch(roomId);
        await openTable(tester, ended(const [33, 12]), roomId: roomId);
        expect(find.text(l10n.tarneebRematch), findsOneWidget);
        await tester.tap(find.byKey(const Key('results-rematch')));
        await tester.pump();
        await tester.pump();
        expect(backend.rooms.received.last.$1, 'room:rematch');
        expect(find.byType(LobbyScreen), findsOneWidget);
        expect(find.byKey(const Key('lobby-teams')), findsOneWidget);
      });

      // Long names and large text on the smallest phone: an overflow fails the test by itself.
      for (final size in const [Size(360, 800), Size(412, 915)]) {
        testWidgets('fits ${size.width.toInt()}×${size.height.toInt()} with long names, 1.3× text', (
          tester,
        ) async {
          const long = 'Abdelrahman Mohamed Abdelaziz';
          final players = [
            for (var seat = 0; seat < 4; seat++)
              MatchPlayer(seat: seat, userId: 'u$seat', username: 'u$seat', displayName: long),
          ];
          await openTable(tester, afterSevenHearts, size: size, textScale: 1.3, players: players);
          final screen = Offset.zero & size;
          Rect rect(Key key) => tester.getRect(find.byKey(key));
          for (final key in const [Key('bid-pass'), Key('bid-submit'), Key('bid-highest')]) {
            expect(screen.contains(rect(key).center), isTrue, reason: '$key');
          }
          // The bid pops up in the middle (Dec 30); it may cover a side seat while open, never the
          // hand the player chooses by.
          final hand = find.byWidgetPredicate(
            (w) => w.key is ValueKey && '${(w.key! as ValueKey).value}'.startsWith('hand-card-'),
          );
          expect(rect(const Key('bid-panel')).bottom, lessThan(tester.getRect(hand.first).top));

          await send(tester, playing(version: 2, turn: 1));
          expect(
            rect(const ValueKey('seat-tag-2')).overlaps(rect(const Key('team-strip'))),
            isFalse,
          );
          await send(tester, {
            ...scored(
              tarneebRecord(buyer: 3, teamTricks: const [7, 6], scores: const [7, -8]),
              const [7, -8],
            ),
            'version': 3,
          });
          expect(find.byKey(const Key('round-over')), findsOneWidget);
          await send(tester, {
            ...ended(const [33, 12]),
            'version': 4,
          });
          expect(find.byType(ResultsView), findsOneWidget);
          expect(find.byType(TableScreen), findsOneWidget);
        });
      }
    });
  }
}
