import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

Map<String, dynamic> _map(Object? json) => json! as Map<String, dynamic>;
List<Object?> _list(Object? json) => json! as List<Object?>;
List<int> _ints(Object? json) => [for (final value in _list(json)) value! as int];

/// TRIX_RULES §4, §7 — the games of a kingdom. [complex] is Trix Complex's combined game.
enum TrixContract {
  king('KING'),
  queens('QUEENS'),
  diamonds('DIAMONDS'),
  tricks('TRICKS'),
  trix('TRIX'),
  complex('COMPLEX');

  const TrixContract(this.wire);

  final String wire;

  /// Played by tricks: every game but Trix, whose cards go into the layout (§8).
  bool get byTricks => this != trix;

  static TrixContract parse(Object? value) => values.firstWhere(
    (game) => game.wire == value,
    orElse: () => throw FormatException('Unknown Trix game: $value'),
  );
}

/// The K♥ (§4): the card of the King of Hearts.
const kingOfHearts = PlayingCard(37);

/// TRIX_RULES §4 — what each card or trick taken costs.
const trixKingPoints = 75;
const trixQueenPoints = 25;
const trixDiamondPoints = 10;
const trixTrickPoints = 15;

/// TRIX_RULES §8.3 — what Trix pays by finishing place.
const trixPlacePoints = [200, 150, 100, 50];

/// §6 — a doubled card and who doubled it.
@immutable
class TrixDouble {
  const TrixDouble(this.seat, this.card);

  factory TrixDouble.fromJson(Object? json) {
    final map = _map(json);
    return TrixDouble(map['seat'] as int, PlayingCard.fromJson(map['card']));
  }

  final int seat;
  final PlayingCard card;
}

/// §8.1 — one suit's row in the layout: the lowest and highest rank on the table.
@immutable
class TrixRow {
  const TrixRow(this.low, this.high);

  factory TrixRow.fromJson(Object? json) {
    final map = _map(json);
    return TrixRow(map['low'] as int, map['high'] as int);
  }

  final int low;
  final int high;
}

/// A scored round.
@immutable
class TrixRoundRecord {
  const TrixRoundRecord({
    required this.roundNumber,
    required this.king,
    required this.contract,
    required this.doubles,
    required this.scores,
    required this.reveal,
  });

  factory TrixRoundRecord.fromJson(Object? json) {
    final map = _map(json);
    return TrixRoundRecord(
      roundNumber: map['roundNumber'] as int,
      king: map['king'] as int,
      contract: TrixContract.parse(map['contract']),
      doubles: [for (final double in _list(map['doubles'])) TrixDouble.fromJson(double)],
      scores: _ints(map['scores']),
      reveal: DeckReveal.fromJson(map['reveal']),
    );
  }

  final int roundNumber;
  final int king;
  final TrixContract contract;
  final List<TrixDouble> doubles;

  /// Points of the round, per seat.
  final List<int> scores;
  final DeckReveal reveal;
}

/// A Trix round as one seat sees it. The only hand in it is the viewer's.
final class TrixRoundView extends RoundView {
  TrixRoundView(super.json)
    : king = json['king'] as int,
      played = [for (final game in _list(json['played'])) TrixContract.parse(game)],
      trixContract = json['contract'] == null ? null : TrixContract.parse(json['contract']),
      doubles = [for (final double in _list(json['doubles'])) TrixDouble.fromJson(double)],
      answered = _ints(json['answered']),
      tricksWon = _ints(json['tricksWon']),
      rows = [for (final row in _list(json['rows'])) row == null ? null : TrixRow.fromJson(row)],
      layoutPlays = [for (final play in _list(json['layoutPlays'])) TrickPlay.fromJson(play)],
      finished = _ints(json['finished']),
      super.shared();

  /// §3 — whose kingdom it is; they choose the game.
  final int king;

  /// The games of this kingdom played before this round.
  final List<TrixContract> played;

  /// The game of this round, once the king has chosen.
  final TrixContract? trixContract;

  /// Trix has no trump and nothing is bid.
  @override
  Bid? get contract => null;

  /// §6 — every doubled card, public as soon as it is doubled.
  final List<TrixDouble> doubles;

  /// §6.1 — the seats that have answered the doubling.
  final List<int> answered;

  /// Tricks taken so far, per seat.
  final List<int> tricksWon;

  /// §8 — the layout, one row per suit (♣ ♦ ♥ ♠), null until its Jack is played.
  final List<TrixRow?> rows;
  final List<TrickPlay> layoutPlays;

  /// §8.3 — the players who are out, first out first.
  final List<int> finished;

  /// The cards [seat] took in the tricks of this round.
  List<PlayingCard> takenBy(int seat) => [
    for (final trick in completedTricks)
      if (trick.winner == seat) ...[for (final play in trick.plays) play.card],
  ];
}

/// A Trix match as one seat sees it: four kingdoms, every player for themselves.
final class TrixMatchView extends MatchView {
  /// Reads a whole `match:view` payload.
  TrixMatchView(super.json)
    : houseRules = TrixRules.fromEngineConfig(_map(json['view'])['config']),
      kingdom = _map(json['view'])['kingdom'] as int,
      totals = _ints(_map(json['view'])['totals']),
      history = [
        for (final record in _list(_map(json['view'])['history'])) TrixRoundRecord.fromJson(record),
      ],
      round = TrixRoundView(_map(_map(json['view'])['round'])),
      super.shared();

  /// 1 to 4.
  final int kingdom;

  /// Per seat.
  final List<int> totals;
  final List<TrixRoundRecord> history;

  @override
  final TrixRules houseRules;

  @override
  final TrixRoundView round;

  @override
  GameType get gameType => GameType.trix;

  @override
  int get roundsScored => history.length;
}
