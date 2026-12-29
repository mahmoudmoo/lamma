import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lamma/features/match/presentation/live/motion/paper_fall.dart';

/// How the end of a match is timed. Each movement takes at most 300 ms, except the paper.
abstract final class MatchEndTimes {
  static const title = Duration(milliseconds: 300);

  /// The totals before the last round are read first, then they count.
  static const countFrom = Duration(milliseconds: 400);
  static const count = Duration(milliseconds: 300);
  static const paperFrom = Duration(milliseconds: 100);
  static const paper = Duration(milliseconds: 2000);

  static Duration total({required bool won}) => won ? paperFrom + paper : countFrom + count;
}

/// The end of a match the player was there to see (LAM-83): the title pops, the totals count to
/// their final value and, for a winner, coloured paper falls.
///
/// The results are all there from the first frame, and this only decorates them: the paper falls
/// behind them, and nothing here takes a tap. Without [play] (a finished match opened later, the
/// old look) and with reduced motion, they are simply shown.
class MatchEnd extends StatefulWidget {
  const MatchEnd({required this.play, required this.won, required this.child, super.key});

  /// Turning it off ends what is still moving.
  final bool play;
  final bool won;
  final Widget child;

  @override
  State<MatchEnd> createState() => _MatchEndState();
}

class _MatchEndState extends State<MatchEnd> with SingleTickerProviderStateMixin {
  late final bool _plays = widget.play;
  late final AnimationController _time;
  late final MatchEndMotion _scope;

  /// A hidden app draws nothing: what was moving when it went away is over when it is back.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _finish);
    _time = AnimationController(vsync: this, duration: MatchEndTimes.total(won: widget.won));
    _scope = MatchEndMotion._(_time);
    if (_plays) _time.forward();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) _finish();
  }

  @override
  void didUpdateWidget(MatchEnd old) {
    super.didUpdateWidget(old);
    if (!widget.play) _finish();
  }

  void _finish() {
    if (_time.value < 1) _time.value = 1;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _scope._dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_plays) return widget.child;
    return _MatchEndScope(
      motion: _scope,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.won) PaperFall(motion: _scope),
          // The falling paper does not draw the results again.
          RepaintBoundary(child: widget.child),
        ],
      ),
    );
  }
}

/// What the parts of the results share while the end of a match is played.
class MatchEndMotion {
  MatchEndMotion._(this._time) {
    _time.addListener(_step);
  }

  final AnimationController _time;

  /// 0 to 1 over [MatchEndTimes.total]; 1 at rest.
  Animation<double> get time => _time;

  final _titlePart = ValueNotifier<double>(0);
  final _countPart = ValueNotifier<double>(0);

  /// How far the title's pop is. It is silent once that is over, so nothing of the results is built,
  /// laid out or painted again while the paper still falls; so is [countPart].
  ValueListenable<double> get titlePart => _titlePart;
  ValueListenable<double> get countPart => _countPart;

  void _step() {
    _titlePart.value = part(Duration.zero, MatchEndTimes.title);
    _countPart.value = part(MatchEndTimes.countFrom, MatchEndTimes.count);
  }

  void _dispose() {
    _time.dispose();
    _titlePart.dispose();
    _countPart.dispose();
  }

  /// On the title: the paper bursts from behind it.
  final GlobalKey title = GlobalKey(debugLabel: 'title');

  /// What stands straight on the table and has to stay readable: no paper is drawn there.
  final Set<BuildContext> clear = {};

  /// How far the movement of [length] that starts at [from] is.
  double part(Duration from, Duration length) =>
      _time.value >= 1
          ? 1
          : ((_time.duration!.inMicroseconds * _time.value - from.inMicroseconds) /
                  length.inMicroseconds)
              .clamp(0, 1);

  static MatchEndMotion? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_MatchEndScope>()?.motion;
}

class _MatchEndScope extends InheritedWidget {
  const _MatchEndScope({required this.motion, required super.child});

  final MatchEndMotion motion;

  @override
  bool updateShouldNotify(_MatchEndScope old) => old.motion != motion;
}

/// Pops the results' title in, a little past its size and back.
class TitlePop extends StatelessWidget {
  const TitlePop({required this.child, super.key});

  final Widget child;

  static final Animatable<double> _scale = TweenSequence([
    TweenSequenceItem(
      tween: Tween<double>(begin: 0.3, end: 1.12).chain(CurveTween(curve: Curves.easeOutCubic)),
      weight: 65,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: 1.12, end: 1).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 35,
    ),
  ]);

  @override
  Widget build(BuildContext context) {
    final motion = MatchEndMotion.maybeOf(context);
    if (motion == null) return child;
    return ValueListenableBuilder(
      key: motion.title,
      valueListenable: motion.titlePart,
      builder:
          (context, part, child) => Opacity(
            opacity: (part * 3).clamp(0, 1),
            // A screen reader hears it from the first frame.
            alwaysIncludeSemantics: true,
            child: Transform.scale(scale: _scale.transform(part), child: child),
          ),
      child: child,
    );
  }
}

/// A final total: it counts from what it was before the last round when the end of the match is
/// played, and simply shows otherwise.
class FinalScore extends StatelessWidget {
  const FinalScore({required this.before, required this.total, required this.builder, super.key});

  final int before;
  final int total;

  /// Draws [total] while it shows `shown`; a screen reader should hear the total itself.
  final Widget Function(BuildContext context, int shown) builder;

  @override
  Widget build(BuildContext context) {
    final motion = MatchEndMotion.maybeOf(context);
    if (motion == null) return builder(context, total);
    return ValueListenableBuilder(
      valueListenable: motion.countPart,
      builder: (context, part, _) {
        final left = 1 - Curves.easeOut.transform(part);
        return builder(context, total - ((total - before) * left).round());
      },
    );
  }
}

/// Keeps the falling paper away from [child].
class PaperClear extends StatefulWidget {
  const PaperClear({required this.child, super.key});

  final Widget child;

  @override
  State<PaperClear> createState() => _PaperClearState();
}

class _PaperClearState extends State<PaperClear> {
  MatchEndMotion? _motion;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _motion = MatchEndMotion.maybeOf(context)?..clear.add(context);
  }

  @override
  void dispose() {
    _motion?.clear.remove(context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
