import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// The player's default house rules (LAM-68). A room's own rules change over the lobby socket.
class RulesApi {
  RulesApi(this._client);

  final ApiClient _client;

  /// The rules the player's new rooms of [game] start with. Estimation is named by saying nothing,
  /// as before there was a second game.
  Future<DefaultRules> myDefault([GameType game = GameType.estimation]) => _client.get(
    '/me/default-rules',
    query: game == GameType.estimation ? null : {'gameType': game.wire},
    decode: (json) => _decode(game, json),
  );

  /// Saves [rules] as the player's default for their game.
  Future<DefaultRules> saveDefault(GameRules rules) => _client.put(
    '/me/default-rules',
    body: {
      if (rules.gameType != GameType.estimation) 'gameType': rules.gameType.wire,
      'ruleConfig': rules.toJson(),
    },
    decode: (json) => _decode(rules.gameType, json),
  );

  /// Goes back to the standard rules of [game].
  Future<DefaultRules> resetDefault([GameType game = GameType.estimation]) async {
    final query = game == GameType.estimation ? '' : '?gameType=${game.wire}';
    await _client.delete('/me/default-rules$query');
    return (rules: GameRules.standardFor(game), custom: false);
  }

  static DefaultRules _decode(GameType game, Object? json) {
    final map = json! as Map<String, dynamic>;
    return (rules: GameRules.fromJson(game, map['ruleConfig']), custom: map['custom'] as bool);
  }
}

final rulesApiProvider = Provider<RulesApi>((ref) => RulesApi(ref.watch(apiClientProvider)));
