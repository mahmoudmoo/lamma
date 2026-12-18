import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

Map<String, Object?> user(String id, String name) => {
  'id': id,
  'username': name.toLowerCase(),
  'displayName': name,
  'avatarUrl': null,
};

Map<String, Object?> lobbyJson({
  String status = 'LOBBY',
  bool guestReady = false,
  List<Map<String, Object?>>? seats,
}) => {
  'id': 'room-1',
  'code': 'K7P2Q9',
  'status': status,
  'hostId': 'u-host',
  // Out of order on purpose: the client sorts by seat.
  'seats':
      seats ??
      [
        {'seat': 2, 'kind': 'BOT', 'level': 'HARD'},
        {'seat': 0, 'kind': 'HUMAN', 'user': user('u-host', 'Mahmoud'), 'ready': false},
        {'seat': 3, 'kind': 'EMPTY'},
        {'seat': 1, 'kind': 'HUMAN', 'user': user('u-guest', 'Sara'), 'ready': guestReady},
      ],
};

void main() {
  group('normalizeRoomCode', () {
    test('upper-cases and trims a well-formed code', () {
      expect(normalizeRoomCode('  k7p2q9 '), 'K7P2Q9');
    });

    test('rejects the wrong length and other characters', () {
      expect(normalizeRoomCode('K7P2Q'), isNull);
      expect(normalizeRoomCode('K7P2Q99'), isNull);
      expect(normalizeRoomCode('K7-2Q9'), isNull);
      expect(normalizeRoomCode('ك7P2Q9'), isNull);
    });
  });

  group('LobbyState', () {
    test('decodes seats in order, with players, bots and empty seats', () {
      final lobby = LobbyState.fromJson(lobbyJson());
      expect(lobby.seats.map((s) => s.seat), [0, 1, 2, 3]);
      expect(lobby.seats[0], isA<HumanSeat>());
      expect((lobby.seats[2] as BotSeat).level, BotLevel.hard);
      expect(lobby.seats[3], const EmptySeat(3));
      expect(lobby.taken, 3);
      expect(lobby.host?.user.displayName, 'Mahmoud');
      expect(lobby.isHost('u-host'), isTrue);
      expect(lobby.seatOf('u-guest')?.seat, 1);
      expect(lobby.seatOf('nobody'), isNull);
      expect(lobby, LobbyState.fromJson(lobbyJson()));
      expect(lobby.hashCode, LobbyState.fromJson(lobbyJson()).hashCode);
    });

    test('the host counts as ready; start waits for the other players', () {
      final waiting = LobbyState.fromJson(lobbyJson());
      expect(waiting.isReady(waiting.host!), isTrue);
      expect(waiting.notReady.map((s) => s.user.id), ['u-guest']);
      expect(waiting.canStart, isFalse);

      final ready = LobbyState.fromJson(lobbyJson(guestReady: true));
      expect(ready.notReady, isEmpty);
      expect(ready.canStart, isTrue);

      expect(LobbyState.fromJson(lobbyJson(status: 'PLAYING', guestReady: true)).canStart, isFalse);
    });

    test('rejects a lobby without four seats or with an unknown seat kind', () {
      expect(
        () => LobbyState.fromJson(
          lobbyJson(
            seats: [
              {'seat': 0, 'kind': 'EMPTY'},
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(() => LobbySeat.fromJson(const {'seat': 0, 'kind': 'GHOST'}), throwsFormatException);
      expect(() => BotLevel.parse('GENIUS'), throwsFormatException);
      expect(() => RoomStatus.parse('LOST'), throwsFormatException);
    });

    test('decodes rooms and invitations from REST', () {
      final created = CreatedRoom.fromJson(const {'id': 'room-1', 'code': 'K7P2Q9'});
      expect((created.id, created.code), ('room-1', 'K7P2Q9'));
      final invite = RoomInvite.fromJson({
        'roomId': 'room-1',
        'from': user('u-host', 'Mahmoud'),
        'createdAt': '2026-12-18T12:00:00.000Z',
      });
      expect(invite.from.displayName, 'Mahmoud');
      expect(invite.createdAt, DateTime.utc(2026, 12, 18, 12));
    });
  });

  group('room events', () {
    test('encode what the server reads', () {
      expect(RoomsEvents.join.encode('room-1'), {'roomId': 'room-1'});
      expect(RoomsEvents.invite.encode(['a', 'b']), {
        'userIds': ['a', 'b'],
      });
      expect(RoomsEvents.respondToInvite.encode((roomId: 'room-1', accept: true)), {
        'roomId': 'room-1',
        'accept': true,
      });
      expect(RoomsEvents.sit.encode(2), {'seat': 2});
      expect(RoomsEvents.addBot.encode((seat: 3, level: BotLevel.easy)), {
        'seat': 3,
        'level': 'EASY',
      });
      expect(RoomsEvents.removeBot.encode(3), {'seat': 3});
      expect(RoomsEvents.kick.encode('u-guest'), {'userId': 'u-guest'});
      expect(RoomsEvents.ready.encode(true), {'ready': true});
      expect(RoomsEvents.leave.encode(null), isEmpty);
      expect(RoomsEvents.start.encode(null), isEmpty);
      expect(() => RoomsEvents.join.decode(null), throwsUnsupportedError);
      expect(
        () => RoomsEvents.state.encode(LobbyState.fromJson(lobbyJson())),
        throwsUnsupportedError,
      );
    });

    test('decode what the server sends', () {
      expect(RoomsEvents.state.decode(lobbyJson()).code, 'K7P2Q9');
      expect(RoomsEvents.kicked.decode({'roomId': 'room-1'}), 'room-1');
      expect(RoomsEvents.closed.decode({'roomId': 'room-1'}), 'room-1');
      expect(RoomsEvents.replaced.decode({'roomId': 'room-1'}), 'room-1');
      expect(RoomsEvents.matchStarting.decode({'roomId': 'room-1', 'matchId': 'm-1'}), (
        roomId: 'room-1',
        matchId: 'm-1',
      ));
    });

    test('acks carry the lobby, nothing, or the error code', () {
      expect(decodeRoomAck({'ok': true, 'state': lobbyJson()})?.id, 'room-1');
      expect(decodeRoomAck({'ok': true}), isNull);
      expect(
        () => decodeRoomAck({
          'ok': false,
          'error': {'code': 'ROOM_FULL', 'message': 'Room is full'},
        }),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.roomFull)),
      );
      expect(
        () => decodeRoomAck('nonsense'),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.unknown)),
      );
      expect(
        () => decodeRoomAck({'ok': false}),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.unknown)),
      );
    });

    test('the lobby socket lives at /rooms on the API host', () {
      expect(
        roomsSocketUrl('https://api.lamma.example'),
        Uri.parse('https://api.lamma.example/rooms'),
      );
    });
  });
}
