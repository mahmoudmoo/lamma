import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

Map<String, dynamic> _map(Object? json) => json! as Map<String, dynamic>;
List<Object?> _list(Object? json) => json! as List<Object?>;
List<int> _ints(Object? json) => [for (final value in _list(json)) value! as int];

/// A move of any game (GAME_RULES §3–§5, TARNEEB_RULES §3–§5), as `actionSchemaFor` in
/// `packages/shared` describes them.
@immutable
sealed class MatchAction {
  const MatchAction();

  static MatchAction fromJson(Object? json) {
    final map = _map(json);
    return switch (map['type']) {
      'PASS' => const PassAction(),
      'DASH_CALL' => const DashCallAction(),
      'NO_DASH_CALL' => const NoDashCallAction(),
      'CALL' => CallAction(map['tricks'] as int, Trump.parse(map['trump'] as String)),
      'BID' => BidAction(map['tricks'] as int, Trump.parse(map['trump'] as String)),
      'ESTIMATE' => EstimateAction(map['tricks'] as int),
      'PLAY_CARD' => PlayCardAction(PlayingCard.fromJson(map['card'])),
      'CHOOSE_CONTRACT' => ChooseContractAction(TrixContract.parse(map['contract'])),
      'DOUBLE' => DoubleAction([
        for (final card in _list(map['cards'])) PlayingCard.fromJson(card),
      ]),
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

/// GAME_RULES §3.3 — "no" to the Dash Call question that opens an Estimation round.
final class NoDashCallAction extends MatchAction {
  const NoDashCallAction();

  @override
  Map<String, Object?> toJson() => {'type': 'NO_DASH_CALL'};

  @override
  bool operator ==(Object other) => other is NoDashCallAction;

  @override
  int get hashCode => 8;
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

/// TARNEEB_RULES §3.1 — a number of tricks and the trump suit.
final class BidAction extends MatchAction {
  const BidAction(this.tricks, this.trump);

  final int tricks;
  final Trump trump;

  @override
  Map<String, Object?> toJson() => {'type': 'BID', 'tricks': tricks, 'trump': trump.wire};

  @override
  bool operator ==(Object other) =>
      other is BidAction && other.tricks == tricks && other.trump == trump;

  @override
  int get hashCode => Object.hash('BID', tricks, trump);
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

/// TRIX_RULES §3.3 — the king picks the game of the round.
final class ChooseContractAction extends MatchAction {
  const ChooseContractAction(this.contract);

  final TrixContract contract;

  @override
  Map<String, Object?> toJson() => {'type': 'CHOOSE_CONTRACT', 'contract': contract.wire};

  @override
  bool operator ==(Object other) => other is ChooseContractAction && other.contract == contract;

  @override
  int get hashCode => Object.hash('CHOOSE_CONTRACT', contract);
}

/// TRIX_RULES §6 — the cards a seat doubles; none is an answer too.
final class DoubleAction extends MatchAction {
  const DoubleAction(this.cards);

  final List<PlayingCard> cards;

  @override
  Map<String, Object?> toJson() => {
    'type': 'DOUBLE',
    'cards': [for (final card in cards) card.id],
  };

  @override
  bool operator ==(Object other) => other is DoubleAction && listEquals(other.cards, cards);

  @override
  int get hashCode => Object.hash('DOUBLE', Object.hashAll(cards));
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

/// Where a round is. Estimation asks about Dash Calls, calls, then estimates; Tarneeb bids; the
/// rest is the same.
enum RoundPhase {
  dashCalling('DASH_CALLING'),
  calling('CALLING'),
  estimating('ESTIMATING'),
  bidding('BIDDING'),
  choosing('CHOOSING'),
  doubling('DOUBLING'),
  playing('PLAYING'),
  layout('LAYOUT'),
  redeal('REDEAL'),
  ended('ENDED');

  const RoundPhase(this.wire);

  final String wire;

  /// Estimation's call phase, the Dash Call question that opens it included.
  bool get isCalling => this == dashCalling || this == calling;

  static RoundPhase parse(Object? value) => values.firstWhere(
    (phase) => phase.wire == value,
    orElse: () => throw FormatException('Unknown phase: $value'),
  );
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

/// The round as one seat sees it: its own hand and the public state. What every game has is
/// here; each game's own round adds the rest.
@immutable
abstract class RoundView {
  RoundView.shared(Map<String, dynamic> json)
    : seat = json['seat'] as int,
      dealer = json['dealer'] as int,
      phase = RoundPhase.parse(json['phase']),
      turn = json['turn'] as int?,
      handSizes = _ints(json['handSizes']),
      currentTrick = [for (final play in _list(json['currentTrick'])) TrickPlay.fromJson(play)],
      completedTricks = [
        for (final trick in _list(json['completedTricks'])) CompletedTrick.fromJson(trick),
      ],
      hand = [for (final card in _list(json['hand'])) PlayingCard.fromJson(card)]..sort();

  final int seat;
  final int dealer;
  final RoundPhase phase;
  final int? turn;

  /// What the round is played for, with its trump; null until somebody has it.
  Bid? get contract;
  final List<int> handSizes;
  final List<TrickPlay> currentTrick;
  final List<CompletedTrick> completedTricks;

  /// Sorted for showing: by suit, then high to low.
  final List<PlayingCard> hand;

  /// The suit to follow in the trick being played, if a card was led.
  Suit? get ledSuit => currentTrick.isEmpty ? null : currentTrick.first.card.suit;
}

/// `match:view` — the match as this player's seat sees it. What every game has is here; the
/// totals, the scored rounds and the rules are each game's own.
@immutable
abstract class MatchView {
  /// Reads what every game has; [json] is the whole `match:view` payload.
  MatchView.shared(Map<String, dynamic> json)
    : matchId = json['matchId'] as String,
      seat = json['seat'] as int,
      version = json['version'] as int,
      deadline = json['deadline'] == null ? null : DateTime.parse(json['deadline'] as String),
      legal = [for (final action in _list(json['legal'])) MatchAction.fromJson(action)],
      status = MatchStatus.parse(_map(json['view'])['status']),
      roundNumber = _map(json['view'])['roundNumber'] as int,
      commitment = _map(json['view'])['commitment'] as String,
      ranking =
          _map(json['view'])['ranking'] == null
              ? null
              : [
                for (final standing in _list(_map(json['view'])['ranking']))
                  Standing.fromJson(standing),
              ];

  /// The view of whichever game the payload names.
  static MatchView fromJson(Object? json) {
    final map = _map(json);
    return switch (GameType.parse(map['gameType'])) {
      GameType.estimation => EstimationMatchView(map),
      GameType.tarneeb => TarneebMatchView(map),
      GameType.trix => TrixMatchView(map),
    };
  }

  final String matchId;
  final int seat;

  /// Grows with every move; an older view than the one shown is dropped.
  final int version;

  /// When the seat to move runs out of time.
  final DateTime? deadline;

  /// What this seat may do now; empty when it is not its turn.
  final List<MatchAction> legal;
  final MatchStatus status;
  final int roundNumber;
  final String commitment;

  /// Final places, once the match has ended.
  final List<Standing>? ranking;

  GameType get gameType;
  RoundView get round;

  /// The house rules the match started with.
  GameRules get houseRules;

  /// Rounds scored so far (a redeal is not one).
  int get roundsScored;

  Duration get turnTimeout => Duration(seconds: houseRules.turnSeconds);

  bool get myTurn => round.turn == seat && legal.isNotEmpty;

  /// A round was just scored and its result is on show (not a redeal).
  bool get showsRoundScore =>
      status == MatchStatus.betweenRounds && round.phase == RoundPhase.ended && roundsScored > 0;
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
