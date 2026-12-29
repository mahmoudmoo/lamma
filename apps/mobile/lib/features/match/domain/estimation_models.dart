import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

Map<String, dynamic> _map(Object? json) => json! as Map<String, dynamic>;
List<Object?> _list(Object? json) => json! as List<Object?>;
List<int> _ints(Object? json) => [for (final value in _list(json)) value! as int];

/// GAME_RULES §4.5 — total estimates above (over) or below (under) 13.
enum Balance {
  over('over'),
  under('under'),
  exact('exact');

  const Balance(this.wire);

  final String wire;

  static Balance? parse(Object? value) =>
      value == null ? null : values.firstWhere((balance) => balance.wire == value);
}

/// What everyone knows about one seat in a round.
@immutable
class SeatStatus {
  const SeatStatus({this.passed = false, this.dashCall = false, this.lastCall, this.estimate});

  factory SeatStatus.fromJson(Object? json) {
    final map = _map(json);
    return SeatStatus(
      passed: map['passed'] as bool,
      dashCall: map['dashCall'] as bool,
      lastCall: map['lastCall'] == null ? null : Bid.fromJson(map['lastCall']),
      estimate: map['estimate'] as int?,
    );
  }

  final bool passed;
  final bool dashCall;
  final Bid? lastCall;
  final int? estimate;
}

/// One applied scoring row (GAME_RULES §6); `points` already includes `multiplier`.
@immutable
class ScoreRow {
  const ScoreRow(this.kind, this.points, this.multiplier);

  factory ScoreRow.fromJson(Object? json) {
    final map = _map(json);
    return ScoreRow(map['kind'] as String, map['points'] as int, map['multiplier'] as int);
  }

  /// `exact`, `missed`, `caller`, `with`, `dash`, `dashCall`, `onlyWinner` or `onlyLoser`.
  final String kind;
  final int points;
  final int multiplier;
}

/// A seat's score for one round, row by row.
@immutable
class SeatScore {
  const SeatScore({
    required this.seat,
    required this.role,
    required this.estimate,
    required this.tricks,
    required this.made,
    required this.rows,
    required this.total,
  });

  factory SeatScore.fromJson(Object? json) {
    final map = _map(json);
    return SeatScore(
      seat: map['seat'] as int,
      role: map['role'] as String,
      estimate: map['estimate'] as int,
      tricks: map['tricks'] as int,
      made: map['made'] as bool,
      rows: [for (final row in _list(map['rows'])) ScoreRow.fromJson(row)],
      total: map['total'] as int,
    );
  }

  /// `caller`, `with`, `dash`, `dashCall` or `estimator`.
  final String role;
  final int seat;
  final int estimate;
  final int tricks;
  final bool made;
  final List<ScoreRow> rows;
  final int total;
}

/// A scored round.
@immutable
class RoundRecord {
  const RoundRecord({
    required this.roundNumber,
    required this.dealer,
    required this.caller,
    required this.balance,
    required this.scores,
    required this.reveal,
  });

  factory RoundRecord.fromJson(Object? json) {
    final map = _map(json);
    final result = _map(map['result']);
    return RoundRecord(
      roundNumber: map['roundNumber'] as int,
      dealer: map['dealer'] as int,
      caller: result['caller'] as int,
      balance: Balance.parse(result['balance'])!,
      scores: [for (final score in _list(map['scores'])) SeatScore.fromJson(score)],
      reveal: DeckReveal.fromJson(map['reveal']),
    );
  }

  final int roundNumber;
  final int dealer;
  final int caller;
  final Balance balance;

  /// One per seat, in seat order.
  final List<SeatScore> scores;
  final DeckReveal reveal;
}

/// The house rules a match plays by (only what the table shows).
@immutable
class TableRules {
  const TableRules({
    required this.rounds,
    required this.riskRule,
    required this.turnTimeout,
    this.all = RoomRules.standard,
  });

  factory TableRules.fromJson(Object? json) {
    final map = _map(json);
    return TableRules(
      rounds: map['rounds'] as int,
      riskRule: map['riskRule'] as bool,
      turnTimeout: Duration(milliseconds: map['turnTimeoutMs'] as int),
      all: RoomRules.fromEngineConfig(map),
    );
  }

  final int rounds;
  final bool riskRule;
  final Duration turnTimeout;

  /// Every house rule of the match (LAM-68), for the rules sheet.
  final RoomRules all;
}

/// An Estimation round as one seat sees it.
final class EstimationRoundView extends RoundView {
  EstimationRoundView(super.json)
    : seats = [for (final seat in _list(json['seats'])) SeatStatus.fromJson(seat)],
      highestCall = json['highestCall'] == null ? null : Bid.fromJson(json['highestCall']),
      highestCaller =
          json['highestCall'] == null ? null : _map(json['highestCall'])['seat'] as int?,
      caller = json['caller'] as int?,
      contract = json['contract'] == null ? null : Bid.fromJson(json['contract']),
      estimationOrder = _ints(json['estimationOrder']),
      totalEstimate = json['totalEstimate'] as int?,
      balance = Balance.parse(json['balance']),
      tricksWon = _ints(json['tricksWon']),
      super.shared();

  final List<SeatStatus> seats;
  final Bid? highestCall;
  final int? highestCaller;
  final int? caller;
  @override
  final Bid? contract;
  final List<int> estimationOrder;
  final int? totalEstimate;
  final Balance? balance;

  /// Per seat.
  final List<int> tricksWon;
}

/// An Estimation match as one seat sees it: every seat plays for itself.
final class EstimationMatchView extends MatchView {
  /// Reads a whole `match:view` payload.
  EstimationMatchView(super.json)
    : rules = TableRules.fromJson(_map(json['view'])['config']),
      totals = _ints(_map(json['view'])['totals']),
      history = [
        for (final record in _list(_map(json['view'])['history'])) RoundRecord.fromJson(record),
      ],
      round = EstimationRoundView(_map(_map(json['view'])['round'])),
      super.shared();

  final TableRules rules;

  /// Per seat.
  final List<int> totals;
  final List<RoundRecord> history;

  @override
  final EstimationRoundView round;

  @override
  GameType get gameType => GameType.estimation;

  @override
  GameRules get houseRules => rules.all;

  @override
  int get roundsScored => history.length;
}
