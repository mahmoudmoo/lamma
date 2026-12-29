import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

Map<String, dynamic> _map(Object? json) => json! as Map<String, dynamic>;
List<Object?> _list(Object? json) => json! as List<Object?>;
List<int> _ints(Object? json) => [for (final value in _list(json)) value! as int];

/// TARNEEB_RULES §3.1 — the highest number a bid can name: every trick (kaboot).
const maxTarneebBid = 13;

/// TARNEEB_RULES §1 — team 0 is seats 0 and 2, team 1 is seats 1 and 3.
int teamOfSeat(int seat) => seat % 2;

/// The seat facing [seat]: their partner.
int partnerOf(int seat) => (seat + 2) % 4;

/// The two seats of [team].
List<int> seatsOfTeam(int team) => [team, team + 2];

/// What everyone knows about one seat in the bidding.
@immutable
class TarneebSeatStatus {
  const TarneebSeatStatus({this.passed = false, this.lastBid});

  factory TarneebSeatStatus.fromJson(Object? json) {
    final map = _map(json);
    return TarneebSeatStatus(
      passed: map['passed'] as bool,
      lastBid: map['lastBid'] == null ? null : Bid.fromJson(map['lastBid']),
    );
  }

  /// Out of the bidding for the round (TARNEEB_RULES §3.4).
  final bool passed;
  final Bid? lastBid;
}

/// How a round went for its Buyer (TARNEEB_RULES §6). A live match and the history both read one.
@immutable
class TarneebOutcome {
  const TarneebOutcome({
    required this.buyer,
    required this.contract,
    required this.tricks,
    required this.scores,
  });

  final int buyer;
  final Bid contract;

  /// Tricks taken, per team.
  final List<int> tricks;

  /// Points of the round, per team.
  final List<int> scores;

  int get buyingTeam => teamOfSeat(buyer);

  bool get made => tricks[buyingTeam] >= contract.tricks;

  /// A bid of every trick, which has its own points.
  bool get kaboot => contract.tricks == maxTarneebBid;
}

/// A scored round.
@immutable
class TarneebRoundRecord {
  const TarneebRoundRecord({
    required this.roundNumber,
    required this.outcome,
    required this.reveal,
  });

  factory TarneebRoundRecord.fromJson(Object? json) {
    final map = _map(json);
    final result = _map(map['result']);
    return TarneebRoundRecord(
      roundNumber: map['roundNumber'] as int,
      outcome: TarneebOutcome(
        buyer: result['buyer'] as int,
        contract: Bid.fromJson(result['contract']),
        tricks: _ints(result['teamTricks']),
        scores: _ints(map['scores']),
      ),
      reveal: DeckReveal.fromJson(map['reveal']),
    );
  }

  final int roundNumber;
  final TarneebOutcome outcome;
  final DeckReveal reveal;
}

/// A Tarneeb round as one seat sees it. The only hand in it is the viewer's: a partner's is as
/// hidden as an opponent's (TARNEEB_RULES §2).
final class TarneebRoundView extends RoundView {
  TarneebRoundView(super.json)
    : seats = [for (final seat in _list(json['seats'])) TarneebSeatStatus.fromJson(seat)],
      highestBid = json['highestBid'] == null ? null : Bid.fromJson(json['highestBid']),
      highestBidder = json['highestBid'] == null ? null : _map(json['highestBid'])['seat'] as int,
      buyer = json['buyer'] as int?,
      contract = json['contract'] == null ? null : Bid.fromJson(json['contract']),
      teamTricks = _ints(json['teamTricks']),
      super.shared();

  final List<TarneebSeatStatus> seats;
  final Bid? highestBid;
  final int? highestBidder;

  /// The highest bidder once the bidding is over, with their [contract] (TARNEEB_RULES §3.5).
  final int? buyer;
  @override
  final Bid? contract;

  /// Tricks taken so far, per team.
  final List<int> teamTricks;
}

/// A Tarneeb match as one seat sees it: two teams, first to the target wins.
final class TarneebMatchView extends MatchView {
  /// Reads a whole `match:view` payload.
  TarneebMatchView(super.json)
    : houseRules = TarneebRules.fromEngineConfig(_map(json['view'])['config']),
      totals = _ints(_map(json['view'])['totals']),
      history = [
        for (final record in _list(_map(json['view'])['history']))
          TarneebRoundRecord.fromJson(record),
      ],
      round = TarneebRoundView(_map(_map(json['view'])['round'])),
      super.shared();

  /// Per team.
  final List<int> totals;
  final List<TarneebRoundRecord> history;

  @override
  final TarneebRules houseRules;

  @override
  final TarneebRoundView round;

  @override
  GameType get gameType => GameType.tarneeb;

  @override
  int get roundsScored => history.length;

  int get myTeam => teamOfSeat(seat);
  int get otherTeam => 1 - myTeam;
}
