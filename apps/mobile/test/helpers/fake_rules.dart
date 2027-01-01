import 'package:dio/dio.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/rules/data/rules_api.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// Players' default house rules (LAM-68), in memory. [me] names who the requests act as.
class FakeRulesServer {
  FakeRulesServer({required this.me});

  final String Function() me;

  /// Each player's own default; missing: the standard rules.
  final defaults = <String, RoomRules>{};

  /// The same for Tarneeb: each game keeps its own.
  final tarneebDefaults = <String, TarneebRules>{};
  final trixDefaults = <String, TrixRules>{};

  /// The saved defaults of [game].
  Map<String, GameRules> defaultsOf(GameType game) => switch (game) {
    GameType.estimation => defaults,
    GameType.tarneeb => tarneebDefaults,
    GameType.trix => trixDefaults,
  };

  /// The next request fails with this, then it is cleared.
  AppFailure? failNext;

  late final api = _FakeRulesApi(this);

  void _maybeFail() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure;
    }
  }
}

class _FakeRulesApi extends RulesApi {
  _FakeRulesApi(this._server) : super(ApiClient(Dio()));

  final FakeRulesServer _server;

  @override
  Future<DefaultRules> myDefault([GameType game = GameType.estimation]) async {
    _server._maybeFail();
    final rules = switch (game) {
      GameType.estimation => _server.defaults[_server.me()],
      GameType.tarneeb => _server.tarneebDefaults[_server.me()],
      GameType.trix => _server.trixDefaults[_server.me()],
    };
    return (rules: rules ?? GameRules.standardFor(game), custom: rules != null);
  }

  @override
  Future<DefaultRules> saveDefault(GameRules rules) async {
    _server._maybeFail();
    switch (rules) {
      case RoomRules():
        _server.defaults[_server.me()] = rules;
      case TarneebRules():
        _server.tarneebDefaults[_server.me()] = rules;
      case TrixRules():
        _server.trixDefaults[_server.me()] = rules;
    }
    return (rules: rules, custom: true);
  }

  @override
  Future<DefaultRules> resetDefault([GameType game = GameType.estimation]) async {
    _server._maybeFail();
    _server.defaultsOf(game).remove(_server.me());
    return (rules: GameRules.standardFor(game), custom: false);
  }
}
