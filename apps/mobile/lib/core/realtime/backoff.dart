import 'dart:math';

import 'package:flutter/foundation.dart';

/// Reconnect delays: exponential growth with a cap and "equal jitter".
///
/// Why jitter: when the API restarts, every player at every table drops at the same instant.
/// Without randomness they would all reconnect in lock-step waves and hammer the fresh instance;
/// half of each delay is random, which spreads them out while keeping a guaranteed minimum wait.
@immutable
class Backoff {
  const Backoff({
    this.initial = const Duration(milliseconds: 500),
    this.max = const Duration(seconds: 30),
    this.factor = 2,
  });

  /// Delay before the first retry (before jitter).
  final Duration initial;

  /// Upper bound for any delay.
  final Duration max;

  /// Growth per failed attempt.
  final double factor;

  /// The delay before retry number [attempt] (0-based), using [random] for the jitter.
  Duration delayFor(int attempt, Random random) {
    final exponential = initial.inMilliseconds * pow(factor, attempt);
    final capped = min(exponential, max.inMilliseconds.toDouble());
    final half = capped / 2;
    return Duration(milliseconds: (half + random.nextDouble() * half).round());
  }
}
