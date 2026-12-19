import 'package:dio/dio.dart';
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
  Future<DefaultRules> myDefault() async {
    _server._maybeFail();
    final rules = _server.defaults[_server.me()];
    return (rules: rules ?? RoomRules.standard, custom: rules != null);
  }

  @override
  Future<DefaultRules> saveDefault(RoomRules rules) async {
    _server._maybeFail();
    _server.defaults[_server.me()] = rules;
    return (rules: rules, custom: true);
  }

  @override
  Future<DefaultRules> resetDefault() async {
    _server._maybeFail();
    _server.defaults.remove(_server.me());
    return (rules: RoomRules.standard, custom: false);
  }
}
