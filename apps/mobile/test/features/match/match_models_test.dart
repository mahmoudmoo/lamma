import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/match/data/match_events.dart';
import 'package:lamma/features/match/domain/deal_check.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';

import 'match_fixtures.dart';

EstimationMatchView _estimation(Map<String, Object?> json) =>
    MatchView.fromJson(json) as EstimationMatchView;

void main() {
  group('PlayingCard', () {
    test('reads ids the way GAME_RULES §2 numbers them', () {
      expect(PlayingCard(card(2, 'c')).toString(), '2♣');
      expect(PlayingCard(card(14, 's')).toString(), 'A♠');
      expect(PlayingCard(card(10, 'h')).rankLabel, '10');
      expect(PlayingCard(card(11, 'd')).rankLabel, 'J');
      expect(PlayingCard(card(12, 'd')).rankLabel, 'Q');
      expect(PlayingCard(card(13, 'd')).rankLabel, 'K');
      expect(const PlayingCard(51).suit, Suit.spades);
      expect(const PlayingCard(0).suit.isRed, isFalse);
      expect(PlayingCard(card(5, 'h')).suit.isRed, isTrue);
      expect(Suit.hearts.glyph, '♥\uFE0E');
    });

    test('sorts a hand by suit (♠ ♥ ♣ ♦), high to low', () {
      final hand = [for (final id in sampleHand.reversed) PlayingCard(id)]..sort();
      expect(hand.map((c) => c.id), sampleHand);
    });

    test('refuses ids outside the deck', () {
      expect(() => PlayingCard.fromJson(52), throwsFormatException);
      expect(() => PlayingCard.fromJson(-1), throwsFormatException);
      expect(PlayingCard.fromJson(7), const PlayingCard(7));
      expect(const PlayingCard(7).hashCode, const PlayingCard(7).hashCode);
    });

    test('trumps read their wire names', () {
      expect(Trump.parse('sans').suit, isNull);
      expect(Trump.parse('hearts').suit, Suit.hearts);
      expect(() => Trump.parse('jokers'), throwsFormatException);
    });
  });

  group('MatchAction', () {
    test('every move goes to and from its wire shape', () {
      final actions = [
        const PassAction(),
        const DashCallAction(),
        const CallAction(5, Trump.spades),
        const EstimateAction(3),
        const PlayCardAction(PlayingCard(40)),
      ];
      for (final action in actions) {
        expect(MatchAction.fromJson(action.toJson()), action);
        expect(MatchAction.fromJson(action.toJson()).hashCode, action.hashCode);
      }
      expect(call(5, 'spades'), const CallAction(5, Trump.spades).toJson());
      expect(() => MatchAction.fromJson({'type': 'SURRENDER'}), throwsFormatException);
    });
  });

  group('MatchView', () {
    test('reads a view in the call phase', () {
      final view = _estimation(
        viewJson(
          legal: [pass(), call(5, 'spades')],
          seats: [
            seatStatus(),
            seatStatus(dashCall: true),
            seatStatus(passed: true),
            seatStatus(lastCall: bid(4, 'hearts')),
          ],
          highestCall: {...bid(4, 'hearts'), 'seat': 3},
          deadline: DateTime.utc(2026, 12, 18, 12),
        ),
      );
      expect(view.matchId, matchId);
      expect(view.deadline, DateTime.utc(2026, 12, 18, 12));
      expect(view.legal, [const PassAction(), const CallAction(5, Trump.spades)]);
      expect(view.myTurn, isTrue);
      expect(view.rules.rounds, 18);
      expect(view.rules.riskRule, isTrue);
      expect(view.rules.turnTimeout, const Duration(seconds: 30));
      expect(view.status, MatchStatus.inRound);
      expect(view.round.phase, RoundPhase.calling);
      expect(view.round.highestCall, const Bid(4, Trump.hearts));
      expect(view.round.highestCaller, 3);
      expect(view.round.seats[1].dashCall, isTrue);
      expect(view.round.seats[2].passed, isTrue);
      expect(view.round.seats[3].lastCall, const Bid(4, Trump.hearts));
      expect(view.round.hand, hasLength(13));
      expect(view.round.ledSuit, isNull);
    });

    test('reads a trick, a scored round and the final ranking', () {
      final view = _estimation(
        viewJson(
          status: 'ENDED',
          phase: 'PLAYING',
          turn: null,
          caller: 0,
          contract: bid(5, 'spades'),
          totalEstimate: 14,
          balance: 'over',
          currentTrick: [
            {'seat': 1, 'card': card(9, 'h')},
          ],
          completedTricks: [
            {
              'plays': [
                for (var s = 0; s < 4; s++) {'seat': s, 'card': card(2 + s, 'c')},
              ],
              'winner': 3,
            },
          ],
          history: [roundRecord()],
          ranking: [
            {'seat': 0, 'total': 25, 'place': 1},
          ],
        ),
      );
      expect(view.myTurn, isFalse);
      expect(view.round.ledSuit, Suit.hearts);
      expect(view.round.balance, Balance.over);
      expect(view.round.completedTricks.single.winner, 3);
      expect(view.round.completedTricks.single.plays, hasLength(4));
      final record = view.history.single;
      expect(record.balance, Balance.over);
      expect(record.scores[3].rows.map((r) => r.kind), ['missed', 'with']);
      expect(record.scores[0].total, 25);
      expect(record.scores[0].made, isTrue);
      expect(view.ranking!.single.place, 1);
      expect(Balance.parse(null), isNull);
      expect(() => MatchStatus.parse('PAUSED'), throwsFormatException);
      expect(() => RoundPhase.parse('SURRENDER'), throwsFormatException);
    });

    test('events, refusals, acks and players', () {
      final event = MatchEvent.fromJson(const {
        'matchId': matchId,
        'version': 4,
        'event': {'type': 'AUTO_PLAYED', 'seat': 2, 'reason': 'AWAY'},
      });
      expect((event.type, event.seat, event.version), ('AUTO_PLAYED', 2, 4));
      final refusal = MatchRefusal.fromJson(const {
        'clientSeq': 3,
        'code': 'ILLEGAL_ACTION',
        'reason': 'NOT_YOUR_TURN',
        'message': 'x',
      });
      expect(
        (refusal.clientSeq, refusal.code, refusal.reason),
        (3, 'ILLEGAL_ACTION', 'NOT_YOUR_TURN'),
      );
      expect(decodeMatchAck({'ok': true, 'seat': 2}), 2);
      expect(
        () => decodeMatchAck({
          'ok': false,
          'error': {'code': 'NOT_IN_MATCH', 'message': 'No'},
        }),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notInMatch)),
      );
      final bot = MatchPlayer.fromJson(const {'seat': 1, 'user': null, 'botLevel': 'EASY'});
      expect(bot.isBot, isTrue);
      final human = MatchPlayer.fromJson(const {
        'seat': 0,
        'user': {'id': 'u', 'username': 'nour', 'displayName': 'Nour', 'avatarUrl': null},
        'botLevel': null,
      });
      expect((human.isBot, human.displayName), (false, 'Nour'));
      expect(
        MatchEvents.action.encode((matchId: matchId, action: const PassAction(), clientSeq: 1)),
        {'matchId': matchId, 'action': pass(), 'clientSeq': 1},
      );
      expect(MatchEvents.join.encode(matchId), {'matchId': matchId});
      expect(() => MatchEvents.join.decode(null), throwsUnsupportedError);
      expect(() => MatchEvents.view.encode(MatchView.fromJson(viewJson())), throwsUnsupportedError);
    });
  });

  group('verifyDeal', () {
    DeckReveal reveal({List<int>? deck, String? salt}) => DeckReveal.fromJson(
      (salt == null
          ? roundRecord(deckOrder: deck)
          : roundRecord(deckOrder: deck, salt: salt))['reveal'],
    );

    test('accepts the test vector of GAME_RULES §2', () {
      expect(verifyDeal(reveal()), isTrue);
      expect(verifyDeal(reveal(), publishedCommitment: 'ab' * 32), isFalse);
    });

    test('rejects a deal that does not match its code', () {
      expect(verifyDeal(reveal(deck: [1, 0, for (var i = 2; i < 52; i++) i])), isFalse);
      expect(verifyDeal(reveal(salt: '00' * 32)), isFalse);
    });

    test('rejects a broken deck or salt', () {
      expect(verifyDeal(reveal(deck: [for (var i = 0; i < 51; i++) i])), isFalse);
      expect(verifyDeal(reveal(deck: [0, 0, for (var i = 2; i < 52; i++) i])), isFalse);
      expect(verifyDeal(reveal(deck: [52, for (var i = 1; i < 52; i++) i])), isFalse);
      expect(verifyDeal(reveal(salt: 'xyz')), isFalse);
      expect(verifyDeal(reveal(salt: '0011')), isFalse);
    });
  });
}
