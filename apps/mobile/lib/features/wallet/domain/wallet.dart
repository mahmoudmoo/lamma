import 'package:flutter/foundation.dart';

/// A player's rating, coins and the table looks they own (Dec 31, `GET /me/wallet`).
@immutable
class Wallet {
  const Wallet({required this.rating, required this.coins, required this.looks});

  factory Wallet.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return Wallet(
      rating: map['rating'] as int,
      coins: map['coins'] as int,
      looks: {for (final id in map['looks'] as List<Object?>) id! as String},
    );
  }

  final int rating;
  final int coins;
  final Set<String> looks;

  /// Whether the player may use the look [id]: owned, or never for sale.
  bool owns(String id) => looks.contains(id) || lookPrice(id) == null;
}

/// What the shop asks for a table look, as the server's `LOOK_PRICES`; null: free.
int? lookPrice(String id) => switch (id) {
  'coffee-shop' || 'ramadan-night' || 'khayameya' || 'blue-zellige' || 'nile-night' => 50,
  'royal-palace' || 'neon' || 'football-stadium' || 'space' => 100,
  _ => null,
};

/// What a place in a finished Estimation match earns, as the server's `placeReward`: the rating
/// gained or lost and the coins earned.
({int rating, int coins}) placeReward(int place) => switch (place) {
  1 => (rating: 3, coins: 10),
  2 => (rating: 1, coins: 2),
  3 => (rating: -1, coins: 0),
  4 => (rating: -3, coins: 0),
  _ => (rating: 0, coins: 0),
};
