import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/moving_card.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/live/motion/trump_flash.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';

/// The trick being played: each card flies from its seat, or from the player's
/// hand, to its place in front of it. A trump that cuts the trick flashes ([TrumpCut]). A finished trick stays a moment, then gathers to its winner.
///
/// The cards of the trick being played are always all here. The finished trick is the only thing
/// shown that the server's state has moved past, there is never more than one, and the next lead
/// sends it on its way at once, so fast bots cannot pile movements up.
class LiveTrick extends StatefulWidget {
  const LiveTrick({
    required this.table,
    required this.motion,
    this.after,
    this.wide = false,
    super.key,
  });

  final TableState table;
  final TableMotion motion;

  /// Wider than tall, for a table with little height (a phone held sideways): the top and bottom
  /// cards overlap, and the top one's corner still shows (Dec 30).
  final bool wide;

  /// Shown once the round is over and its last trick has gone to its winner.
  final Widget? after;

  /// A card's flight to the table.
  /// The box of the wide layout, which the table may draw bigger (LAM-93).
  static const wideSize = Size(192, 120);

  static const flight = Duration(milliseconds: 300);

  /// How long a finished trick stays before it goes to its winner.
  static const hold = Duration(milliseconds: 900);
  static const gather = Duration(milliseconds: 280);

  /// How long the last trick of a match has the table before the results open (LAM-85): its hold,
  /// its way to the winner, and a moment to see who that is.
  static const last = Duration(milliseconds: 1800);

  @override
  State<LiveTrick> createState() => _LiveTrickState();
}

class _LiveTrickState extends State<LiveTrick> with SingleTickerProviderStateMixin {
  static final double _gatherFrom =
      LiveTrick.hold.inMicroseconds / (LiveTrick.hold + LiveTrick.gather).inMicroseconds;

  /// The finished trick's time on the table: its hold, then its way to the winner. Kept at its full
  /// length under reduced motion too, where the hold is time to read and nothing moves after it.
  late final AnimationController _leave;
  late final CurvedAnimation _gather;
  CompletedTrick? _leaving;

  /// The card that arrived with the view on show, if it was seen arriving.
  PlayingCard? _arriving;
  bool _still = false;

  @override
  void initState() {
    super.initState();
    _leave = AnimationController(
      vsync: this,
      duration: LiveTrick.hold + LiveTrick.gather,
      animationBehavior: AnimationBehavior.preserve,
    )..addListener(_step);
    _gather = CurvedAnimation(
      parent: _leave,
      curve: Interval(_gatherFrom, 1, curve: Curves.easeIn),
    );
    widget.motion.cuts.addListener(_cut);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void didUpdateWidget(LiveTrick old) {
    super.didUpdateWidget(old);
    if (old.motion != widget.motion) {
      old.motion.cuts.removeListener(_cut);
      widget.motion.cuts.addListener(_cut);
    }
    final before = old.table.view;
    final now = widget.table.view;
    if (now.version == before.version) return;
    _arriving = null;
    if (!followsOn(old.table, widget.table) || isNewDeal(old.table, widget.table)) {
      _drop();
      return;
    }
    final finished = finishesTrick(old.table, widget.table) ? now.round.completedTricks.last : null;
    if (!_still) {
      final known = {for (final play in before.round.currentTrick) play.card};
      final plays = finished?.plays ?? now.round.currentTrick;
      _arriving = plays.where((play) => !known.contains(play.card)).lastOrNull?.card;
      if (_arriving != null && isTrumpCut(plays, now.round.contract?.trump.suit)) _flash(plays);
    }
    if (finished != null) {
      _leaving = finished;
      if (_still && now.status == MatchStatus.ended) {
        // Nothing follows it on the table: it stays until the results open.
        _leave.value = 0;
      } else {
        _leave.forward(from: 0);
      }
    } else if (_leaving != null && now.round.currentTrick.isNotEmpty) {
      if (_still) {
        _drop();
      } else if (_leave.value < _gatherFrom) {
        _leave.forward(from: _gatherFrom);
      }
    }
  }

  @override
  void dispose() {
    widget.motion.cuts.removeListener(_cut);
    _gather.dispose();
    _leave.dispose();
    super.dispose();
  }

  void _step() {
    final leaving = _leaving;
    if (leaving == null || _leave.value < (_still ? _gatherFrom : 1)) return;
    setState(_drop);
    widget.motion.won.value = TrickWon(leaving.winner);
  }

  void _drop() {
    _leaving = null;
    _leave.stop();
  }

  /// The last of [plays] cuts them.
  void _flash(List<TrickPlay> plays) {
    final mySeat = widget.table.view.seat;
    final side = sideOf(plays.last.seat, mySeat);
    widget.motion.startFlash(
      TrumpCut(
        centre: _spot(side) + const Offset(tableCardWidth, _height) / 2,
        tilt: _tilt(side),
        others: {
          for (final play in plays.take(plays.length - 1))
            play.card: _towards(_spot(sideOf(play.seat, mySeat)) - _spot(side)),
        },
      ),
    );
  }

  static Offset _towards(Offset way) => way / way.distance;

  void _cut() => setState(() {
    _arriving = null;
    _drop();
  });

  static const double _height = tableCardWidth * PlayingCardView.aspect;

  Size get _size => widget.wide ? LiveTrick.wideSize : const Size(180, 190);

  Offset _spot(TableSide side) => widget.wide ? _wideSpot(side) : _tallSpot(side);

  static Offset _wideSpot(TableSide side) => switch (side) {
    TableSide.top => const Offset(70, 0),
    TableSide.right => const Offset(140, 22),
    TableSide.bottom => const Offset(70, 44),
    TableSide.left => const Offset(0, 22),
  };

  static Offset _tallSpot(TableSide side) => switch (side) {
    TableSide.top => const Offset(64, 0),
    TableSide.right => const Offset(128, 56),
    TableSide.bottom => const Offset(64, 114),
    TableSide.left => const Offset(0, 56),
  };

  static double _tilt(TableSide side) => switch (side) {
    TableSide.right => 8 * math.pi / 180,
    TableSide.left => -8 * math.pi / 180,
    TableSide.top => 3 * math.pi / 180,
    TableSide.bottom => -2 * math.pi / 180,
  };

  @override
  Widget build(BuildContext context) {
    final round = widget.table.view.round;
    final mySeat = widget.table.view.seat;
    final leaving = _leaving;
    final after = widget.after;
    if (after != null && leaving == null && round.phase == RoundPhase.ended) return after;
    final plays = [...?leaving?.plays, ...round.currentTrick];
    // Wide, the top card lies under the bottom one, so the bottom card's corner shows whenever the
    // top card was played.
    final drawn = [
      for (final (i, play) in plays.indexed)
        if (!widget.wide || sideOf(play.seat, mySeat) == TableSide.top) (i, play),
      if (widget.wide)
        for (final (i, play) in plays.indexed)
          if (sideOf(play.seat, mySeat) != TableSide.top) (i, play),
    ];
    final bottom = _spot(TableSide.bottom);
    return RepaintBoundary(
      child: SizedBox(
        key: const Key('trick-area'),
        width: _size.width,
        height: _size.height,
        child: Stack(
          key: widget.motion.trick,
          clipBehavior: Clip.none,
          children: [
            if (round.phase == RoundPhase.playing && !plays.any((play) => play.seat == mySeat))
              Positioned(
                left: bottom.dx,
                top: bottom.dy,
                child: Container(
                  width: tableCardWidth,
                  height: _height,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: TableLookScope.of(context).outline, width: 2),
                  ),
                ),
              ),
            for (final (i, play) in drawn)
              Positioned(
                key: ValueKey('trick-card-${play.card.id}'),
                left: _spot(sideOf(play.seat, mySeat)).dx,
                top: _spot(sideOf(play.seat, mySeat)).dy,
                child: Transform.rotate(
                  angle: _tilt(sideOf(play.seat, mySeat)),
                  child: _TrickCard(
                    motion: widget.motion,
                    play: play,
                    tilt: _tilt(sideOf(play.seat, mySeat)),
                    fromHand: play.seat == mySeat,
                    flies: play.card == _arriving,
                    winner: i < (leaving?.plays.length ?? 0) ? leaving!.winner : null,
                    gather: _gather,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One played card, in its place from the start and drawn on its way there, then on its way to the
/// trick's [winner].
class _TrickCard extends StatefulWidget {
  const _TrickCard({
    required this.motion,
    required this.play,
    required this.tilt,
    required this.fromHand,
    required this.flies,
    required this.winner,
    required this.gather,
  });

  final TableMotion motion;
  final TrickPlay play;

  /// How the card lies in its place.
  final double tilt;
  final bool fromHand;

  /// The card was just seen being played.
  final bool flies;

  /// Who takes the card's trick; null while the trick is being played.
  final int? winner;
  final Animation<double> gather;

  @override
  State<_TrickCard> createState() => _TrickCardState();
}

class _TrickCardState extends State<_TrickCard> with SingleTickerProviderStateMixin {
  late final AnimationController _flight;

  @override
  void initState() {
    super.initState();
    _flight = AnimationController(
      vsync: this,
      duration: LiveTrick.flight,
      value: widget.flies ? 0 : 1,
    );
    if (widget.flies) _flight.forward();
    widget.motion.cuts.addListener(_land);
  }

  @override
  void dispose() {
    widget.motion.cuts.removeListener(_land);
    _flight.dispose();
    super.dispose();
  }

  void _land() => _flight.value = 1;

  /// Where the card came from, as the card's own box measures.
  Offset? _start(RenderBox box) {
    final motion = widget.motion;
    if (!widget.fromHand) return TableMotion.centreOf(motion.seat(widget.play.seat), box);
    final place = motion.placeOf(widget.play.card);
    return place == null
        ? TableMotion.centreOf(motion.hand, box)
        : TableMotion.pointOf(motion.hand, place.centre, box);
  }

  CardPose _pose(RenderBox box) {
    final centre = box.size.center(Offset.zero);
    var pose = CardPose.rest;
    final flown = _flight.value;
    if (flown < 1) {
      final left = 1 - settleCurve.transform(flown);
      final start = _start(box);
      // Out of the hand it keeps the tilt it had there; from a seat it spins in.
      final angle =
          widget.fromHand
              ? (widget.motion.placeOf(widget.play.card)?.angle ?? 0) - widget.tilt
              : widget.tilt * 4;
      final size = widget.fromHand ? 1 : lerpDouble(0.6, 1, flightCurve.transform(flown))!;
      pose = CardPose(
        shift: start == null ? Offset.zero : (start - centre) * left,
        angle: angle * left,
        scale: size + 0.12 * math.sin(math.pi * flown),
      );
    }
    final shaken = widget.motion.trumpCut?.shaken(widget.play.card, widget.motion.flash.value);
    if (shaken != null && !shaken.isRest) {
      pose = CardPose(
        shift: pose.shift + shaken.shift,
        angle: pose.angle + shaken.angle,
        scale: pose.scale,
      );
    }
    final winner = widget.winner;
    final gone = widget.gather.value;
    if (winner == null || gone <= 0) return pose;
    final to =
        TableMotion.centreOf(widget.motion.seat(winner), box) ??
        TableMotion.centreOf(widget.motion.hand, box);
    return CardPose(
      shift: Offset.lerp(pose.shift, to == null ? Offset.zero : to - centre, gone)!,
      angle: lerpDouble(pose.angle, -widget.tilt, gone)!,
      scale: lerpDouble(pose.scale, 0.35, gone)!,
      opacity: math.min(1, (1 - gone) / 0.3),
    );
  }

  @override
  Widget build(BuildContext context) => MovingCard(
    motion: Listenable.merge([
      _flight,
      widget.motion.flash,
      if (widget.winner != null) widget.gather,
    ]),
    pose: _pose,
    child: PlayingCardView(card: widget.play.card, width: tableCardWidth),
  );
}
