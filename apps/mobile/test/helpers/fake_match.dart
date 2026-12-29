import 'dart:async';

import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/history/data/history_api.dart';
import 'package:lamma/features/history/domain/history_models.dart';
import 'package:lamma/features/match/domain/match_models.dart';

import '../core/realtime/fake_realtime_socket.dart';

/// The `/match` side of the fake server: matches tests set up, the views and events they play to
/// the app, and the moves the app sent. Moves get no answer unless a test sends one, like a server
/// that is thinking.
class FakeMatchServer {
  /// Who plays each match.
  final players = <String, List<MatchPlayer>>{};

  /// The room each match is played in (`room-1` unless a test says otherwise).
  final roomIds = <String, String>{};

  /// Finished matches, newest first, served by `GET /matches` [pageSize] at a time.
  final history = <MatchSummary>[];

  /// Rows per history page in tests (the app asks for [HistoryApi.pageSize]).
  int pageSize = 2;

  /// Matches round by round (`GET /matches/:id`); a match with none is built from [players].
  final details = <String, MatchDetail>{};

  /// When set, the next history or match request fails with this, then it is cleared.
  AppFailure? failNext;

  /// History pages the app asked for, by cursor (null for the first).
  final pagesAsked = <String?>[];

  /// The latest view of each match, sent again after every `match:join`.
  final views = <String, Map<String, Object?>>{};

  /// Every request the app made on the `/match` socket (`match:join`), in order.
  final joins = <String>[];

  /// When set, the next `match:join` is refused with this code.
  String? refuseJoin;

  /// Connects the app's `/match` socket by itself once it opens.
  bool autoConnect = true;

  FakeRealtimeSocket? socket;

  /// When every match here ended; null while they are played.
  DateTime? endedAt;

  late final api = _FakeHistoryApi(this);

  /// Sets up [matchId] with its players and first view.
  void open(
    String matchId,
    List<MatchPlayer> seats,
    Map<String, Object?> view, {
    String roomId = 'room-1',
  }) {
    players[matchId] = seats;
    roomIds[matchId] = roomId;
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

class _FakeHistoryApi implements HistoryApi {
  _FakeHistoryApi(this._server);

  final FakeMatchServer _server;

  void _maybeFail() {
    final failure = _server.failNext;
    _server.failNext = null;
    if (failure != null) throw failure;
  }

  @override
  Future<HistoryPage> page({String? cursor}) async {
    _server.pagesAsked.add(cursor);
    _maybeFail();
    final start = cursor == null ? 0 : int.parse(cursor);
    final end = (start + _server.pageSize).clamp(0, _server.history.length);
    return HistoryPage(
      _server.history.sublist(start, end),
      end < _server.history.length ? '$end' : null,
    );
  }

  @override
  Future<MatchDetail> match(String matchId) async {
    _maybeFail();
    final detail = _server.details[matchId];
    if (detail != null) return detail;
    final players = _server.players[matchId];
    if (players == null) throw const AppFailure(code: AppErrorCode.notFound);
    return MatchDetail(
      id: matchId,
      roomId: _server.roomIds[matchId] ?? 'room-1',
      startedAt: DateTime.utc(2026, 12, 18, 20),
      endedAt: _server.endedAt,
      players: players,
      standings: null,
      mySeat: 0,
      rounds: const [],
    );
  }
}
