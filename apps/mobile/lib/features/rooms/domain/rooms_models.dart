import 'package:flutter/foundation.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';

/// Seats at a Lamma table (`SEAT_COUNT` in `packages/shared`).
const seatCount = 4;

/// Length of a room code (`ROOM_CODE_LENGTH`).
const roomCodeLength = 6;

/// Letters and digits a room code can hold (`ROOM_CODE_ALPHABET`): no 0/O or 1/I/L.
const roomCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

/// Most friends one invite may name (`MAX_INVITES_PER_EVENT`).
const maxInvitesPerEvent = 10;

/// A typed code, trimmed and upper-cased; null when it can't be a room code.
String? normalizeRoomCode(String raw) {
  final code = raw.trim().toUpperCase();
  if (code.length != roomCodeLength) return null;
  for (final unit in code.codeUnits) {
    final isLetter = unit >= 0x41 && unit <= 0x5A;
    final isDigit = unit >= 0x30 && unit <= 0x39;
    if (!isLetter && !isDigit) return null;
  }
  return code;
}

enum RoomStatus {
  lobby('LOBBY'),
  playing('PLAYING'),
  closed('CLOSED');

  const RoomStatus(this.wire);

  final String wire;

  static RoomStatus parse(String value) => values.firstWhere(
    (status) => status.wire == value,
    orElse: () => throw FormatException('Unknown room status: $value'),
  );
}

/// How strong a bot plays. A host can seat [easy] and [normal]; [hard] can only show up.
enum BotLevel {
  easy('EASY'),
  normal('NORMAL'),
  hard('HARD');

  const BotLevel(this.wire);

  final String wire;

  static BotLevel parse(String value) => values.firstWhere(
    (level) => level.wire == value,
    orElse: () => throw FormatException('Unknown bot level: $value'),
  );
}

/// One seat of the lobby.
@immutable
sealed class LobbySeat {
  const LobbySeat(this.seat);

  factory LobbySeat.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    final seat = map['seat'] as int;
    return switch (map['kind'] as String) {
      'EMPTY' => EmptySeat(seat),
      'HUMAN' => HumanSeat(
        seat,
        user: PublicUser.fromJson(map['user']),
        ready: map['ready'] as bool,
      ),
      'BOT' => BotSeat(seat, level: BotLevel.parse(map['level'] as String)),
      final kind => throw FormatException('Unknown seat kind: $kind'),
    };
  }

  final int seat;
}

final class EmptySeat extends LobbySeat {
  const EmptySeat(super.seat);

  @override
  bool operator ==(Object other) => other is EmptySeat && other.seat == seat;

  @override
  int get hashCode => Object.hash(EmptySeat, seat);
}

final class HumanSeat extends LobbySeat {
  const HumanSeat(super.seat, {required this.user, required this.ready});

  final PublicUser user;

  /// The player pressed Ready. The host never needs to: see [LobbyState.isReady].
  final bool ready;

  @override
  bool operator ==(Object other) =>
      other is HumanSeat && other.seat == seat && other.user == user && other.ready == ready;

  @override
  int get hashCode => Object.hash(HumanSeat, seat, user, ready);
}

final class BotSeat extends LobbySeat {
  const BotSeat(super.seat, {required this.level});

  final BotLevel level;

  @override
  bool operator ==(Object other) => other is BotSeat && other.seat == seat && other.level == level;

  @override
  int get hashCode => Object.hash(BotSeat, seat, level);
}

/// What every member of a room sees (`GET /rooms/:id`, `room:state`).
@immutable
class LobbyState {
  const LobbyState({
    required this.id,
    required this.code,
    required this.status,
    required this.hostId,
    required this.seats,
    this.rules = RoomRules.standard,
    this.rematchUntil,
  });

  factory LobbyState.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    final seats = [for (final seat in map['seats'] as List<Object?>) LobbySeat.fromJson(seat)]
      ..sort((a, b) => a.seat.compareTo(b.seat));
    if (seats.length != seatCount) throw const FormatException('Expected $seatCount seats');
    return LobbyState(
      id: map['id'] as String,
      code: map['code'] as String,
      status: RoomStatus.parse(map['status'] as String),
      hostId: map['hostId'] as String,
      seats: List.unmodifiable(seats),
      rules: GameRules.fromJson(GameType.parse(map['gameType']), map['rules']),
      rematchUntil:
          map['rematchUntil'] == null ? null : DateTime.parse(map['rematchUntil'] as String),
    );
  }

  final String id;
  final String code;
  final RoomStatus status;
  final String hostId;

  /// Always [seatCount] seats, by seat number.
  final List<LobbySeat> seats;

  /// The house rules the next match will be played by (LAM-68).
  final GameRules rules;

  /// The room's game, fixed when it opened.
  GameType get gameType => rules.gameType;

  /// While the host's rematch waits (LAM-62): players not ready by then give their seat to a bot.
  final DateTime? rematchUntil;

  Iterable<HumanSeat> get players => seats.whereType<HumanSeat>();

  HumanSeat? get host => players.where((seat) => seat.user.id == hostId).firstOrNull;

  /// Seats a player or a bot holds.
  int get taken => seats.where((seat) => seat is! EmptySeat).length;

  bool isHost(String userId) => userId == hostId;

  HumanSeat? seatOf(String userId) => players.where((seat) => seat.user.id == userId).firstOrNull;

  /// The host counts as ready: they are the one who starts (same rule as the server).
  bool isReady(HumanSeat seat) => seat.ready || seat.user.id == hostId;

  /// Players the host is waiting for.
  List<HumanSeat> get notReady => [
    for (final seat in players)
      if (!isReady(seat)) seat,
  ];

  /// The host may start: still in the lobby and every player is ready. Empty seats get bots.
  bool get canStart => status == RoomStatus.lobby && notReady.isEmpty;

  @override
  bool operator ==(Object other) =>
      other is LobbyState &&
      other.id == id &&
      other.code == code &&
      other.status == status &&
      other.hostId == hostId &&
      other.gameType == gameType &&
      other.rematchUntil == rematchUntil &&
      listEquals(other.seats, seats);

  @override
  int get hashCode => Object.hash(id, code, status, hostId, rematchUntil, Object.hashAll(seats));
}

/// `POST /rooms` answer.
@immutable
class CreatedRoom {
  const CreatedRoom({required this.id, required this.code});

  factory CreatedRoom.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return CreatedRoom(id: map['id'] as String, code: map['code'] as String);
  }

  final String id;
  final String code;
}

/// The open room the player sits in (`GET /rooms/mine`, Dec 31), to take them back to it.
@immutable
class MyRoom {
  const MyRoom({required this.id, required this.code, required this.matchId});

  /// Null when they sit in no open room.
  static MyRoom? fromJson(Object? json) {
    final room = (json! as Map<String, dynamic>)['room'] as Map<String, dynamic>?;
    if (room == null) return null;
    return MyRoom(
      id: room['id'] as String,
      code: room['code'] as String,
      matchId: room['status'] == 'PLAYING' ? room['matchId'] as String? : null,
    );
  }

  final String id;
  final String code;

  /// The match being played; null while the room is a lobby.
  final String? matchId;

  bool get playing => matchId != null;
}

/// A pending invitation (`GET /invites`, `invite:received`).
@immutable
class RoomInvite {
  const RoomInvite({
    required this.roomId,
    required this.from,
    required this.createdAt,
    this.gameType = GameType.estimation,
  });

  factory RoomInvite.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return RoomInvite(
      roomId: map['roomId'] as String,
      gameType: GameType.parse(map['gameType']),
      from: PublicUser.fromJson(map['from']),
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  final String roomId;
  final GameType gameType;
  final PublicUser from;
  final DateTime createdAt;

  @override
  bool operator ==(Object other) =>
      other is RoomInvite &&
      other.roomId == roomId &&
      other.gameType == gameType &&
      other.from == from &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(roomId, gameType, from, createdAt);
}

/// Why the player is no longer in the room they were looking at.
enum RoomExit {
  /// They left themselves.
  left,

  /// The host removed them (`room:kicked`).
  kicked,

  /// The last player left (`room:closed`).
  closed,

  /// They missed the rematch and a bot took their seat (`room:replaced`).
  replaced,
}
