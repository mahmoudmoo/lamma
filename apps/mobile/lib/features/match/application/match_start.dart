import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Remembers the match that started while the player waited in its room (`match:starting`), until
/// its table opens: that table shows the first deal being dealt, and one opened later does not.
class MatchStart {
  /// The match that starts now, its table about to open.
  String? starting;

  /// Whether [matchId] is that match. True only once: opening its table again is a rejoin.
  bool take(String matchId) {
    if (starting != matchId) return false;
    starting = null;
    return true;
  }
}

final Provider<MatchStart> matchStartProvider = Provider<MatchStart>((ref) => MatchStart());
