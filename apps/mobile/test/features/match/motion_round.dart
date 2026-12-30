import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/moving_card.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

import 'live_table.dart';
import 'match_fixtures.dart';
import 'tarneeb_fixtures.dart';

/// Plays a round the way the server does: one view per move, each a version after the last. The
/// player is seat 0; the four hands are fixed, and the hands of the others never reach a view.
class MotionRound {
  MotionRound(this.game, {this.trump = Trump.spades});

  final GameType game;
  final Trump trump;
  int version = 1;
  int deal = 1;
  RoundPhase phase = RoundPhase.playing;
  int turn = 1;
  final trick = <(int seat, int card)>[];
  final done = <({List<(int, int)> plays, int winner})>[];

  /// Seat s holds the cards s, s + 4, s + 8 …: some of every suit.
  final List<List<int>> hands = [for (var seat = 0; seat < 4; seat++) _dealt(seat)];

  static List<int> _dealt(int seat) => [for (var i = seat; i < 52; i += 4) i];

  List<int> get hand => hands[0];

  /// A new deal, before anybody has said anything. [turn] speaks first.
  void dealAgain({int turn = 1}) {
    version++;
    deal++;
    phase = game == GameType.tarneeb ? RoundPhase.bidding : RoundPhase.calling;
    this.turn = turn;
    trick.clear();
    done.clear();
    for (var seat = 0; seat < 4; seat++) {
      hands[seat] = _dealt(seat);
    }
  }

  void startPlay({int turn = 1}) {
    version++;
    phase = RoundPhase.playing;
    this.turn = turn;
  }

  /// The seat to move plays its card number [index] (its first by default); returns the card.
  int play([int index = 0]) => playCard(hands[turn][index]);

  /// The seat to move plays [card].
  int playCard(int card) {
    version++;
    if (!hands[turn].remove(card)) throw ArgumentError('Seat $turn does not hold $card');
    trick.add((turn, card));
    turn = (turn + 1) % 4;
    if (trick.length == 4) {
      final winner = trick.reduce((a, b) => _beats(b.$2, a.$2) ? b : a).$1;
      done.add((plays: [...trick], winner: winner));
      trick.clear();
      turn = winner;
      if (hand.isEmpty) phase = RoundPhase.ended;
    }
    return card;
  }

  /// Everybody is down to one card, [cards] by seat: the last trick of the round.
  void lastCards(List<int> cards) {
    for (final (seat, card) in cards.indexed) {
      hands[seat]
        ..clear()
        ..add(card);
    }
  }

  bool _beats(int card, int best) {
    final (a, b) = (PlayingCard(card), PlayingCard(best));
    return a.suit == b.suit ? a.rank > b.rank : a.suit == trump.suit;
  }

  /// The last card of the match is played: the round is over and the match with it. [totals] has the
  /// last round's points in it. With no trick played, the match ends without a last one.
  Map<String, Object?> endMatch({
    required List<int> totals,
    required List<int> lastRound,
    int seat = 0,
  }) {
    version++;
    return _withTricks(_ended(totals, lastRound, seat));
  }

  Map<String, Object?> _ended(List<int> totals, List<int> lastRound, int seat) {
    if (game == GameType.tarneeb) {
      return tarneebView(
        seat: seat,
        version: version,
        status: 'ENDED',
        phase: 'ENDED',
        turn: null,
        buyer: 0,
        contract: bid(8, trump.wire),
        hand: const [],
        totals: totals,
        history: [tarneebRecord(scores: lastRound)],
        ranking: teamRanking(totals),
      );
    }
    final order = [0, 1, 2, 3]..sort((a, b) => totals[b].compareTo(totals[a]));
    return viewJson(
      seat: seat,
      version: version,
      status: 'ENDED',
      phase: 'ENDED',
      turn: null,
      caller: 0,
      contract: bid(5, trump.wire),
      seats: [for (var i = 0; i < 4; i++) seatStatus(estimate: 3)],
      hand: const [],
      totals: totals,
      history: [
        roundRecord(
          scores: [
            for (final (i, points) in lastRound.indexed)
              seatScore(i, 'estimator', 3, 3, [row('exact', points)]),
          ],
        ),
      ],
      ranking: [
        for (final i in order)
          {
            'seat': i,
            'total': totals[i],
            'place': 1 + totals.where((total) => total > totals[i]).length,
          },
      ],
    );
  }

  Map<String, Object?> get view {
    final ended = phase == RoundPhase.ended;
    final legal = switch (phase) {
      RoundPhase.playing when turn == 0 => [for (final card in hand) _play(card)],
      RoundPhase.calling when turn == 0 => [pass(), ...callsAbove(4, 'hearts')],
      RoundPhase.bidding when turn == 0 => [pass(), ...bidsAbove()],
      _ => const <Map<String, Object?>>[],
    };
    final said = phase == RoundPhase.playing || ended;
    final json =
        game == GameType.tarneeb
            ? tarneebView(
              version: version,
              phase: phase.wire,
              status: ended ? 'BETWEEN_ROUNDS' : 'IN_ROUND',
              turn: ended ? null : turn,
              legal: legal,
              buyer: said ? 0 : null,
              contract: said ? bid(8, trump.wire) : null,
              hand: hand,
              history: [if (ended) tarneebRecord(roundNumber: 3)],
            )
            : viewJson(
              version: version,
              phase: phase.wire,
              status: ended ? 'BETWEEN_ROUNDS' : 'IN_ROUND',
              turn: ended ? null : turn,
              legal: legal,
              caller: said ? 0 : null,
              contract: said ? bid(5, trump.wire) : null,
              seats: [for (var i = 0; i < 4; i++) seatStatus(estimate: said ? 3 : null)],
              hand: hand,
              history: [if (ended) roundRecord()],
            );
    return _withTricks(json);
  }

  /// [json] with this deal and the cards played in it.
  Map<String, Object?> _withTricks(Map<String, Object?> json) {
    final inner = json['view']! as Map<String, Object?>;
    inner['commitment'] = deal.toRadixString(16).padLeft(64, '0');
    (inner['round']! as Map<String, Object?>).addAll({
      'currentTrick': [for (final play in trick) _placed(play)],
      'completedTricks': [
        for (final trick in done)
          {
            'winner': trick.winner,
            'plays': [for (final play in trick.plays) _placed(play)],
          },
      ],
    });
    return json;
  }

  static Map<String, Object?> _placed((int, int) play) => {'seat': play.$1, 'card': play.$2};

  static Map<String, Object?> _play(int card) => {'type': 'PLAY_CARD', 'card': card};
}

/// What the table draws, read back from the screen.
extension MotionOnScreen on WidgetTester {
  List<int> _cards(String prefix) => [
    for (final element
        in find
            .byWidgetPredicate(
              (widget) =>
                  widget.key is ValueKey<String> &&
                  (widget.key! as ValueKey<String>).value.startsWith(RegExp('$prefix-[0-9]')),
            )
            .evaluate())
      int.parse((element.widget.key! as ValueKey<String>).value.split('-').last),
  ];

  List<int> get handCards => _cards('hand-card');
  List<int> get trickCards => _cards('trick-card');

  RenderMovingCard moving(Finder card) => renderObject<RenderMovingCard>(
    find.descendant(
      of: card,
      matching: find.byWidgetPredicate((w) => '${w.runtimeType}' == '_MovingCard'),
    ),
  );

  Iterable<RenderMovingCard> get allMoving => [
    for (final element in find.byType(MovingCard).evaluate())
      moving(find.byElementPredicate((e) => e == element)),
  ];

  /// Where the middle of [card] is drawn, which is not where it is laid out while it moves.
  Offset drawnAt(Finder card) {
    final box = moving(card);
    return box.localToGlobal(
      MatrixUtils.transformPoint(box.pose.matrix(box.size), box.size.center(Offset.zero)),
    );
  }

  /// At any moment: the hand is the server's hand, every card of the trick is on the table, and
  /// the only other cards are those of the trick that was just finished. No card is there twice.
  void expectTrue(MotionRound round, String when) {
    expect(takeException(), isNull, reason: when);
    expect(handCards..sort(), [...round.hand]..sort(), reason: '$when: the hand');
    final shown = trickCards..sort();
    final now = [for (final play in round.trick) play.$2]..sort();
    final before = [
      if (round.done.isNotEmpty) ...[for (final play in round.done.last.plays) play.$2, ...now],
    ]..sort();
    expect(shown, anyOf(equals(now), equals(before)), reason: '$when: the trick');
    final faces = [
      for (final face in widgetList<PlayingCardView>(find.byType(PlayingCardView))) face.card.id,
    ];
    expect(faces.toSet().length, faces.length, reason: '$when: a card is drawn twice');
    expect(
      faces.toSet().difference({...round.hand, ...shown}),
      isEmpty,
      reason: '$when: a card nobody showed',
    );
  }

  /// Nothing moves and nothing is left over: exactly the server's cards, each in its place.
  void expectAtRest(MotionRound round, String when) {
    expectTrue(round, when);
    expect(
      trickCards..sort(),
      [for (final play in round.trick) play.$2]..sort(),
      reason: '$when: a finished trick is left',
    );
    expect(
      [for (final card in allMoving) card.pose.isRest],
      everyElement(isTrue),
      reason: '$when: a card is stuck on its way',
    );
    expect(find.byKey(const Key('hand-card-back')), findsNothing, reason: '$when: face down');
    for (var seat = 0; seat < 4; seat++) {
      expect(find.byKey(ValueKey('trick-won-$seat')), findsNothing, reason: '$when: a +1 is left');
    }
  }
}

/// A new-look table at [round]'s current state.
Future<LiveTable> openRound(
  WidgetTester tester,
  MotionRound round, {
  Locale locale = const Locale('en'),
  Size size = const Size(360, 800),
}) => LiveTable.open(tester, round.view, locale: locale, size: size);
