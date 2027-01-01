import 'match_fixtures.dart';

Map<String, Object?> chooseGame(String contract) => {
  'type': 'CHOOSE_CONTRACT',
  'contract': contract,
};
Map<String, Object?> doubleCards(List<int> cards) => {'type': 'DOUBLE', 'cards': cards};

/// The K♥, and the queens of ♣ ♦ ♥ ♠.
const kingOfHeartsId = 37;
const queenIds = [10, 23, 36, 49];

/// A scored Trix round as `history` holds it.
Map<String, Object?> trixRecord({
  int roundNumber = 1,
  int king = 0,
  String contract = 'QUEENS',
  List<int> scores = const [0, -25, -50, 0],
  List<Map<String, Object?>> doubles = const [],
}) => {
  'roundNumber': roundNumber,
  'dealer': 3,
  'king': king,
  'contract': contract,
  'doubles': doubles,
  'scores': scores,
  'reveal': (roundRecord()['reveal']! as Map).cast<String, Object?>(),
};

/// A Trix `match:view` payload, with every field a test may change.
Map<String, Object?> trixView({
  int seat = 0,
  int version = 1,
  List<Map<String, Object?>> legal = const [],
  String status = 'IN_ROUND',
  bool complex = false,
  int roundNumber = 2,
  int kingdom = 1,
  List<int> totals = const [0, -25, -50, 0],
  List<Object?>? history,
  List<Object?>? ranking,
  String phase = 'CHOOSING',
  int? turn = 0,
  int king = 0,
  List<String> played = const ['QUEENS'],
  String? contract,
  List<Map<String, Object?>> doubles = const [],
  List<int> answered = const [],
  List<Map<String, Object?>> currentTrick = const [],
  List<int> tricksWon = const [0, 0, 0, 0],
  List<Map<String, int>?> rows = const [null, null, null, null],
  List<int> finished = const [],
  List<int>? hand,
}) => {
  'matchId': matchId,
  'gameType': 'TRIX',
  'seat': seat,
  'version': version,
  'deadline': null,
  'legal': legal,
  'view': {
    'config': {'complex': complex, 'doubling': true, 'turnTimeoutMs': 30000},
    'status': status,
    'roundNumber': roundNumber,
    'kingdom': kingdom,
    'dealer': 3,
    'commitment': 'ab' * 32,
    'totals': totals,
    'history': history ?? [trixRecord()],
    'ranking': ranking,
    'round': {
      'seat': seat,
      'dealer': 3,
      'king': king,
      'played': played,
      'phase': phase,
      'turn': turn,
      'contract': contract,
      'doubles': doubles,
      'answered': answered,
      'handSizes': [13, 13, 13, 13],
      'currentTrick': currentTrick,
      'completedTricks': const <Object?>[],
      'tricksWon': tricksWon,
      'rows': rows,
      'layoutPlays': const <Object?>[],
      'finished': finished,
      'hand': hand ?? trixHand,
    },
  },
};

/// K♥ Q♥ 9♥ 5♥ 2♥, Q♠ 8♠ 3♠, J♣ 10♣ 4♣, 7♦ 6♦.
final List<int> trixHand = [
  card(13, 'h'),
  card(12, 'h'),
  card(9, 'h'),
  card(5, 'h'),
  card(2, 'h'),
  card(12, 's'),
  card(8, 's'),
  card(3, 's'),
  card(11, 'c'),
  card(10, 'c'),
  card(4, 'c'),
  card(7, 'd'),
  card(6, 'd'),
];
