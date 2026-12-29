import 'package:flutter/widgets.dart';

/// A total that counts up (or down) to [value] when it changes: first the round's points are read
/// beside it, then the number moves. The first value shows at once, so opening the table or coming
/// back to it never counts; with reduced motion nothing does.
class ScoreCount extends StatefulWidget {
  const ScoreCount({required this.value, required this.builder, super.key});

  final int value;
  final Widget Function(BuildContext context, int shown) builder;

  /// How long the round's points show before the total moves.
  static const wait = Duration(milliseconds: 700);
  static const count = Duration(milliseconds: 300);

  @override
  State<ScoreCount> createState() => _ScoreCountState();
}

class _ScoreCountState extends State<ScoreCount> with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: ScoreCount.wait + ScoreCount.count,
    value: 1,
  );
  late final _progress = CurvedAnimation(
    parent: _time,
    curve: Interval(
      ScoreCount.wait.inMilliseconds / (ScoreCount.wait + ScoreCount.count).inMilliseconds,
      1,
      curve: Curves.easeOut,
    ),
  );
  late int _from = widget.value;

  int _shown(int to) => (_from + (to - _from) * _progress.value).round();

  @override
  void didUpdateWidget(ScoreCount old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    _from = _shown(old.value);
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
    } else {
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _progress,
    builder: (context, _) => widget.builder(context, _shown(widget.value)),
  );
}
