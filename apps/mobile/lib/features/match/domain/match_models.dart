import 'package:flutter/foundation.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

Map<String, dynamic> _map(Object? json) => json! as Map<String, dynamic>;
List<Object?> _list(Object? json) => json! as List<Object?>;
List<int> _ints(Object? json) => [for (final value in _list(json)) value! as int];

/// A move (GAME_RULES §3–§5), as `MatchActionSchema` in `packages/shared`.
@immutable
sealed class MatchAction {
  const MatchAction();

  static MatchAction fromJson(Object? json) {
    final map = _map(json);
    return switch (map['type']) {
      'PASS' => const PassAction(),
      'DASH_CALL' => const DashCallAction(),
      'CALL' => CallAction(map['tricks'] as int, Trump.parse(map['trump'] as String)),
      'ESTIMATE' => EstimateAction(map['tricks'] as int),
      'PLAY_CARD' => PlayCardAction(PlayingCard.fromJson(map['card'])),
      final type => throw FormatException('Unknown action: $type'),
    };
  }

  Map<String, Object?> toJson();
}

final class PassAction extends MatchAction {
  const PassAction();

  @override
  Map<String, Object?> toJson() => {'type': 'PASS'};

  @override
  bool operator ==(Object other) => other is PassAction;

  @override
  int get hashCode => 1;
}

final class DashCallAction extends MatchAction {
  const DashCallAction();

  @override
  Map<String, Object?> toJson() => {'type': 'DASH_CALL'};

  @override
  bool operator ==(Object other) => other is DashCallAction;

  @override
  int get hashCode => 2;
}

final class CallAction extends MatchAction {
  const CallAction(this.tricks, this.trump);

  final int tricks;
  final Trump trump;

  @override
  Map<String, Object?> toJson() => {'type': 'CALL', 'tricks': tricks, 'trump': trump.wire};

  @override
  bool operator ==(Object other) =>
      other is CallAction && other.tricks == tricks && other.trump == trump;

  @override
  int get hashCode => Object.hash('CALL', tricks, trump);
}

final class EstimateAction extends MatchAction {
  const EstimateAction(this.tricks);

  final int tricks;

  @override
  Map<String, Object?> toJson() => {'type': 'ESTIMATE', 'tricks': tricks};

  @override
  bool operator ==(Object other) => other is EstimateAction && other.tricks == tricks;

  @override
  int get hashCode => Object.hash('ESTIMATE', tricks);
}

final class PlayCardAction extends MatchAction {
  const PlayCardAction(this.card);

  final PlayingCard card;

  @override
  Map<String, Object?> toJson() => {'type': 'PLAY_CARD', 'card': card.id};

  @override
  bool operator ==(Object other) => other is PlayCardAction && other.card == card;

  @override
  int get hashCode => Object.hash('PLAY_CARD', card);
}

enum MatchStatus {
  inRound('IN_ROUND'),
  betweenRounds('BETWEEN_ROUNDS'),
  ended('ENDED');

  const MatchStatus(this.wire);

  final String wire;

  static MatchStatus parse(Object? value) => values.firstWhere(
    (status) => status.wire == value,
    orElse: () => throw FormatException('Unknown match status: $value'),
  );
}

enum RoundPhase {
  calling('CALLING'),
  estimating('ESTIMATING'),
  playing('PLAYING'),
  redeal('REDEAL'),
  ended('ENDED');

  const RoundPhase(this.wire);

  final String wire;

  static RoundPhase parse(Object? value) => values.firstWhere(
    (phase) => phase.wire == value,
    orElse: () => throw FormatException('Unknown phase: $value'),
  );
}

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

/// A number of tricks and a trump.
@immutable
class Bid {
  const Bid(this.tricks, this.trump);

  factory Bid.fromJson(Object? json) {
    final map = _map(json);
    return Bid(map['tricks'] as int, Trump.parse(map['trump'] as String));
  }

  final int tricks;
  final Trump trump;

  @override
  bool operator ==(Object other) => other is Bid && other.tricks == tricks && other.trump == trump;

  @override
  int get hashCode => Object.hash(tricks, trump);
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

@immutable
class TrickPlay {
  const TrickPlay(this.seat, this.card);

  factory TrickPlay.fromJson(Object? json) {
    final map = _map(json);
    return TrickPlay(map['seat'] as int, PlayingCard.fromJson(map['card']));
  }

  final int seat;
  final PlayingCard card;
}

@immutable
class CompletedTrick {
  const CompletedTrick(this.plays, this.winner);

  factory CompletedTrick.fromJson(Object? json) {
    final map = _map(json);
    return CompletedTrick([
      for (final play in _list(map['plays'])) TrickPlay.fromJson(play),
    ], map['winner'] as int);
  }

  final List<TrickPlay> plays;
  final int winner;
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

/// A finished deal's secret, revealed so the deal can be checked (GAME_RULES §2.4).
@immutable
class DeckReveal {
  const DeckReveal({required this.commitment, required this.deckOrder, required this.salt});

  factory DeckReveal.fromJson(Object? json) {
    final map = _map(json);
    return DeckReveal(
      commitment: map['commitment'] as String,
      deckOrder: _ints(map['deckOrder']),
      salt: map['salt'] as String,
    );
  }

  final String commitment;
  final List<int> deckOrder;
  final String salt;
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

/// GAME_RULES §7 — a seat's final place; tied totals share it.
@immutable
class Standing {
  const Standing(this.seat, this.total, this.place);

  factory Standing.fromJson(Object? json) {
    final map = _map(json);
    return Standing(map['seat'] as int, map['total'] as int, map['place'] as int);
  }

  final int seat;
  final int total;
  final int place;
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

/// The round as one seat sees it: its own hand and the public state.
@immutable
class RoundView {
  const RoundView({
    required this.seat,
    required this.dealer,
    required this.phase,
    required this.turn,
    required this.seats,
    required this.highestCall,
    required this.highestCaller,
    required this.caller,
    required this.contract,
    required this.estimationOrder,
    required this.totalEstimate,
    required this.balance,
    required this.handSizes,
    required this.currentTrick,
    required this.completedTricks,
    required this.tricksWon,
    required this.hand,
  });

  factory RoundView.fromJson(Object? json) {
    final map = _map(json);
    final highest = map['highestCall'] == null ? null : _map(map['highestCall']);
    return RoundView(
      seat: map['seat'] as int,
      dealer: map['dealer'] as int,
      phase: RoundPhase.parse(map['phase']),
      turn: map['turn'] as int?,
      seats: [for (final seat in _list(map['seats'])) SeatStatus.fromJson(seat)],
      highestCall: highest == null ? null : Bid.fromJson(highest),
      highestCaller: highest?['seat'] as int?,
      caller: map['caller'] as int?,
      contract: map['contract'] == null ? null : Bid.fromJson(map['contract']),
      estimationOrder: _ints(map['estimationOrder']),
      totalEstimate: map['totalEstimate'] as int?,
      balance: Balance.parse(map['balance']),
      handSizes: _ints(map['handSizes']),
      currentTrick: [for (final play in _list(map['currentTrick'])) TrickPlay.fromJson(play)],
      completedTricks: [
        for (final trick in _list(map['completedTricks'])) CompletedTrick.fromJson(trick),
      ],
      tricksWon: _ints(map['tricksWon']),
      hand: [for (final card in _list(map['hand'])) PlayingCard.fromJson(card)]..sort(),
    );
  }

  final int seat;
  final int dealer;
  final RoundPhase phase;
  final int? turn;
  final List<SeatStatus> seats;
  final Bid? highestCall;
  final int? highestCaller;
  final int? caller;
  final Bid? contract;
  final List<int> estimationOrder;
  final int? totalEstimate;
  final Balance? balance;
  final List<int> handSizes;
  final List<TrickPlay> currentTrick;
  final List<CompletedTrick> completedTricks;
  final List<int> tricksWon;

  /// Sorted for showing: by suit, then high to low.
  final List<PlayingCard> hand;

  /// The suit to follow in the trick being played, if a card was led.
  Suit? get ledSuit => currentTrick.isEmpty ? null : currentTrick.first.card.suit;
}

/// `match:view` — the match as this player's seat sees it.
@immutable
class MatchView {
  const MatchView({
    required this.matchId,
    required this.seat,
    required this.version,
    required this.deadline,
    required this.legal,
    required this.rules,
    required this.status,
    required this.roundNumber,
    required this.commitment,
    required this.totals,
    required this.history,
    required this.ranking,
    required this.round,
  });

  factory MatchView.fromJson(Object? json) {
    final map = _map(json);
    final view = _map(map['view']);
    final deadline = map['deadline'] as String?;
    return MatchView(
      matchId: map['matchId'] as String,
      seat: map['seat'] as int,
      version: map['version'] as int,
      deadline: deadline == null ? null : DateTime.parse(deadline),
      legal: [for (final action in _list(map['legal'])) MatchAction.fromJson(action)],
      rules: TableRules.fromJson(view['config']),
      status: MatchStatus.parse(view['status']),
      roundNumber: view['roundNumber'] as int,
      commitment: view['commitment'] as String,
      totals: _ints(view['totals']),
      history: [for (final record in _list(view['history'])) RoundRecord.fromJson(record)],
      ranking:
          view['ranking'] == null
              ? null
              : [for (final standing in _list(view['ranking'])) Standing.fromJson(standing)],
      round: RoundView.fromJson(view['round']),
    );
  }

  final String matchId;
  final int seat;

  /// Grows with every move; an older view than the one shown is dropped.
  final int version;

  /// When the seat to move runs out of time.
  final DateTime? deadline;

  /// What this seat may do now; empty when it is not its turn.
  final List<MatchAction> legal;
  final TableRules rules;
  final MatchStatus status;
  final int roundNumber;
  final String commitment;
  final List<int> totals;
  final List<RoundRecord> history;
  final List<Standing>? ranking;
  final RoundView round;

  bool get myTurn => round.turn == seat && legal.isNotEmpty;
}

/// `match:event` — something that happened at the table (no hands).
@immutable
class MatchEvent {
  const MatchEvent(this.matchId, this.version, this.type, this.data);

  factory MatchEvent.fromJson(Object? json) {
    final map = _map(json);
    final event = _map(map['event']);
    return MatchEvent(
      map['matchId'] as String,
      map['version'] as int,
      event['type'] as String,
      event,
    );
  }

  final String matchId;
  final int version;
  final String type;
  final Map<String, dynamic> data;

  int? get seat => data['seat'] as int?;
}

/// `match:error` — a refused move.
@immutable
class MatchRefusal {
  const MatchRefusal({required this.clientSeq, required this.code, this.reason});

  factory MatchRefusal.fromJson(Object? json) {
    final map = _map(json);
    return MatchRefusal(
      clientSeq: map['clientSeq'] as int?,
      code: map['code'] as String,
      reason: map['reason'] as String?,
    );
  }

  final int? clientSeq;
  final String code;
  final String? reason;
}

/// Who sits at one seat of a match (`GET /matches/:id`).
@immutable
class MatchPlayer {
  const MatchPlayer({
    required this.seat,
    this.userId,
    this.username,
    this.displayName,
    this.avatarUrl,
    this.botLevel,
  });

  factory MatchPlayer.fromJson(Object? json) {
    final map = _map(json);
    final user = map['user'] == null ? null : _map(map['user']);
    return MatchPlayer(
      seat: map['seat'] as int,
      userId: user?['id'] as String?,
      username: user?['username'] as String?,
      displayName: user?['displayName'] as String?,
      avatarUrl: user?['avatarUrl'] as String?,
      botLevel: map['botLevel'] as String?,
    );
  }

  final int seat;
  final String? userId;
  final String? username;
  final String? displayName;
  final String? avatarUrl;

  /// `EASY`, `NORMAL` or `HARD` for a bot.
  final String? botLevel;

  bool get isBot => botLevel != null;
}
