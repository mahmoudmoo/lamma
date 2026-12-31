import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';

import '../core/realtime/fake_realtime_socket.dart';
import 'fake_backend.dart';

/// The rooms API and the `/rooms` socket (LAM-57) in memory, with the server's rules and error
/// codes. REST and socket events act as the signed-in player ([FakeBackend.currentUser]); the
/// `…As` helpers play other players, and every change reaches the app as `room:state`.
class FakeRoomsServer {
  FakeRoomsServer(this._backend);

  final FakeBackend _backend;
  late final api = _FakeRoomsApi(this);
  final rooms = <String, FakeRoom>{};
  final invites = <FakeInvite>[];

  /// Every lobby event the app sent, in order (name and payload).
  final received = <(String, Object?)>[];

  /// The next lobby request (REST or socket) fails with this code, then it is cleared.
  AppErrorCode? failNext;

  /// The games of every room the app asked for, in order.
  final createCalls = <GameType>[];

  /// A new room is not answered before this completes (a slow server).
  Future<void>? holdCreate;

  /// Connects the app's `/rooms` socket by itself once it opens (as a reachable server would).
  bool autoConnect = true;

  FakeRealtimeSocket? socket;
  var _counter = 0;
  static final _epoch = DateTime.utc(2026, 12, 18, 12);

  String get _me => _backend.currentUser.id;

  /// Called for each `/rooms` socket the app opens.
  void attach(FakeRealtimeSocket socket) {
    this.socket = socket;
    socket.onRequest = (event, data) {
      received.add((event, data));
      if (event.startsWith('chat:') || event == 'sticker:send') {
        return _chat(event, (data ?? const {}) as Map);
      }
      try {
        final state = _handle(_me, event, (data ?? const {}) as Map);
        return {'ok': true, 'state': state == null ? null : lobbyJson(state.id)};
      } on AppFailure catch (failure) {
        return {
          'ok': false,
          'error': {
            'code': failure.code.wireValue,
            'message': failure.message ?? failure.code.name,
          },
        };
      }
    };
    if (autoConnect) {
      scheduleMicrotask(() {
        if (!socket.disposed && identical(this.socket, socket)) socket.serverConnect();
      });
    }
  }

  // ---- Chat (LAM-63). ----

  /// Every room's messages, oldest first, as the server sends them.
  final chats = <String, List<Map<String, Object?>>>{};

  /// When set, the next chat request is refused with this code, then it is cleared.
  String? refuseChat;

  final _chatSends = <DateTime>[];
  final _stickerSends = <DateTime>[];
  var _chatCounter = 0;

  /// [user] says [body] in [roomId]; the app hears it when it follows the room.
  void sayAs(Me user, String roomId, String body) {
    final message = _store(user.id, roomId, body);
    if (_room(roomId).hasHuman(_me)) socket?.serverSends('chat:message', message);
  }

  /// [user] sends the sticker [stickerId] in [roomId]; it pops over their seat when the app
  /// follows the room.
  void stickerAs(Me user, String roomId, String stickerId) {
    final sticker = _backend.stickers.find(stickerId);
    final message = _store(user.id, roomId, '', sticker: sticker, stickerSent: true);
    if (_room(roomId).hasHuman(_me)) socket?.serverSends('chat:message', message);
  }

  /// Fills [roomId]'s chat with [count] messages from [user].
  void seedChat(Me user, String roomId, int count) {
    for (var i = 1; i <= count; i++) {
      _store(user.id, roomId, 'Message $i');
    }
  }

  Map<String, Object?> _store(
    String userId,
    String roomId,
    String body, {
    Sticker? sticker,
    bool stickerSent = false,
  }) {
    final n = ++_chatCounter;
    final message = <String, Object?>{
      'id': 'msg-$n',
      'roomId': roomId,
      'userId': userId,
      'body': body,
      'createdAt': _epoch.add(Duration(seconds: n)).toIso8601String(),
      'sticker':
          sticker == null
              ? null
              : {
                'id': sticker.id,
                'key': sticker.key,
                'url': sticker.url,
                'animated': sticker.animated,
              },
      'stickerSent': stickerSent || sticker != null,
    };
    chats.putIfAbsent(roomId, () => []).add(message);
    return message;
  }

  Map<String, Object?> _chat(String event, Map<dynamic, dynamic> data) {
    Map<String, Object?> refuse(String code) => {
      'ok': false,
      'error': {'code': code, 'message': code},
    };
    final refusal = refuseChat;
    refuseChat = null;
    if (refusal != null) return refuse(refusal);
    final roomId = data['roomId'] as String;
    final room = rooms[roomId];
    if (room == null || room.status == RoomStatus.closed || !room.hasHuman(_me)) {
      return refuse('NOT_FOUND');
    }
    final messages = chats[roomId] ?? const [];
    if (event == 'sticker:send') {
      final now = clock.now();
      _stickerSends.removeWhere((at) => now.difference(at) >= const Duration(seconds: 10));
      if (_stickerSends.length >= 5) return refuse('RATE_LIMITED');
      final sticker = _backend.stickers.find(data['stickerId'] as String);
      if (sticker == null || !_backend.stickers.visible(_me, sticker)) return refuse('NOT_FOUND');
      _stickerSends.add(now);
      final message = _store(_me, roomId, '', sticker: sticker);
      scheduleMicrotask(() => socket?.serverSends('chat:message', message));
      return {'ok': true, 'message': message};
    }
    if (event == 'chat:send') {
      final now = clock.now();
      _chatSends.removeWhere((at) => now.difference(at) >= const Duration(seconds: 10));
      if (_chatSends.length >= 10) return refuse('RATE_LIMITED');
      _chatSends.add(now);
      final body = (data['body'] as String).trim();
      if (body.isEmpty || body.length > 300) return refuse('VALIDATION_ERROR');
      final message = _store(_me, roomId, body);
      scheduleMicrotask(() => socket?.serverSends('chat:message', message));
      return {'ok': true, 'message': message};
    }
    final before = data['before'] as String?;
    final end = before == null ? messages.length : messages.indexWhere((m) => m['id'] == before);
    if (end < 0) return refuse('NOT_FOUND');
    final start = (end - 50).clamp(0, end);
    return {'ok': true, 'messages': messages.sublist(start, end), 'hasMore': start > 0};
  }

  // ---- Other players (scripted). ----

  /// Opens a room hosted by [host]; returns its id.
  String openRoomAs(Me host) => _create(host.id).id;

  /// [user] takes the first free seat of [roomId], as joining by code does.
  void joinAs(Me user, String roomId) {
    _seatIn(user.id, _room(roomId));
    _broadcast(roomId);
  }

  void readyAs(Me user, {bool ready = true}) => _handle(user.id, 'room:ready', {'ready': ready});

  /// [host] asks for a rematch after the room's match (LAM-62).
  void rematchAs(Me host) => _handle(host.id, 'room:rematch', const {});

  void leaveAs(Me user) => _handle(user.id, 'room:leave', const {});

  /// [from] invites [to] to [roomId]; the app hears of it at once when [to] is signed in.
  void inviteAs({required Me from, required Me to, required String roomId}) {
    _handle(from.id, 'room:invite', {
      'userIds': [to.id],
    }, roomId: roomId);
  }

  /// The server tells the app it was removed from [roomId] (or that the room closed).
  void kickFromApp(String roomId) {
    final room = _room(roomId);
    room.seats[room.seats.indexWhere((s) => s is _Human && s.userId == _me)] = null;
    socket?.serverSends('room:kicked', {'roomId': roomId});
  }

  void closeForApp(String roomId) {
    _room(roomId).status = RoomStatus.closed;
    socket?.serverSends('room:closed', {'roomId': roomId});
  }

  LobbyState lobby(String roomId) => _room(roomId).toLobby(_public);

  /// [roomId]'s lobby as the server sends it.
  Map<String, Object?> lobbyJson(String roomId) {
    final room = _room(roomId);
    return {
      'id': room.id,
      'code': room.code,
      'status': room.status.wire,
      'hostId': room.hostId,
      'gameType': room.gameType.wire,
      'rules': room.rules.toJson(),
      if (room.rematchUntil != null) 'rematchUntil': room.rematchUntil!.toIso8601String(),
      'seats': [
        for (var i = 0; i < seatCount; i++)
          switch (room.seats[i]) {
            final _Human human => {
              'seat': i,
              'kind': 'HUMAN',
              'user': _publicJson(human.userId),
              'ready': human.ready,
            },
            final BotLevel level => {'seat': i, 'kind': 'BOT', 'level': level.wire},
            _ => {'seat': i, 'kind': 'EMPTY'},
          },
      ],
    };
  }

  /// The room the signed-in player sits in, if any.
  FakeRoom? get myRoom => _roomOf(_me);

  // ---- Rules. ----

  LobbyState? _handle(String userId, String event, Map<dynamic, dynamic> data, {String? roomId}) {
    _maybeFail();
    FakeRoom member() {
      final room = roomId == null ? _roomOf(userId) : _room(roomId);
      if (room == null || !room.hasHuman(userId)) throw _failure(AppErrorCode.notFound);
      return room;
    }

    FakeRoom hostOnly() {
      final room = member();
      if (room.hostId != userId) throw _failure(AppErrorCode.notHost);
      if (room.status != RoomStatus.lobby) throw _failure(AppErrorCode.roomStarted);
      return room;
    }

    switch (event) {
      case 'room:join':
        final room = _room(data['roomId'] as String);
        if (!room.hasHuman(userId)) throw _failure(AppErrorCode.notFound);
        return room.toLobby(_public);
      case 'room:invite':
        final room = member();
        for (final id in data['userIds'] as List<Object?>) {
          if (!_backend.friendsApi.areFriendIds(userId, id! as String)) {
            throw _failure(AppErrorCode.notFriends);
          }
        }
        for (final id in data['userIds'] as List<Object?>) {
          invites
            ..removeWhere((i) => i.roomId == room.id && i.toId == id)
            ..add(FakeInvite(room.id, userId, id! as String, _epoch));
          if (id == _me && userId != _me) {
            socket?.serverSends('invite:received', _inviteJson(invites.last));
          }
        }
        return room.toLobby(_public);
      case 'room:invite:respond':
        final targetId = data['roomId'] as String;
        final invite = invites.where((i) => i.roomId == targetId && i.toId == userId).firstOrNull;
        if (invite == null) throw _failure(AppErrorCode.notFound);
        invites.remove(invite);
        if (data['accept'] != true) return null;
        final room = rooms[targetId];
        if (room == null || room.status == RoomStatus.closed) {
          throw _failure(AppErrorCode.notFound);
        }
        _seatIn(userId, room);
        _broadcast(room.id);
        return room.toLobby(_public);
      case 'room:sit':
        final room = member();
        final seat = data['seat'] as int;
        if (room.seats[seat] != null) throw _failure(AppErrorCode.seatTaken);
        final from = room.seatIndexOf(userId);
        room.seats[seat] = room.seats[from];
        room.seats[from] = null;
      case 'room:addBot':
        final room = hostOnly();
        final seat = data['seat'] as int;
        if (room.seats[seat] != null) throw _failure(AppErrorCode.seatTaken);
        room.seats[seat] = BotLevel.parse(data['level'] as String);
      case 'room:removeBot':
        final room = hostOnly();
        final seat = data['seat'] as int;
        if (room.seats[seat] is! BotLevel) throw _failure(AppErrorCode.notFound);
        room.seats[seat] = null;
      case 'room:kick':
        final room = hostOnly();
        final index = room.seatIndexOf(data['userId'] as String);
        if (index < 0) throw _failure(AppErrorCode.notFound);
        room.seats[index] = null;
      case 'room:ready':
        final room = member();
        (room.seats[room.seatIndexOf(userId)]! as _Human).ready = data['ready'] as bool;
        if (room.rematchUntil != null && _allReady(room)) return _begin(room);
      case 'room:leave':
        final room = _roomOf(userId);
        if (room == null) return null;
        room.seats[room.seatIndexOf(userId)] = null;
        final humans = room.seats.whereType<_Human>();
        if (humans.isEmpty) {
          room.status = RoomStatus.closed;
          return null;
        }
        if (room.hostId == userId) room.hostId = humans.first.userId;
        _broadcast(room.id);
        return null;
      case 'room:setRules':
        final room = hostOnly();
        room.rules = GameRules.fromJson(room.gameType, data['ruleConfig']);
        for (final human in room.seats.whereType<_Human>()) {
          human.ready = false;
        }
      case 'room:start':
        final room = hostOnly();
        if (!_allReady(room)) throw _failure(AppErrorCode.playersNotReady);
        return _begin(room);
      case 'room:rematch':
        final room = hostOnly();
        if (!room.playedMatch) throw _failure(AppErrorCode.notFound);
        if (_allReady(room)) return _begin(room);
        room.rematchUntil ??= clock.now().toUtc().add(const Duration(seconds: 30));
        _broadcast(room.id);
        return room.toLobby(_public);
      default:
        throw _failure(AppErrorCode.unknown);
    }
    final room = _roomOf(userId) ?? rooms[roomId];
    _broadcast(room!.id);
    return room.toLobby(_public);
  }

  /// [roomId]'s match starts (empty seats get bots); returns its id.
  String startMatch(String roomId) {
    _begin(_room(roomId));
    return _room(roomId).matchId!;
  }

  bool _allReady(FakeRoom room) =>
      room.seats.whereType<_Human>().every((h) => h.ready || h.userId == room.hostId);

  LobbyState _begin(FakeRoom room) {
    for (var i = 0; i < seatCount; i++) {
      room.seats[i] ??= BotLevel.normal;
    }
    final matchId = 'match-${++_counter}';
    room
      ..status = RoomStatus.playing
      ..rematchUntil = null
      ..matchId = matchId;
    _broadcast(room.id);
    if (room.hasHuman(_me)) {
      scheduleMicrotask(
        () => socket?.serverSends('match:starting', {'roomId': room.id, 'matchId': matchId}),
      );
    }
    return room.toLobby(_public);
  }

  /// [roomId]'s match ended: the room is a lobby again with the same seats, and nobody but the
  /// host is ready (LAM-62).
  void finishMatch(String roomId) {
    final room =
        _room(roomId)
          ..status = RoomStatus.lobby
          ..playedMatch = true
          ..matchId = null;
    for (final human in room.seats.whereType<_Human>()) {
      human.ready = false;
    }
    _broadcast(roomId);
  }

  FakeRoom _create(String userId, [GameType game = GameType.estimation]) {
    _maybeFail();
    _leaveIdleLobby(userId, null);
    if (_roomOf(userId) != null) throw _failure(AppErrorCode.alreadyInRoom);
    final n = ++_counter;
    final room =
        FakeRoom('room-$n', 'CODE${n.toString().padLeft(2, '0')}', userId)
          ..seats[0] = _Human(userId)
          ..rules =
              (game == GameType.estimation
                  ? _backend.rules.defaults[userId]
                  : _backend.rules.tarneebDefaults[userId]) ??
              GameRules.standardFor(game);
    rooms[room.id] = room;
    return room;
  }

  LobbyState _joinByCode(String code) {
    _maybeFail();
    final room = rooms.values.where((r) => r.code == code).firstOrNull;
    if (room == null || room.status == RoomStatus.closed) throw _failure(AppErrorCode.notFound);
    if (!room.hasHuman(_me)) _seatIn(_me, room);
    _broadcast(room.id);
    return room.toLobby(_public);
  }

  /// As the server (Dec 31): the lobby a finished match left [userId] in, with no rematch waiting,
  /// is left before they open or join another room.
  void _leaveIdleLobby(String userId, FakeRoom? keep) {
    final other = _roomOf(userId);
    if (other == null || identical(other, keep)) return;
    final idle =
        other.status == RoomStatus.lobby && other.playedMatch && other.rematchUntil == null;
    if (!idle) return;
    other.seats[other.seatIndexOf(userId)] = null;
  }

  /// `GET /rooms/mine` (Dec 31).
  MyRoom? mine(String userId) {
    final room = _roomOf(userId);
    if (room == null) return null;
    return MyRoom(
      id: room.id,
      code: room.code,
      matchId: room.status == RoomStatus.playing ? room.matchId : null,
    );
  }

  void _seatIn(String userId, FakeRoom room) {
    _leaveIdleLobby(userId, room);
    if (room.status == RoomStatus.playing) throw _failure(AppErrorCode.roomStarted);
    final other = _roomOf(userId);
    if (other != null) {
      if (identical(other, room)) return;
      throw _failure(AppErrorCode.alreadyInRoom);
    }
    var seat = room.seats.indexWhere((s) => s == null);
    if (seat < 0) seat = room.seats.indexWhere((s) => s is BotLevel);
    if (seat < 0) throw _failure(AppErrorCode.roomFull);
    room.seats[seat] = _Human(userId);
  }

  void _broadcast(String roomId) {
    final room = rooms[roomId];
    if (room == null || !room.hasHuman(_me)) return;
    final json = lobbyJson(roomId);
    scheduleMicrotask(() => socket?.serverSends('room:state', json));
  }

  List<RoomInvite> _myInvites() => [
    for (final invite in invites.reversed)
      if (invite.toId == _me && rooms[invite.roomId]?.status == RoomStatus.lobby)
        RoomInvite.fromJson(_inviteJson(invite)),
  ];

  Map<String, Object?> _inviteJson(FakeInvite invite) => {
    'roomId': invite.roomId,
    'gameType': _room(invite.roomId).gameType.wire,
    'from': _publicJson(invite.fromId),
    'createdAt': invite.createdAt.toIso8601String(),
  };

  FakeRoom? _roomOf(String userId) =>
      rooms.values.where((r) => r.status != RoomStatus.closed && r.hasHuman(userId)).firstOrNull;

  FakeRoom _room(String roomId) {
    final room = rooms[roomId];
    if (room == null) throw _failure(AppErrorCode.notFound);
    return room;
  }

  PublicUser _public(String userId) => PublicUser.fromJson(_publicJson(userId));

  Map<String, Object?> _publicJson(String userId) {
    final me = _backend.accountById(userId)!;
    return {
      'id': me.id,
      'username': me.username ?? '',
      'displayName': me.displayName,
      'avatarUrl': me.avatarUrl,
    };
  }

  void _maybeFail() {
    final code = failNext;
    if (code != null) {
      failNext = null;
      throw _failure(code);
    }
  }

  static AppFailure _failure(AppErrorCode code) => AppFailure(code: code, message: code.name);
}

class FakeRoom {
  FakeRoom(this.id, this.code, this.hostId);

  final String id;
  final String code;
  String hostId;
  RoomStatus status = RoomStatus.lobby;

  /// Set by the host's `room:rematch` (LAM-62).
  DateTime? rematchUntil;

  /// The room has finished a match, so its host may ask for a rematch.
  bool playedMatch = false;

  /// The match being played, while one is.
  String? matchId;

  /// The house rules for the next match (LAM-68).
  GameRules rules = RoomRules.standard;

  GameType get gameType => rules.gameType;

  /// null = empty, [_Human] = a player, [BotLevel] = a bot.
  final seats = List<Object?>.filled(seatCount, null);

  bool hasHuman(String userId) => seatIndexOf(userId) >= 0;

  int seatIndexOf(String userId) => seats.indexWhere((s) => s is _Human && s.userId == userId);

  LobbyState toLobby(PublicUser Function(String) user) => LobbyState(
    id: id,
    code: code,
    status: status,
    hostId: hostId,
    rules: rules,
    rematchUntil: rematchUntil,
    seats: [
      for (var i = 0; i < seatCount; i++)
        switch (seats[i]) {
          final _Human human => HumanSeat(i, user: user(human.userId), ready: human.ready),
          final BotLevel level => BotSeat(i, level: level),
          _ => EmptySeat(i),
        },
    ],
  );
}

class _Human {
  _Human(this.userId);

  final String userId;
  bool ready = false;
}

class FakeInvite {
  FakeInvite(this.roomId, this.fromId, this.toId, this.createdAt);

  final String roomId;
  final String fromId;
  final String toId;
  final DateTime createdAt;
}

class _FakeRoomsApi extends RoomsApi {
  _FakeRoomsApi(this._server) : super(ApiClient(Dio()));

  final FakeRoomsServer _server;

  @override
  Future<CreatedRoom> create([GameType game = GameType.estimation]) async {
    _server.createCalls.add(game);
    await _server.holdCreate;
    final room = _server._create(_server._me, game);
    return CreatedRoom(id: room.id, code: room.code);
  }

  @override
  Future<LobbyState> joinByCode(String code) async => _server._joinByCode(code);

  @override
  Future<LobbyState> get(String roomId) async {
    _server._maybeFail();
    final room = _server._room(roomId);
    if (!room.hasHuman(_server._me)) throw FakeRoomsServer._failure(AppErrorCode.notFound);
    return room.toLobby(_server._public);
  }

  @override
  Future<MyRoom?> mine() async {
    _server._maybeFail();
    return _server.mine(_server._me);
  }

  @override
  Future<List<RoomInvite>> invites() async {
    _server._maybeFail();
    return _server._myInvites();
  }
}
