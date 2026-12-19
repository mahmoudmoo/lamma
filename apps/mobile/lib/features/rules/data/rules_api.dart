import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// The player's default house rules (LAM-68). A room's own rules change over the lobby socket.
class RulesApi {
  RulesApi(this._client);

  final ApiClient _client;

  /// The rules the player's new rooms start with.
  Future<DefaultRules> myDefault() => _client.get('/me/default-rules', decode: _decode);

  /// Saves [rules] as the player's default.
  Future<DefaultRules> saveDefault(RoomRules rules) =>
      _client.put('/me/default-rules', body: {'ruleConfig': rules.toJson()}, decode: _decode);

  /// Goes back to the standard rules.
  Future<DefaultRules> resetDefault() async {
    await _client.delete('/me/default-rules');
    return (rules: RoomRules.standard, custom: false);
  }

  static DefaultRules _decode(Object? json) {
    final map = json! as Map<String, dynamic>;
    return (rules: RoomRules.fromJson(map['ruleConfig']), custom: map['custom'] as bool);
  }
}

final rulesApiProvider = Provider<RulesApi>((ref) => RulesApi(ref.watch(apiClientProvider)));
