import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// How a card is drawn away from its place: moved by [shift], tilted and resized around its centre.
@immutable
class CardPose {
  const CardPose({
    this.shift = Offset.zero,
    this.angle = 0,
    this.scale = 1,
    this.width = 1,
    this.opacity = 1,
  });

  /// In its place.
  static const rest = CardPose();

  final Offset shift;
  final double angle;
  final double scale;

  /// Of its own width: a card turning over gets narrow and wide again.
  final double width;
  final double opacity;

  bool get isRest => shift == Offset.zero && angle == 0 && scale == 1 && width == 1 && opacity == 1;

  Matrix4 matrix(Size size) {
    final centre = size.center(Offset.zero);
    return Matrix4.translationValues(centre.dx + shift.dx, centre.dy + shift.dy, 0)
      ..rotateZ(angle)
      ..scale(scale * width, scale)
      ..translate(-centre.dx, -centre.dy);
  }
}

/// Reads where a card is drawn now; [card] is the card's own box, to measure other places from.
typedef CardPoseReader = CardPose Function(RenderBox card);

/// Draws [child] in its current [pose], while it stays in its place for everything else: layout,
/// taps and screen readers. A tap during a movement therefore lands on the card that belongs there.
///
/// A step of the movement only repaints: nothing is built or laid out, and the card itself is a
/// picture of its own that is moved, not drawn again.
class MovingCard extends StatelessWidget {
  const MovingCard({required this.motion, required this.pose, required this.child, super.key});

  /// Ticks while the card moves.
  final Listenable motion;
  final CardPoseReader pose;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      _MovingCard(motion: motion, pose: pose, child: RepaintBoundary(child: child));
}

class _MovingCard extends SingleChildRenderObjectWidget {
  const _MovingCard({required this.motion, required this.pose, required super.child});

  final Listenable motion;
  final CardPoseReader pose;

  @override
  RenderMovingCard createRenderObject(BuildContext context) =>
      RenderMovingCard(motion: motion, reader: pose);

  @override
  void updateRenderObject(BuildContext context, RenderMovingCard renderObject) =>
      renderObject
        ..motion = motion
        ..reader = pose;
}

/// Paints its child in a [CardPose]. Hit tests and `localToGlobal` see the child's own place on
/// purpose (see [MovingCard]).
class RenderMovingCard extends RenderProxyBox {
  RenderMovingCard({required Listenable motion, required CardPoseReader reader})
    : _motion = motion,
      _reader = reader;

  Listenable get motion => _motion;
  Listenable _motion;
  set motion(Listenable value) {
    if (value == _motion) return;
    if (attached) {
      _motion.removeListener(markNeedsPaint);
      value.addListener(markNeedsPaint);
    }
    _motion = value;
    markNeedsPaint();
  }

  CardPoseReader get reader => _reader;
  CardPoseReader _reader;
  set reader(CardPoseReader value) {
    if (value == _reader) return;
    _reader = value;
    markNeedsPaint();
  }

  /// How the card is drawn now.
  CardPose get pose => _reader(this);

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _motion.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _motion.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void paint(PaintingContext context, Offset offset) {
    final pose = this.pose;
    if (pose.isRest) return super.paint(context, offset);
    if (pose.opacity <= 0) return;
    void moved(PaintingContext context, Offset offset) =>
        context.pushTransform(needsCompositing, offset, pose.matrix(size), super.paint);
    if (pose.opacity >= 1) return moved(context, offset);
    context.pushOpacity(offset, (pose.opacity * 255).round(), moved);
  }
}
