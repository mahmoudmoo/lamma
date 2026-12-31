import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/table_screen.dart';

import '../../helpers/fake_backend.dart';
import '../friends/friends_test_helpers.dart';
import 'match_fixtures.dart';
import 'tarneeb_fixtures.dart';

/// A table with four people, all in one room so they can chat.
class LiveTable {
  LiveTable._(this.tester, this.backend, this.people, this.roomId, this.container);

  final WidgetTester tester;
  final FakeBackend backend;

  /// The four players in seat order; the first is the one who looks at the table.
  final List<Me> people;
  final String roomId;
  final ProviderContainer container;

  static const longNames = [
    'Mahmoud Abdelrahman El-Sayed',
    'Mostafa Abdelfattah Ibrahim',
    'عبد الرحمن محمد عبد السلام',
    'Sara-Christina Montgomery III',
  ];

  static Future<LiveTable> open(
    WidgetTester tester,
    Map<String, Object?> view, {
    Locale locale = const Locale('en'),
    Size size = const Size(360, 800),
    List<String> names = const ['Mahmoud', 'Omar', 'Ahmed', 'Sara'],
  }) async {
    final backend = FakeBackend();
    final people = [
      for (final (i, name) in names.indexed)
        backend.seed(
          email: 'p$i@lamma.example',
          password: 'pw',
          username: 'player$i',
          displayName: name,
        ),
    ];
    final roomId = backend.rooms.openRoomAs(people.first);
    people.skip(1).forEach((person) => backend.rooms.joinAs(person, roomId));
    backend.match.open(
      matchId,
      [
        for (final (i, person) in people.indexed)
          MatchPlayer(seat: i, userId: person.id, username: 'player$i', displayName: names[i]),
      ],
      view,
      roomId: roomId,
    );
    final container = await pumpSignedIn(
      tester,
      backend: backend,
      email: 'p0@lamma.example',
      locale: locale,
    );
    tester.view.physicalSize = size;
    container.read(routerProvider).go(AppRoutes.match(matchId));
    await tester.pumpAndSettle();
    expect(find.byType(TableScreen), findsOneWidget);
    // The question about voice is asked once and stays over the table until it is answered.
    await tester.tap(find.byKey(const Key('voice-later')));
    await tester.pumpAndSettle();
    return LiveTable._(tester, backend, people, roomId, container);
  }

  /// The server plays a new view, and the screen draws its first frame.
  Future<void> send(Map<String, Object?> view) async {
    backend.match.sendView(view);
    await tester.pump();
    await tester.pump();
  }

  /// The total shown beside [seat] right now.
  String score(int seat) =>
      tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(ValueKey('seat-score-$seat')),
              matching: find.byType(Text),
            ),
          )
          .data!;

  /// Fails unless every score and everything a seat says is whole, on the screen and clear of
  /// everything else on the table.
  void expectSeatsClear(String when) {
    final screen = Offset.zero & tester.view.physicalSize;
    final facts = <String, List<Offset>>{};
    for (var seat = 0; seat < 4; seat++) {
      for (final what in ['seat-score', 'seat-badge']) {
        final finder = find.byKey(ValueKey('$what-$seat'));
        if (what == 'seat-score') expect(finder, findsOneWidget, reason: '$when: seat $seat');
        if (finder.evaluate().isNotEmpty) facts['$what-$seat'] = _corners(finder);
      }
    }
    final others = <String, List<Offset>>{};
    void add(String name, Finder finder) {
      for (final (i, element) in finder.evaluate().indexed) {
        others['$name $i'] = _cornersOf(element.renderObject! as RenderBox);
      }
    }

    add('card', find.byType(PlayingCardView));
    // Since Dec 30 a move to choose pops up in the middle of the screen (Mahmoud's ask): while it is
    // open it may sit over the side seats, so it is not counted here; it closes as soon as the
    // player answers.
    for (final key in const [
      'call-box',
      'bid-box',
      'round-over',
      'table-redeal',
      'table-turn',
      'table-look',
      'table-leave',
      'voice-join-call',
      'voice-mic',
      'voice-call',
      'chat-open',
      'sticker-open',
      'score-strip-tab-face',
      'table-round',
      'table-trump',
      'table-balance',
      'team-strip',
    ]) {
      add(key, find.byKey(Key(key)));
    }
    for (var seat = 0; seat < 4; seat++) {
      add('bubble-$seat', find.byKey(ValueKey('seat-bubble-$seat')));
      add('sticker-$seat', find.byKey(ValueKey('seat-sticker-$seat')));
    }
    for (final MapEntry(key: fact, value: shape) in facts.entries) {
      for (final corner in shape) {
        expect(
          screen.inflate(0.5).contains(corner),
          isTrue,
          reason: '$when: $fact is off the screen at $corner',
        );
      }
      for (final MapEntry(key: other, value: over) in {...others, ...facts}.entries) {
        if (other == fact) continue;
        expect(_overlap(shape, over), isFalse, reason: '$when: $other covers $fact');
      }
    }
  }

  static List<Offset> _corners(Finder finder) =>
      _cornersOf(finder.evaluate().single.renderObject! as RenderBox);

  static List<Offset> _cornersOf(RenderBox box) => [
    for (final corner in [
      Offset.zero,
      Offset(box.size.width, 0),
      Offset(box.size.width, box.size.height),
      Offset(0, box.size.height),
    ])
      box.localToGlobal(corner),
  ];

  /// Whether two rectangles overlap by more than a pixel, tilted cards included (separating axes).
  static bool _overlap(List<Offset> a, List<Offset> b) {
    for (final shape in [a, b]) {
      for (var i = 0; i < 2; i++) {
        final edge = shape[i + 1] - shape[i];
        if (edge.distance == 0) return false;
        final axis = Offset(-edge.dy, edge.dx) / edge.distance;
        (double, double) range(List<Offset> points) {
          final along = [for (final p in points) p.dx * axis.dx + p.dy * axis.dy];
          return (along.reduce(math.min), along.reduce(math.max));
        }

        final (aFrom, aTo) = range(a);
        final (bFrom, bTo) = range(b);
        if (aTo <= bFrom + 1 || bTo <= aFrom + 1) return false;
      }
    }
    return true;
  }
}

/// Totals with a minus sign and three digits, the widest a badge has to hold.
const List<int> wideTotals = [-120, 345, -98, 128];

List<Map<String, Object?>> _estimates(int caller, int tricks) => [
  for (var i = 0; i < 4; i++) seatStatus(estimate: i == caller ? tricks : (i == 1 ? 0 : 3)),
];

/// Three cards on the table and the player's turn.
/// Seats 1 to 3 have played to the trick; with [mine], the player too (seat 0, first).
Map<String, Object?> estimationPlaying({
  int version = 1,
  List<int> totals = wideTotals,
  bool mine = false,
}) => viewJson(
  version: version,
  phase: 'PLAYING',
  caller: 3,
  contract: bid(12, 'hearts'),
  seats: _estimates(3, 12),
  totalEstimate: 18,
  balance: 'over',
  tricksWon: const [2, 1, 3, 4],
  totals: totals,
  currentTrick: [
    if (mine) {'seat': 0, 'card': card(2, 'h')},
    for (final (i, rank) in [5, 9, 14].indexed) {'seat': i + 1, 'card': card(rank, 'h')},
  ],
  turn: mine ? 1 : 0,
  legal: mine ? const [] : [play(card(14, 'h'))],
);

/// The call phase; [turn] is whose move it is (mine by default, so the call popup is open).
Map<String, Object?> estimationCalling({int turn = 0}) => viewJson(
  totals: wideTotals,
  turn: turn,
  legal: turn == 0 ? [pass(), ...callsAbove(12, 'hearts')] : const [],
  seats: [
    seatStatus(),
    seatStatus(dashCall: true),
    seatStatus(passed: true),
    seatStatus(lastCall: bid(12, 'hearts')),
  ],
  highestCall: {...bid(12, 'hearts'), 'seat': 3},
);

/// The tallest panel: a call of 13 leaves fourteen numbers to choose from.
Map<String, Object?> estimationEstimating() => viewJson(
  phase: 'ESTIMATING',
  totals: wideTotals,
  caller: 3,
  contract: bid(13, 'hearts'),
  seats: [seatStatus(), seatStatus(estimate: 0), seatStatus(estimate: 3), seatStatus(estimate: 13)],
  legal: [for (var n = 0; n <= 12; n++) estimate(n)],
);

/// Round 3 was just scored; before it the totals were [before].
Map<String, Object?> estimationScored({
  int version = 2,
  List<int> before = const [100, 5, -1, -9],
}) => viewJson(
  version: version,
  status: 'BETWEEN_ROUNDS',
  phase: 'ENDED',
  turn: null,
  caller: 0,
  contract: bid(5, 'spades'),
  seats: [
    seatStatus(estimate: 5),
    seatStatus(estimate: 0),
    seatStatus(estimate: 3),
    seatStatus(estimate: 5),
  ],
  totalEstimate: 13,
  balance: 'exact',
  tricksWon: const [5, 0, 4, 4],
  history: [roundRecord()],
  totals: [before[0] + 25, before[1] + 23, before[2] - 1, before[3] - 11],
  hand: const [],
);

/// Seats 1 to 3 have played to the trick; with [mine], the player too (seat 0, first).
Map<String, Object?> tarneebPlaying({
  int version = 1,
  List<int> totals = const [-26, 128],
  bool mine = false,
}) => tarneebView(
  version: version,
  phase: 'PLAYING',
  buyer: 1,
  contract: bid(12, 'spades'),
  totals: totals,
  teamTricks: const [4, 6],
  currentTrick: [
    if (mine) {'seat': 0, 'card': card(2, 'h')},
    for (final (i, rank) in [5, 9, 14].indexed) {'seat': i + 1, 'card': card(rank, 'h')},
  ],
  turn: mine ? 1 : 0,
  legal: mine ? const [] : [play(card(14, 'h'))],
);

Map<String, Object?> tarneebBidding() => tarneebView(
  totals: const [-26, 128],
  legal: [pass(), ...bidsAbove(12, 'hearts')],
  seats: [
    tarneebSeat(),
    tarneebSeat(passed: true),
    tarneebSeat(lastBid: bid(11, 'spades')),
    tarneebSeat(lastBid: bid(12, 'hearts')),
  ],
  highestBid: {...bid(12, 'hearts'), 'seat': 3},
);

/// Round 3 was just scored: the buyer in seat [buyer] made 8 ♠, or missed it.
Map<String, Object?> tarneebScored({int version = 2, int buyer = 2, bool made = true}) =>
    tarneebView(
      version: version,
      status: 'BETWEEN_ROUNDS',
      phase: 'ENDED',
      turn: null,
      buyer: buyer,
      contract: bid(8, 'spades'),
      teamTricks: made ? const [9, 4] : const [6, 7],
      history: [
        tarneebRecord(
          roundNumber: 3,
          buyer: buyer,
          teamTricks: made ? const [9, 4] : const [6, 7],
          scores: made ? const [9, 0] : const [-8, 7],
        ),
      ],
      totals: made ? const [21, 9] : const [4, 16],
      hand: const [],
    );
