import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/match/domain/match_models.dart';

/// Who plays a match, from `GET /matches/:id` (open to the match's players while it runs too).
class MatchApi {
  MatchApi(this._client);

  final ApiClient _client;

  /// The four seats of [matchId], in seat order. 404 for anyone who does not play it.
  Future<List<MatchPlayer>> players(String matchId) => _client.get(
    '/matches/${Uri.encodeComponent(matchId)}',
    decode: (json) {
      final map = json! as Map<String, dynamic>;
      final players = [
        for (final player in map['players'] as List<Object?>) MatchPlayer.fromJson(player),
      ]..sort((a, b) => a.seat.compareTo(b.seat));
      return players;
    },
  );
}

final matchApiProvider = Provider<MatchApi>((ref) => MatchApi(ref.watch(apiClientProvider)));
