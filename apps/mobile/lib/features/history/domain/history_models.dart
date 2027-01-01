import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

Map<String, dynamic> _map(Object? json) => json! as Map<String, dynamic>;
List<Object?> _list(Object? json) => json! as List<Object?>;

List<MatchPlayer> _players(Object? json) =>
    [for (final player in _list(json)) MatchPlayer.fromJson(player)]
      ..sort((a, b) => a.seat.compareTo(b.seat));

List<Standing>? _standings(Object? json) =>
    json == null ? null : [for (final standing in _list(json)) Standing.fromJson(standing)];

/// One finished match in the player's history (`GET /matches`).
@immutable
class MatchSummary {
  const MatchSummary({
    required this.id,
    required this.endedAt,
    required this.players,
    required this.standings,
    required this.mySeat,
    required this.myPlace,
    this.gameType = GameType.estimation,
  });

  factory MatchSummary.fromJson(Object? json) {
    final map = _map(json);
    return MatchSummary(
      id: map['id'] as String,
      endedAt: DateTime.parse(map['endedAt'] as String),
      players: _players(map['players']),
      standings: _standings(map['standings'])!,
      mySeat: map['mySeat'] as int,
      myPlace: map['myPlace'] as int,
      gameType: GameType.parse(map['gameType']),
    );
  }

  final String id;
  final GameType gameType;
  final DateTime endedAt;

  /// The four seats, in seat order.
  final List<MatchPlayer> players;

  /// Best place first.
  final List<Standing> standings;
  final int mySeat;
  final int myPlace;

  int totalOf(int seat) => standings.firstWhere((s) => s.seat == seat).total;
}

/// A page of the history, and where the next one starts (null on the last page).
@immutable
class HistoryPage {
  const HistoryPage(this.items, this.nextCursor);

  factory HistoryPage.fromJson(Object? json) {
    final map = _map(json);
    return HistoryPage([
      for (final item in _list(map['items'])) MatchSummary.fromJson(item),
    ], map['nextCursor'] as String?);
  }

  final List<MatchSummary> items;
  final String? nextCursor;
}

/// One round of a past match, in any game: its deal, whose order and salt are null until revealed.
@immutable
sealed class PastRound {
  const PastRound({
    required this.number,
    required this.dealer,
    required this.commitment,
    this.deckOrder,
    this.salt,
  });

  final int number;
  final int dealer;
  final String commitment;
  final List<int>? deckOrder;
  final String? salt;

  /// The revealed deal, once there is one to check.
  DeckReveal? get reveal {
    final deck = deckOrder;
    final secret = salt;
    if (deck == null || secret == null) return null;
    return DeckReveal(commitment: commitment, deckOrder: deck, salt: secret);
  }
}

List<int>? _intsOrNull(Object? json) =>
    json == null ? null : [for (final n in _list(json)) n! as int];

/// A round of Estimation; the call, numbers, tricks and scores are null until it is scored.
final class HistoryRound extends PastRound {
  const HistoryRound({
    required super.number,
    required super.dealer,
    required super.commitment,
    super.deckOrder,
    super.salt,
    this.caller,
    this.contract,
    this.estimates,
    this.tricks,
    this.scores,
  });

  factory HistoryRound.fromJson(Object? json) {
    final map = _map(json);
    final call = map['call'] == null ? null : _map(map['call']);
    return HistoryRound(
      number: map['number'] as int,
      dealer: map['dealer'] as int,
      commitment: map['commitment'] as String,
      deckOrder: _intsOrNull(map['deckOrder']),
      salt: map['salt'] as String?,
      caller: call?['caller'] as int?,
      contract: call?['contract'] == null ? null : Bid.fromJson(call!['contract']),
      estimates:
          map['estimates'] == null ? null : [for (final n in _list(map['estimates'])) n as int?],
      tricks: _intsOrNull(map['tricks']),
      scores: _intsOrNull(map['scores']),
    );
  }

  final int? caller;
  final Bid? contract;

  /// Per seat; null for a seat that never estimated.
  final List<int?>? estimates;
  final List<int>? tricks;
  final List<int>? scores;
}

/// A round of Tarneeb; [outcome] is null until it is scored, and for a deal all four passed.
final class TarneebHistoryRound extends PastRound {
  const TarneebHistoryRound({
    required super.number,
    required super.dealer,
    required super.commitment,
    super.deckOrder,
    super.salt,
    this.outcome,
  });

  factory TarneebHistoryRound.fromJson(Object? json) {
    final map = _map(json);
    final call = map['call'] == null ? null : _map(map['call']);
    final tricks = _intsOrNull(map['tricks']);
    final scores = _intsOrNull(map['scores']);
    return TarneebHistoryRound(
      number: map['number'] as int,
      dealer: map['dealer'] as int,
      commitment: map['commitment'] as String,
      deckOrder: _intsOrNull(map['deckOrder']),
      salt: map['salt'] as String?,
      outcome:
          call == null || tricks == null || scores == null
              ? null
              : TarneebOutcome(
                buyer: call['buyer'] as int,
                contract: Bid.fromJson(call['contract']),
                tricks: tricks,
                scores: scores,
              ),
    );
  }

  final TarneebOutcome? outcome;
}

/// A round of Trix; [king], [contract] and [scores] are null until it is scored.
final class TrixHistoryRound extends PastRound {
  const TrixHistoryRound({
    required super.number,
    required super.dealer,
    required super.commitment,
    super.deckOrder,
    super.salt,
    this.king,
    this.contract,
    this.doubles = const [],
    this.tricks,
    this.scores,
  });

  factory TrixHistoryRound.fromJson(Object? json) {
    final map = _map(json);
    final call = map['call'] == null ? null : _map(map['call']);
    return TrixHistoryRound(
      number: map['number'] as int,
      dealer: map['dealer'] as int,
      commitment: map['commitment'] as String,
      deckOrder: _intsOrNull(map['deckOrder']),
      salt: map['salt'] as String?,
      king: call?['king'] as int?,
      contract: call == null ? null : TrixContract.parse(call['contract']),
      doubles: [
        if (call != null)
          for (final double in _list(call['doubles'])) TrixDouble.fromJson(double),
      ],
      tricks: _intsOrNull(map['tricks']),
      scores: _intsOrNull(map['scores']),
    );
  }

  final int? king;
  final TrixContract? contract;
  final List<TrixDouble> doubles;

  /// Per seat.
  final List<int>? tricks;
  final List<int>? scores;
}

/// A match round by round (`GET /matches/:id`, for its players only, live or finished).
@immutable
class MatchDetail {
  const MatchDetail({
    required this.id,
    required this.roomId,
    required this.startedAt,
    required this.endedAt,
    required this.players,
    required this.standings,
    required this.mySeat,
    required this.rounds,
    this.rules,
    this.gameType = GameType.estimation,
  });

  factory MatchDetail.fromJson(Object? json) {
    final map = _map(json);
    final gameType = GameType.parse(map['gameType']);
    final ended = map['endedAt'] as String?;
    return MatchDetail(
      id: map['id'] as String,
      roomId: map['roomId'] as String,
      startedAt: DateTime.parse(map['startedAt'] as String),
      endedAt: ended == null ? null : DateTime.parse(ended),
      players: _players(map['players']),
      standings: _standings(map['standings']),
      mySeat: map['mySeat'] as int,
      gameType: gameType,
      rounds: [
        for (final round in _list(map['rounds']))
          switch (gameType) {
            GameType.estimation => HistoryRound.fromJson(round),
            GameType.tarneeb => TarneebHistoryRound.fromJson(round),
            GameType.trix => TrixHistoryRound.fromJson(round),
          },
      ]..sort((a, b) => a.number.compareTo(b.number)),
      rules: map['rules'] == null ? null : GameRules.fromJson(gameType, map['rules']),
    );
  }

  final String id;
  final GameType gameType;

  /// The house rules it was played by (LAM-68); null when they can't be read.
  final GameRules? rules;

  /// The room it was played in, where a rematch starts.
  final String roomId;
  final DateTime startedAt;
  final DateTime? endedAt;

  /// The four seats, in seat order.
  final List<MatchPlayer> players;

  /// Null while the match is played, and for one abandoned before its end.
  final List<Standing>? standings;
  final int mySeat;

  /// Rounds of the match's own game, in order.
  final List<PastRound> rounds;
}
