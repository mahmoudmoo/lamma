import 'match_fixtures.dart';

/// Suits from the lowest to the highest (TARNEEB_RULES §3.2).
const _suits = ['clubs', 'diamonds', 'hearts', 'spades'];

Map<String, Object?> tarneebBid(int tricks, String trump) => {
  'type': 'BID',
  'tricks': tricks,
  'trump': trump,
};

/// Every bid that beats [tricks] of [trump], as the server lists them; all from 7♣ with none.
List<Map<String, Object?>> bidsAbove([int tricks = 6, String trump = 'spades']) => [
  for (var n = tricks; n <= 13; n++)
    for (final (i, suit) in _suits.indexed)
      if (n > tricks || i > _suits.indexOf(trump)) tarneebBid(n, suit),
];

Map<String, Object?> tarneebSeat({bool passed = false, Map<String, Object?>? lastBid}) => {
  'passed': passed,
  'lastBid': lastBid,
};

/// A scored Tarneeb round as `history` holds it.
Map<String, Object?> tarneebRecord({
  int roundNumber = 1,
  int buyer = 0,
  Map<String, Object?>? contract,
  List<int> teamTricks = const [9, 4],
  List<int> scores = const [9, 0],
}) => {
  'roundNumber': roundNumber,
  'dealer': 3,
  'result': {'buyer': buyer, 'contract': contract ?? bid(8, 'spades'), 'teamTricks': teamTricks},
  'scores': scores,
  'reveal': (roundRecord()['reveal']! as Map).cast<String, Object?>(),
};

/// A Tarneeb `match:view` payload, with every field a test may change.
Map<String, Object?> tarneebView({
  int seat = 0,
  int version = 1,
  DateTime? deadline,
  List<Map<String, Object?>> legal = const [],
  String status = 'IN_ROUND',
  int roundNumber = 3,
  int targetScore = 31,
  List<int> totals = const [0, 0],
  List<Object?> history = const [],
  List<Object?>? ranking,
  String phase = 'BIDDING',
  int? turn = 0,
  List<Map<String, Object?>>? seats,
  Map<String, Object?>? highestBid,
  int? buyer,
  Map<String, Object?>? contract,
  List<Map<String, Object?>> currentTrick = const [],
  List<int> teamTricks = const [0, 0],
  List<int>? hand,
}) => {
  'matchId': matchId,
  'gameType': 'TARNEEB',
  'seat': seat,
  'version': version,
  'deadline': deadline?.toUtc().toIso8601String(),
  'legal': legal,
  'view': {
    'config': {
      'minBid': 7,
      'allPass': 'redeal',
      'sansAllowed': false,
      'firstLead': 'anyCard',
      'turnTimeoutMs': 30000,
      'scoring': {'kabootMade': 26, 'kabootMissed': 26},
      'targetScore': targetScore,
    },
    'status': status,
    'roundNumber': roundNumber,
    'dealer': 3,
    'commitment': 'ab' * 32,
    'totals': totals,
    'history': history,
    'ranking': ranking,
    'round': {
      'seat': seat,
      'dealer': 3,
      'phase': phase,
      'turn': turn,
      'seats': seats ?? [for (var i = 0; i < 4; i++) tarneebSeat()],
      'highestBid': highestBid,
      'buyer': buyer,
      'contract': contract,
      'handSizes': [13, 13, 13, 13],
      'currentTrick': currentTrick,
      'completedTricks': const <Object?>[],
      'teamTricks': teamTricks,
      'hand': hand ?? sampleHand,
    },
  },
};

/// The final standings of two teams: partners share a place (TARNEEB_RULES §7).
List<Map<String, Object?>> teamRanking(List<int> totals) {
  final winner = totals[0] > totals[1] ? 0 : 1;
  return [
    for (final team in [winner, 1 - winner])
      for (final seat in [team, team + 2])
        {'seat': seat, 'total': totals[team], 'place': team == winner ? 1 : 3},
  ];
}
