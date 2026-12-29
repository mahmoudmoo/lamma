import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/card_back_image.dart';
import 'package:lamma/features/match/presentation/live/motion/moving_card.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// The player's hand in the new look: a light fan that closes smoothly when a card leaves it, and
/// that fills from the middle of the table when the cards are dealt. It plays like `HandView`: the
/// cards that may be played are raised, a tap picks one, and a second tap or a swipe up plays it.
class FanHand extends StatefulWidget {
  const FanHand({
    required this.motion,
    required this.hand,
    required this.playable,
    required this.pending,
    required this.onPlay,
    super.key,
  });

  /// The same for any number of cards, so the table above never moves.
  static const double height = 112;

  /// Closing the gap a card left, and raising or lowering a card.
  static const close = Duration(milliseconds: 220);

  final TableMotion motion;
  final List<PlayingCard> hand;

  /// Null outside the player's turn to play: nothing raised, nothing dimmed.
  final Set<PlayingCard>? playable;
  final PlayingCard? pending;
  final ValueChanged<PlayingCard> onPlay;

  @override
  State<FanHand> createState() => _FanHandState();
}

class _FanHandState extends State<FanHand> {
  static const double _cardHeight = tableCardWidth * PlayingCardView.aspect;

  /// Of the outermost cards, before they are raised.
  static const _top = 32.0;

  PlayingCard? _selected;

  @override
  void didUpdateWidget(FanHand old) {
    super.didUpdateWidget(old);
    if (!(widget.playable?.contains(_selected) ?? false)) _selected = null;
  }

  bool _canPlay(PlayingCard card) =>
      (widget.playable?.contains(card) ?? false) && widget.pending == null;

  void _tap(PlayingCard card) {
    if (!_canPlay(card)) return;
    if (_selected == card) {
      widget.onPlay(card);
    } else {
      setState(() => _selected = card);
    }
  }

  void _swipe(PlayingCard card, DragEndDetails details) {
    if (_canPlay(card) && (details.primaryVelocity ?? 0) < -200) widget.onPlay(card);
  }

  double _lift(PlayingCard card) {
    if (card == _selected || card == widget.pending) return 24;
    return widget.playable?.contains(card) ?? false ? 14 : 0;
  }

  /// Where card [index] of the hand is, in a hand [room] wide: on a wide circle, the middle card
  /// highest, never tilted more than 9 degrees.
  HandPlace _place(int index, double room) {
    final count = widget.hand.length;
    final fromMiddle = index - (count - 1) / 2;
    if (count < 2) {
      return (
        centre: Offset(room / 2, _top - _lift(widget.hand[index]) + _cardHeight / 2),
        angle: 0,
      );
    }
    final width = math.min(room - 16, 420);
    final step = math.min(tableCardWidth * 0.72, (width - tableCardWidth) / (count - 1));
    final turn = math.min(3, 18 / (count - 1)) * math.pi / 180;
    final angle = fromMiddle * turn;
    final edge = (count - 1) / 2 * turn;
    final radius = step / math.sin(turn);
    final top = _top - radius * (math.cos(angle) - math.cos(edge)) - _lift(widget.hand[index]);
    return (centre: Offset(room / 2 + fromMiddle * step, top + _cardHeight / 2), angle: angle);
  }

  @override
  Widget build(BuildContext context) {
    final playable = widget.playable;
    final time = MediaQuery.disableAnimationsOf(context) ? Duration.zero : FanHand.close;
    return SizedBox(
      // A size of its own, so cards on the move lay out and repaint nothing around them.
      width: double.infinity,
      height: FanHand.height,
      child: RepaintBoundary(
        child: LayoutBuilder(
          builder: (context, box) {
            final places = [for (var i = 0; i < widget.hand.length; i++) _place(i, box.maxWidth)];
            for (final (i, card) in widget.hand.indexed) {
              widget.motion.placeInHand(card, places[i]);
            }
            return Directionality(
              textDirection: TextDirection.ltr,
              child: Stack(
                key: widget.motion.hand,
                clipBehavior: Clip.none,
                children: [
                  for (final (i, card) in widget.hand.indexed)
                    AnimatedPositioned(
                      key: ValueKey('hand-card-${card.id}'),
                      duration: time,
                      curve: Curves.easeOutCubic,
                      left: places[i].centre.dx - tableCardWidth / 2,
                      top: places[i].centre.dy - _cardHeight / 2,
                      child: AnimatedRotation(
                        duration: time,
                        curve: Curves.easeOutCubic,
                        turns: places[i].angle / (2 * math.pi),
                        child: MovingCard(
                          motion: widget.motion.deal,
                          pose: (box) => _dealt(box, i, places[i].angle),
                          child: GestureDetector(
                            onTap: () => _tap(card),
                            onVerticalDragEnd: (details) => _swipe(card, details),
                            child: _DealtCard(
                              motion: widget.motion,
                              index: i,
                              child: PlayingCardView(
                                card: card,
                                width: tableCardWidth,
                                dimmed: playable != null && !playable.contains(card),
                                selected: card == _selected || card == widget.pending,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Card [index] on its way from the middle of the table, then turning over in its place.
  CardPose _dealt(RenderBox card, int index, double angle) {
    final deal = widget.motion.deal.value;
    if (deal >= 1) return CardPose.rest;
    final flown = flightCurve.transform(DealTimes.flown(deal, index));
    final middle = TableMotion.centreOf(widget.motion.middle, card);
    return CardPose(
      shift: middle == null ? Offset.zero : (middle - card.size.center(Offset.zero)) * (1 - flown),
      angle: -angle * (1 - flown),
      width: math.cos(math.pi * DealTimes.turned(deal, index)).abs(),
    );
  }
}

/// A card of the player's hand, face down until it turns over in the deal. A screen reader hears
/// the card at once: only the picture waits.
class _DealtCard extends StatefulWidget {
  const _DealtCard({required this.motion, required this.index, required this.child});

  final TableMotion motion;
  final int index;
  final PlayingCardView child;

  @override
  State<_DealtCard> createState() => _DealtCardState();
}

class _DealtCardState extends State<_DealtCard> {
  late final Animation<double> _deal = widget.motion.deal;
  late bool _faceDown = _isFaceDown;

  bool get _isFaceDown => _deal.value < 1 && DealTimes.turned(_deal.value, widget.index) < 0.5;

  @override
  void initState() {
    super.initState();
    _deal.addListener(_check);
  }

  @override
  void didUpdateWidget(_DealtCard old) {
    super.didUpdateWidget(old);
    _faceDown = _isFaceDown;
  }

  @override
  void dispose() {
    _deal.removeListener(_check);
    super.dispose();
  }

  void _check() {
    if (_isFaceDown != _faceDown) setState(() => _faceDown = _isFaceDown);
  }

  @override
  Widget build(BuildContext context) {
    if (!_faceDown) return widget.child;
    final card = widget.child.card;
    return Semantics(
      label: '${card.rankLabel} ${card.suit.symbol}',
      child: FaceDownCard(key: const Key('hand-card-back'), backs: widget.motion.backs),
    );
  }
}
