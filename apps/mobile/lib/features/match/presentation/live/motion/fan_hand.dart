import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/live/motion/card_back_image.dart';
import 'package:lamma/features/match/presentation/live/motion/moving_card.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';

/// The player's hand: a row across the whole bottom that closes smoothly when a card leaves it,
/// and that fills from the middle of the table when the cards are dealt. The cards
/// that may be played are raised, a tap picks one, and a second tap or a swipe up plays it.
class FanHand extends StatefulWidget {
  const FanHand({
    required this.motion,
    required this.hand,
    required this.playable,
    required this.pending,
    required this.onPlay,
    this.low = false,
    super.key,
  });

  /// The same for any number of cards, so the table above never moves.
  static const double height = 130;

  /// Held sideways the cards are bigger still and run off the bottom of the screen, their corners
  /// in full view, and the hand keeps less room above them for a raised one, so the cards played to
  /// the table keep their size (Dec 30, Dec 31).
  static const double lowHeight = 104;

  /// The width of a card in a hand held sideways: a size bigger again on Jan 1 (LAM-93).
  static const double lowCardWidth = 86;

  /// The width of a card in a hand that is [low] or not.
  static double cardWidthOf({required bool low}) => low ? lowCardWidth : cardWidth;

  /// The height of a hand that is [low] or not.
  static double heightOf({required bool low}) => low ? lowHeight : height;

  /// The cards in the hand are a size bigger than on the table, to read and tap easily (Dec 30).
  static const double cardWidth = 64;

  /// Closing the gap a card left, and raising or lowering a card.
  static const close = Duration(milliseconds: 220);

  final TableMotion motion;
  final List<PlayingCard> hand;

  /// Null outside the player's turn to play: nothing raised, nothing dimmed.
  final Set<PlayingCard>? playable;
  final PlayingCard? pending;
  final ValueChanged<PlayingCard> onPlay;

  /// A phone held sideways: see [lowHeight].
  final bool low;

  @override
  State<FanHand> createState() => _FanHandState();
}

class _FanHandState extends State<FanHand> {
  double get _cardWidth => FanHand.cardWidthOf(low: widget.low);
  double get _cardHeight => _cardWidth * PlayingCardView.aspect;

  /// Of every card, before it is raised: a raised card may reach a little over the hand's top.
  double get _top => widget.low ? 16.0 : 32.0;

  /// Space left at each end of the row, and between two cards that fit side by side.
  static const _margin = 8.0;
  static const _gap = 4.0;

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

  /// Where card [index] of the hand is, in a hand [room] wide: one straight row across the whole
  /// bottom of the screen (Dec 30), side by side with a small gap when they fit, overlapping just
  /// enough to fit when they don't. Never tilted, so every card's corner shows in full.
  HandPlace _place(int index, double room) {
    final count = widget.hand.length;
    final fromMiddle = index - (count - 1) / 2;
    final top = _top - _lift(widget.hand[index]) + _cardHeight / 2;
    if (count < 2) return (centre: Offset(room / 2, top), angle: 0);
    final width = room - 2 * _margin;
    final step = math.min(_cardWidth + _gap, (width - _cardWidth) / (count - 1));
    return (centre: Offset(room / 2 + fromMiddle * step, top), angle: 0);
  }

  @override
  Widget build(BuildContext context) {
    final playable = widget.playable;
    final time = MediaQuery.disableAnimationsOf(context) ? Duration.zero : FanHand.close;
    return SizedBox(
      // A size of its own, so cards on the move lay out and repaint nothing around them.
      width: double.infinity,
      height: FanHand.heightOf(low: widget.low),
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
                      left: places[i].centre.dx - _cardWidth / 2,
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
                                width: _cardWidth,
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
