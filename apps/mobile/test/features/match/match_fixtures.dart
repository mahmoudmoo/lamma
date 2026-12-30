import 'package:lamma/features/match/domain/match_models.dart';

/// A card id from a rank (2–14) and a suit letter (c, d, h, s): `card(14, 's')` is the A♠.
int card(int rank, String suit) => 'cdhs'.indexOf(suit) * 13 + rank - 2;

const matchId = '11111111-1111-4111-8111-111111111111';

Map<String, Object?> seatStatus({
  bool passed = false,
  bool dashCall = false,
  Map<String, Object?>? lastCall,
  int? estimate,
}) => {
  'hasActed': passed || dashCall || lastCall != null,
  'passed': passed,
  'dashCall': dashCall,
  'lastCall': lastCall,
  'estimate': estimate,
};

Map<String, Object?> bid(int tricks, String trump) => {'tricks': tricks, 'trump': trump};

/// A `match:view` payload as the server sends it, with every field a test may change.
Map<String, Object?> viewJson({
  int seat = 0,
  int version = 1,
  DateTime? deadline,
  List<Map<String, Object?>> legal = const [],
  String status = 'IN_ROUND',
  int roundNumber = 3,
  int rounds = 18,
  bool riskRule = true,
  List<int> totals = const [0, 0, 0, 0],
  List<Object?> history = const [],
  List<Object?>? ranking,
  String phase = 'CALLING',
  int? turn = 0,
  int dealer = 3,
  List<Map<String, Object?>>? seats,
  Map<String, Object?>? highestCall,
  int? caller,
  Map<String, Object?>? contract,
  List<int> estimationOrder = const [],
  int? totalEstimate,
  String? balance,
  List<Map<String, Object?>> currentTrick = const [],
  List<Map<String, Object?>> completedTricks = const [],
  List<int> tricksWon = const [0, 0, 0, 0],
  List<int>? hand,
}) => {
  'matchId': matchId,
  'seat': seat,
  'version': version,
  'deadline': deadline?.toUtc().toIso8601String(),
  'legal': legal,
  'view': {
    'config': {
      'rounds': rounds,
      'minCall': 4,
      'maxCall': 13,
      'dashCallEnabled': true,
      'maxDashCallsPerRound': 2,
      'allPass': 'redeal',
      'riskRule': riskRule,
      'turnTimeoutMs': 30000,
    },
    'status': status,
    'roundNumber': roundNumber,
    'dealer': dealer,
    'commitment': 'ab' * 32,
    'totals': totals,
    'history': history,
    'ranking': ranking,
    'round': {
      'seat': seat,
      'dealer': dealer,
      'phase': phase,
      'turn': turn,
      'seats': seats ?? [for (var i = 0; i < 4; i++) seatStatus()],
      'highestCall': highestCall,
      'caller': caller,
      'contract': contract,
      'estimationOrder': estimationOrder,
      'totalEstimate': totalEstimate,
      'balance': balance,
      'handSizes': [13, 13, 13, 13],
      'currentTrick': currentTrick,
      'completedTricks': completedTricks,
      'tricksWon': tricksWon,
      'hand': hand ?? sampleHand,
    },
  },
};

/// The prototype's hand: A K 10 7 4 ♠, A J 3 ♥, Q 9 ♣, K 8 2 ♦.
final List<int> sampleHand = [
  card(14, 's'),
  card(13, 's'),
  card(10, 's'),
  card(7, 's'),
  card(4, 's'),
  card(14, 'h'),
  card(11, 'h'),
  card(3, 'h'),
  card(12, 'c'),
  card(9, 'c'),
  card(13, 'd'),
  card(8, 'd'),
  card(2, 'd'),
];

Map<String, Object?> pass() => {'type': 'PASS'};
Map<String, Object?> dashCall() => {'type': 'DASH_CALL'};
Map<String, Object?> noDashCall() => {'type': 'NO_DASH_CALL'};
Map<String, Object?> call(int tricks, String trump) => {
  'type': 'CALL',
  'tricks': tricks,
  'trump': trump,
};
Map<String, Object?> estimate(int tricks) => {'type': 'ESTIMATE', 'tricks': tricks};
Map<String, Object?> play(int id) => {'type': 'PLAY_CARD', 'card': id};

/// Every call that beats [tricks] of [trump] (GAME_RULES §3.2), as the server lists them.
List<Map<String, Object?>> callsAbove(int tricks, String trump) {
  const order = ['clubs', 'diamonds', 'hearts', 'spades', 'sans'];
  return [
    for (var n = tricks; n <= 13; n++)
      for (final t in order)
        if (n > tricks || order.indexOf(t) > order.indexOf(trump)) call(n, t),
  ];
}

/// The four players of the prototype: you (Mahmoud), Ahmed, Sara and a bot.
List<MatchPlayer> samplePlayers({String me = 'Mahmoud'}) => [
  MatchPlayer(seat: 0, userId: 'u-me', username: 'me', displayName: me),
  const MatchPlayer(seat: 1, botLevel: 'NORMAL'),
  const MatchPlayer(seat: 2, userId: 'u-ahmed', username: 'ahmed', displayName: 'Ahmed'),
  const MatchPlayer(seat: 3, userId: 'u-sara', username: 'sara', displayName: 'Sara'),
];

/// A scored round as `history` holds it.
Map<String, Object?> roundRecord({
  int roundNumber = 3,
  int caller = 0,
  String balance = 'over',
  List<Map<String, Object?>>? scores,
  List<int>? deckOrder,
  String salt = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
  String commitment = 'ae0500e5b5ab9dca0c49a0d5c15ab8102475090856a95317fed57a87f5ff94c7',
}) => {
  'roundNumber': roundNumber,
  'dealer': 3,
  'result': {'caller': caller, 'balance': balance, 'seats': const <Object?>[]},
  'scores':
      scores ??
      [
        seatScore(0, 'caller', 5, 5, [row('exact', 15), row('caller', 10)]),
        seatScore(1, 'dash', 0, 0, [row('dash', 23)]),
        seatScore(2, 'estimator', 3, 4, [row('missed', -1)]),
        seatScore(3, 'with', 5, 4, [row('missed', -1), row('with', -10)]),
      ],
  'reveal': {
    'commitment': commitment,
    'deckOrder': deckOrder ?? [for (var i = 0; i < 52; i++) i],
    'salt': salt,
  },
};

Map<String, Object?> seatScore(
  int seat,
  String role,
  int estimate,
  int tricks,
  List<Object?> rows,
) {
  final total = rows.fold<int>(0, (sum, r) => sum + ((r! as Map)['points'] as int));
  return {
    'seat': seat,
    'role': role,
    'estimate': estimate,
    'tricks': tricks,
    'made': estimate == tricks,
    'rows': rows,
    'total': total,
  };
}

Map<String, Object?> row(String kind, int points, [int multiplier = 1]) => {
  'kind': kind,
  'points': points,
  'multiplier': multiplier,
};
