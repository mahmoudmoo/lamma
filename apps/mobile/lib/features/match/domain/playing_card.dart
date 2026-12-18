import 'package:flutter/foundation.dart';

/// Suits in deck-id order (GAME_RULES §2: ♣ 0, ♦ 1, ♥ 2, ♠ 3).
enum Suit {
  clubs('♣'),
  diamonds('♦'),
  hearts('♥'),
  spades('♠');

  const Suit(this.symbol);

  /// The suit's sign. Shown with U+FE0E so phones draw it as text, not as an emoji.
  final String symbol;

  String get glyph => '$symbol\uFE0E';

  bool get isRed => this == diamonds || this == hearts;
}

/// The round's trump (GAME_RULES §1): a suit, or Sans (no trump). Order is the call order, low to
/// high: ♣ < ♦ < ♥ < ♠ < Sans.
enum Trump {
  clubs('clubs', Suit.clubs),
  diamonds('diamonds', Suit.diamonds),
  hearts('hearts', Suit.hearts),
  spades('spades', Suit.spades),
  sans('sans', null);

  const Trump(this.wire, this.suit);

  final String wire;

  /// Null for Sans.
  final Suit? suit;

  static Trump parse(String value) => values.firstWhere(
    (trump) => trump.wire == value,
    orElse: () => throw FormatException('Unknown trump: $value'),
  );
}

/// One card by its id 0–51: `suitIndex × 13 + (rank − 2)` (GAME_RULES §2).
@immutable
class PlayingCard implements Comparable<PlayingCard> {
  const PlayingCard(this.id) : assert(id >= 0 && id < 52, 'A card id is 0–51');

  factory PlayingCard.fromJson(Object? json) {
    final id = json! as int;
    if (id < 0 || id > 51) throw FormatException('Not a card: $id');
    return PlayingCard(id);
  }

  final int id;

  Suit get suit => Suit.values[id ~/ 13];

  /// 2 … 14 (J 11, Q 12, K 13, A 14).
  int get rank => id % 13 + 2;

  /// A, K, Q, J, 10 … 2: the same in both languages, as on real cards.
  String get rankLabel => switch (rank) {
    14 => 'A',
    13 => 'K',
    12 => 'Q',
    11 => 'J',
    final n => '$n',
  };

  /// Hand order: by suit (♠ ♥ ♣ ♦, alternating colours), then high to low.
  int get _sortKey => const [2, 3, 1, 0][suit.index] * 100 - rank;

  @override
  int compareTo(PlayingCard other) => _sortKey.compareTo(other._sortKey);

  @override
  bool operator ==(Object other) => other is PlayingCard && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => '$rankLabel${suit.symbol}';
}
