import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/realtime/backoff.dart';

/// A [Random] whose `nextDouble` always returns [value].
class FixedRandom implements Random {
  FixedRandom(this.value);

  final double value;

  @override
  double nextDouble() => value;

  @override
  bool nextBool() => throw UnimplementedError();

  @override
  int nextInt(int max) => throw UnimplementedError();
}

void main() {
  const backoff = Backoff();

  test('grows exponentially from the initial delay (no jitter → half of each step)', () {
    final low = FixedRandom(0);
    expect(
      [for (var i = 0; i < 5; i++) backoff.delayFor(i, low).inMilliseconds],
      [250, 500, 1000, 2000, 4000],
    );
  });

  test('full jitter reaches the whole step', () {
    expect(backoff.delayFor(0, FixedRandom(1)), const Duration(milliseconds: 500));
    expect(backoff.delayFor(3, FixedRandom(0.5)), const Duration(milliseconds: 3000));
  });

  test('is capped at max, even for huge attempt numbers', () {
    expect(backoff.delayFor(20, FixedRandom(1)), const Duration(seconds: 30));
    expect(backoff.delayFor(1000, FixedRandom(0)), const Duration(seconds: 15));
  });

  test('jitter spreads clients out but never goes below half the step', () {
    final random = Random(42);
    final delays = {for (var i = 0; i < 50; i++) backoff.delayFor(4, random).inMilliseconds};
    expect(delays.length, greaterThan(10));
    expect(delays.every((d) => d >= 4000 && d <= 8000), isTrue);
  });

  test('custom settings', () {
    const custom = Backoff(initial: Duration(seconds: 1), max: Duration(seconds: 4), factor: 3);
    expect(custom.delayFor(1, FixedRandom(1)), const Duration(seconds: 3));
    expect(custom.delayFor(2, FixedRandom(1)), const Duration(seconds: 4));
  });
}
