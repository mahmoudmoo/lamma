import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// Socket.IO namespace of the lobby (`ROOMS_NAMESPACE`).
const roomsNamespace = '/rooms';

/// Lobby events on the `/rooms` namespace (`RoomClientEvent` / `RoomServerEvent` in
/// `packages/shared`). Every client event is answered by an ack: see [decodeRoomAck].
abstract final class RoomsEvents {
  // Client → server.
  static const join = RealtimeEvent<String>('room:join', encode: _roomId, decode: _clientOnly);
  static const invite = RealtimeEvent<List<String>>(
    'room:invite',
    encode: _userIds,
    decode: _clientOnly,
  );
  static const respondToInvite = RealtimeEvent<({String roomId, bool accept})>(
    'room:invite:respond',
    encode: _respond,
    decode: _clientOnly,
  );
  static const sit = RealtimeEvent<int>('room:sit', encode: _seat, decode: _clientOnly);
  static const addBot = RealtimeEvent<({int seat, BotLevel level})>(
    'room:addBot',
    encode: _addBot,
    decode: _clientOnly,
  );
  static const removeBot = RealtimeEvent<int>('room:removeBot', encode: _seat, decode: _clientOnly);
  static const kick = RealtimeEvent<String>('room:kick', encode: _userId, decode: _clientOnly);
  static const ready = RealtimeEvent<bool>('room:ready', encode: _ready, decode: _clientOnly);
  static const leave = RealtimeEvent<void>('room:leave', encode: _empty, decode: _clientOnly);
  static const start = RealtimeEvent<void>('room:start', encode: _empty, decode: _clientOnly);

  /// Host, after a finished match: the same table plays again (LAM-62).
  static const rematch = RealtimeEvent<void>('room:rematch', encode: _empty, decode: _clientOnly);

  /// Host, in the lobby: the house rules for the next match (LAM-68). Clears every Ready.
  static const setRules = RealtimeEvent<RoomRules>(
    'room:setRules',
    encode: _rules,
    decode: _clientOnly,
  );

  // Server → client.
  static const state = RealtimeEvent<LobbyState>(
    'room:state',
    encode: _serverOnly,
    decode: LobbyState.fromJson,
  );
  static const inviteReceived = RealtimeEvent<RoomInvite>(
    'invite:received',
    encode: _serverOnly,
    decode: RoomInvite.fromJson,
  );
  static const kicked = RealtimeEvent<String>(
    'room:kicked',
    encode: _serverOnly,
    decode: _decodeRoomId,
  );
  static const closed = RealtimeEvent<String>(
    'room:closed',
    encode: _serverOnly,
    decode: _decodeRoomId,
  );
  static const replaced = RealtimeEvent<String>(
    'room:replaced',
    encode: _serverOnly,
    decode: _decodeRoomId,
  );
  static const matchStarting = RealtimeEvent<({String roomId, String matchId})>(
    'match:starting',
    encode: _serverOnly,
    decode: _decodeMatchStarting,
  );
}

/// Reads a `RoomAck`: the lobby after the change (null when the event changes no lobby, e.g. a
/// declined invitation), or throws the server's error as an [AppFailure].
LobbyState? decodeRoomAck(Object? json) {
  if (json is! Map) {
    throw const AppFailure(code: AppErrorCode.unknown, message: 'Malformed room ack');
  }
  if (json['ok'] == true) {
    final state = json['state'];
    return state == null ? null : LobbyState.fromJson(state);
  }
  final error = json['error'];
  final code = error is Map ? error['code'] as String? : null;
  final message = error is Map ? error['message'] as String? : null;
  throw AppFailure(code: AppErrorCode.fromWire(code), message: message);
}

Object? _roomId(String roomId) => {'roomId': roomId};
Object? _userIds(List<String> userIds) => {'userIds': userIds};
Object? _respond(({String roomId, bool accept}) answer) => {
  'roomId': answer.roomId,
  'accept': answer.accept,
};
Object? _seat(int seat) => {'seat': seat};
Object? _addBot(({int seat, BotLevel level}) bot) => {'seat': bot.seat, 'level': bot.level.wire};
Object? _userId(String userId) => {'userId': userId};
Object? _ready(bool ready) => {'ready': ready};
Object? _empty(void _) => const <String, Object?>{};
Object? _rules(RoomRules rules) => {'ruleConfig': rules.toJson()};

String _decodeRoomId(Object? json) => (json! as Map<String, dynamic>)['roomId'] as String;

({String roomId, String matchId}) _decodeMatchStarting(Object? json) {
  final map = json! as Map<String, dynamic>;
  return (roomId: map['roomId'] as String, matchId: map['matchId'] as String);
}

Never _clientOnly(Object? _) => throw UnsupportedError('Client-only event');
Never _serverOnly(Object? _) => throw UnsupportedError('Server-only event');
