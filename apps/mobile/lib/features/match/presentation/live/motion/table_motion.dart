import 'package:flutter/material.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/card_back_image.dart';
import 'package:lamma/features/match/presentation/live/motion/trump_flash.dart';

/// The table's movements (LAM-82, LAM-83), for both games.
///
/// The server's state is the truth and a movement only decorates it: every card is built where it
/// belongs at once, and only its picture comes from somewhere else for a moment (`MovingCard`). So
/// a movement that is cut short, skipped or never drawn always leaves the right cards on the table.
///
/// This object is what the parts of one table share: where things are, the running deal, the trump
/// that just cut a trick, and the trick that just reached its winner. `ScoreFelt` owns it.
class TableMotion {
  TableMotion(TickerProvider vsync)
    : _deal = AnimationController(vsync: vsync, duration: DealTimes.total, value: 1),
      _flash = AnimationController(vsync: vsync, duration: TrumpCut.total, value: 1);

  final AnimationController _deal;
  final AnimationController _flash;
  TrumpCut? _trumpCut;
  final _won = ValueNotifier<TrickWon?>(null);
  final _cuts = ValueNotifier<int>(0);
  final List<GlobalKey> _seats = [
    for (var seat = 0; seat < 4; seat++) GlobalKey(debugLabel: 'seat $seat'),
  ];
  final _handPlaces = <PlayingCard, HandPlace>{};

  /// The cards' back in the table's look.
  final backs = CardBackImage();

  /// On the box whose centre the cards are dealt from.
  final GlobalKey middle = GlobalKey(debugLabel: 'middle of the table');

  /// On the player's hand.
  final GlobalKey hand = GlobalKey(debugLabel: 'hand');

  /// On the played cards.
  final GlobalKey trick = GlobalKey(debugLabel: 'trick');

  /// The running deal, 0 to 1 over [DealTimes.total]; 1 at rest.
  Animation<double> get deal => _deal;

  /// The running trump flash, 0 to 1 over [TrumpCut.total]; 1 at rest.
  Animation<double> get flash => _flash;

  /// The trump the flash is about.
  TrumpCut? get trumpCut => _trumpCut;

  /// The last trick that reached its winner; null once there is nothing to show about it.
  ValueNotifier<TrickWon?> get won => _won;

  /// Grows when every movement has to end at once.
  Listenable get cuts => _cuts;

  /// On [seat]'s picture: cards fly from it and to it.
  GlobalKey seat(int seat) => _seats[seat];

  void startDeal() => _deal.forward(from: 0);

  /// Shows the dealt cards at once. Any touch does, so a deal never costs a player their time.
  void finishDeal() {
    if (_deal.value < 1) _deal.value = 1;
  }

  /// Flashes for a trump that is on its way to the table. One flash at a time: a higher trump that
  /// follows at once does not start another.
  void startFlash(TrumpCut cut) {
    if (_flash.value < 1) return;
    _trumpCut = cut;
    _flash.forward(from: 0);
  }

  /// Ends every movement: the table shows the server's state as it is.
  void cut() {
    finishDeal();
    if (_flash.value < 1) _flash.value = 1;
    _won.value = null;
    _cuts.value++;
  }

  /// Remembers where the hand shows [card], for its flight once it has left the hand.
  void placeInHand(PlayingCard card, HandPlace place) => _handPlaces[card] = place;

  HandPlace? placeOf(PlayingCard card) => _handPlaces[card];

  void dispose() {
    _deal.dispose();
    _flash.dispose();
    _won.dispose();
    _cuts.dispose();
    backs.dispose();
  }

  /// The centre of what [anchor] is on, as [viewer] measures; null while it is not on the screen.
  static Offset? centreOf(GlobalKey anchor, RenderBox viewer) {
    final box = _boxOf(anchor);
    return box == null ? null : pointOf(anchor, box.size.center(Offset.zero), viewer);
  }

  /// [point] of what [anchor] is on, as [viewer] measures.
  static Offset? pointOf(GlobalKey anchor, Offset point, RenderBox viewer) {
    final box = _boxOf(anchor);
    return box == null ? null : viewer.globalToLocal(box.localToGlobal(point));
  }

  static RenderBox? _boxOf(GlobalKey anchor) {
    final box = anchor.currentContext?.findRenderObject();
    return box is RenderBox && box.attached && box.hasSize ? box : null;
  }
}

/// A card's place in the hand: its centre there and its tilt.
typedef HandPlace = ({Offset centre, double angle});

/// A trick that reached [seat]; a new object for every trick.
class TrickWon {
  TrickWon(this.seat);

  final int seat;
}

/// Hands the table's [TableMotion] to its parts; there is none outside a table.
class TableMotionScope extends InheritedWidget {
  const TableMotionScope({required this.motion, required super.child, super.key});

  final TableMotion motion;

  static TableMotion? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TableMotionScope>()?.motion;

  @override
  bool updateShouldNotify(TableMotionScope old) => old.motion != motion;
}

/// Whether [now] is the one move after [before] and the player was there to see it. Anything else
/// (a reconnect, a hidden app, several moves between two frames) is shown as it is, not played.
bool followsOn(TableState before, TableState now) =>
    now.live && now.view.version == before.view.version + 1;

/// Whether the move from [before] to [now] finished a trick of the same deal.
bool finishesTrick(TableState before, TableState now) =>
    !isNewDeal(before, now) &&
    now.view.round.completedTricks.length > before.view.round.completedTricks.length;

/// Whether [now] shows a new deal after [before] (a round, or the same one dealt again). Every deal
/// has its own commitment (GAME_RULES §2.2).
bool isNewDeal(TableState before, TableState now) => before.view.commitment != now.view.commitment;

/// How a deal is timed. Each card's flight and turn are movements of their own (≤ 300 ms).
abstract final class DealTimes {
  static const _cards = 13;

  /// Between two cards of the same seat.
  static const step = Duration(milliseconds: 35);
  static const flight = Duration(milliseconds: 260);

  /// Between two of the player's cards turning over, once all have landed.
  static const turnStep = Duration(milliseconds: 15);
  static const turn = Duration(milliseconds: 200);

  static final Duration _landed = step * (_cards - 1) + flight;
  static final Duration total = _landed + turnStep * (_cards - 1) + turn;

  /// How far card [index] of a seat has flown when the deal is at [value].
  static double flown(double value, int index) => _part(value, step * index, flight);

  /// How far card [index] of the player's hand has turned over.
  static double turned(double value, int index) => _part(value, _landed + turnStep * index, turn);

  static double _part(double value, Duration start, Duration length) =>
      ((total.inMicroseconds * value - start.inMicroseconds) / length.inMicroseconds).clamp(0, 1);
}

/// Cards are as wide in the hand as on the table, so a played one keeps its size.
const double tableCardWidth = 52;

/// Quick away, soft landing.
const Curve flightCurve = Cubic(0.2, 0.8, 0.3, 1);

/// Like [flightCurve], a little past its place and back: a card put down.
const Curve settleCurve = Cubic(0.2, 0.9, 0.3, 1.18);

/// Whether the cards of [table] were just dealt: nobody has played one.
bool isDealt(TableState table) =>
    table.view.status == MatchStatus.inRound &&
    table.view.round.phase != RoundPhase.playing &&
    table.view.round.phase != RoundPhase.layout &&
    table.view.round.hand.isNotEmpty;
