import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/presentation/live/motion/table_motion.dart';

/// "+1" over the picture of the seat a trick just went to, clear of its score. Only for the eyes:
/// the seat's own count of tricks says the same.
class TrickWonMark extends StatefulWidget {
  const TrickWonMark({required this.motion, required this.seat, super.key});

  final TableMotion motion;
  final int seat;

  static const pop = Duration(milliseconds: 280);
  static const stay = Duration(milliseconds: 620);
  static const fade = Duration(milliseconds: 200);

  @override
  State<TrickWonMark> createState() => _TrickWonMarkState();
}

class _TrickWonMarkState extends State<TrickWonMark> with SingleTickerProviderStateMixin {
  static final Duration _total = TrickWonMark.pop + TrickWonMark.stay + TrickWonMark.fade;
  static final double _popped = TrickWonMark.pop.inMicroseconds / _total.inMicroseconds;
  static final double _fading = 1 - TrickWonMark.fade.inMicroseconds / _total.inMicroseconds;

  late final _time = AnimationController(
    vsync: this,
    duration: _total,
    value: 1,
    // Time to read it, reduced motion or not.
    animationBehavior: AnimationBehavior.preserve,
  );
  late final Animation<double> _scale = TweenSequence([
    TweenSequenceItem(tween: Tween<double>(begin: 0.4, end: 1.2), weight: 60),
    TweenSequenceItem(tween: Tween<double>(begin: 1.2, end: 1), weight: 40),
  ]).animate(CurvedAnimation(parent: _time, curve: Interval(0, _popped)));
  late final Animation<double> _opacity = Tween<double>(
    begin: 1,
    end: 0,
  ).animate(CurvedAnimation(parent: _time, curve: Interval(_fading, 1)));

  @override
  void initState() {
    super.initState();
    widget.motion.won.addListener(_show);
  }

  @override
  void dispose() {
    widget.motion.won.removeListener(_show);
    _time.dispose();
    super.dispose();
  }

  void _show() {
    final won = widget.motion.won.value;
    if (won?.seat == widget.seat) {
      _time.forward(from: 0);
    } else if (won == null) {
      _time.value = 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final mark = Container(
      key: ValueKey('trick-won-${widget.seat}'),
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: TableLookScope.of(context).accent,
        boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: const Text(
        '+1',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          fontSize: 16,
          height: 1,
          fontWeight: FontWeight.w700,
          color: LammaColors.ink,
        ),
      ),
    );
    final still = MediaQuery.disableAnimationsOf(context);
    return IgnorePointer(
      child: ExcludeSemantics(
        child: AnimatedBuilder(
          animation: _time,
          builder:
              (context, child) =>
                  _time.value >= 1
                      ? const SizedBox.shrink()
                      : still
                      ? child!
                      : Opacity(
                        opacity: _opacity.value,
                        child: Transform.scale(scale: _scale.value, child: child),
                      ),
          child: mark,
        ),
      ),
    );
  }
}
