import 'dart:async';

import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/match/data/match_api.dart';
import 'package:lamma/features/match/domain/match_models.dart';

import '../core/realtime/fake_realtime_socket.dart';

/// The `/match` side of the fake server: matches tests set up, the views and events they play to
/// the app, and the moves the app sent. Moves get no answer unless a test sends one, like a server
/// that is thinking.
class FakeMatchServer {
  /// Who plays each match.
  final players = <String, List<MatchPlayer>>{};

  /// The latest view of each match, sent again after every `match:join`.
  final views = <String, Map<String, Object?>>{};

  /// Every request the app made on the `/match` socket (`match:join`), in order.
  final joins = <String>[];

  /// When set, the next `match:join` is refused with this code.
  String? refuseJoin;

  /// Connects the app's `/match` socket by itself once it opens.
  bool autoConnect = true;

  FakeRealtimeSocket? socket;

  late final api = _FakeMatchApi(this);

  /// Sets up [matchId] with its players and first view.
  void open(String matchId, List<MatchPlayer> seats, Map<String, Object?> view) {
    players[matchId] = seats;
    views[matchId] = view;
  }

  /// Called for each `/match` socket the app opens.
  void attach(FakeRealtimeSocket socket) {
    this.socket = socket;
    socket.onRequest = (event, data) {
      final matchId = (data! as Map)['matchId'] as String;
      joins.add(matchId);
      final refusal = refuseJoin;
      refuseJoin = null;
      final view = views[matchId];
      if (refusal != null || view == null) {
        return {
          'ok': false,
          'error': {'code': refusal ?? 'MATCH_NOT_FOUND', 'message': 'No such match'},
        };
      }
      scheduleMicrotask(() => socket.serverSends('match:view', views[matchId]));
      return {'ok': true, 'seat': view['seat']};
    };
    if (autoConnect) {
      scheduleMicrotask(() {
        if (!socket.disposed && identical(this.socket, socket)) socket.serverConnect();
      });
    }
  }

  /// The moves the app sent (`match:action` payloads), in order.
  List<Map<String, Object?>> get moves => [
    for (final (event, data) in socket?.emitted ?? const <(String, Object?)>[])
      if (event == 'match:action') (data! as Map).cast<String, Object?>(),
  ];

  /// Plays a new view of a match to the app (and keeps it as the latest).
  void sendView(Map<String, Object?> view) {
    views[view['matchId']! as String] = view;
    socket?.serverSends('match:view', view);
  }

  /// Plays a table event (`match:event`) to the app.
  void sendEvent(String matchId, int version, Map<String, Object?> event) =>
      socket?.serverSends('match:event', {'matchId': matchId, 'version': version, 'event': event});

  /// Refuses the app's move [clientSeq] (`match:error`).
  void refuse(int clientSeq, {String code = 'ILLEGAL_ACTION'}) => socket?.serverSends(
    'match:error',
    {'clientSeq': clientSeq, 'code': code, 'reason': 'NOT_YOUR_TURN', 'message': 'Refused'},
  );
}

class _FakeMatchApi implements MatchApi {
  _FakeMatchApi(this._server);

  final FakeMatchServer _server;

  @override
  Future<List<MatchPlayer>> players(String matchId) async {
    final players = _server.players[matchId];
    if (players == null) throw const AppFailure(code: AppErrorCode.notFound);
    return players;
  }
}
