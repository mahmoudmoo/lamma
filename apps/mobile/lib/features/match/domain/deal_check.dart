import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:lamma/features/match/domain/match_models.dart';

/// GAME_RULES §2.4 — recomputes a revealed deal's commitment: sha256 of the 52 card ids (one byte
/// each, deck order) followed by the 32 salt bytes. True when it matches the commitment published
/// before anyone called, and the deck holds 52 distinct cards.
bool verifyDeal(DeckReveal reveal, {String? publishedCommitment}) {
  final deck = reveal.deckOrder;
  if (deck.length != 52 || deck.toSet().length != 52 || deck.any((id) => id < 0 || id > 51)) {
    return false;
  }
  final salt = _hexBytes(reveal.salt);
  if (salt == null || salt.length != 32) return false;
  final digest = sha256.convert(Uint8List.fromList([...deck, ...salt])).toString();
  return digest == (publishedCommitment ?? reveal.commitment);
}

List<int>? _hexBytes(String hex) {
  if (hex.length.isOdd || !RegExp(r'^[0-9a-f]*$').hasMatch(hex)) return null;
  return [for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)];
}
