import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/realtime_link.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/rooms/application/invites_controller.dart';
import 'package:lamma/features/rooms/application/lobby_controller.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

import '../../helpers/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late ProviderContainer container;
  late Me nour;
  late Me sara;
  late Me omar;

  setUp(() {
    backend = FakeBackend();
    sara = backend.seed(
      email: 'sara@lamma.example',
      password: 'pw',
      username: 'sara',
      displayName: 'Sara',
    );
    omar = backend.seed(
      email: 'omar@lamma.example',
      password: 'pw',
      username: 'omar',
      displayName: 'Omar',
    );
    nour = backend.seed(
      email: 'nour@lamma.example',
      password: 'pw',
      username: 'nour',
      displayName: 'Nour',
    );
    backend.friendsApi
      ..befriend(nour, sara)
      ..befriend(nour, omar);
    container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
    addTearDown(container.dispose);
  });

  /// Signs in as Nour and lets the lobby socket connect.
  Future<void> signIn() async {
    await container
        .read(sessionControllerProvider.notifier)
        .signIn(email: 'nour@lamma.example', password: 'pw');
    container.read(realtimeLinkProvider);
    await pumpEventQueue();
    expect(container.read(roomsRealtimeClientProvider).status, RealtimeStatus.connected);
  }

  group('LobbyController', () {
    late String roomId;

    Future<LobbyController> open() async {
      await signIn();
      roomId = (await container.read(roomsApiProvider).create()).id;
      container.listen(lobbyControllerProvider(roomId), (_, _) {});
      await container.read(lobbyControllerProvider(roomId).future);
      return container.read(lobbyControllerProvider(roomId).notifier);
    }

    LobbyView view() => container.read(lobbyControllerProvider(roomId)).requireValue;

    test('joins the room channel and shows the lobby', () async {
      await open();
      final (event, payload) = backend.rooms.received.first;
      expect(event, 'room:join');
      expect(payload, {'roomId': roomId});
      expect(view().lobby.isHost(nour.id), isTrue);
      expect(view().lobby.taken, 1);
      expect(view().exit, isNull);
    });

    test('follows other players live, and ignores other rooms', () async {
      await open();
      backend.rooms.joinAs(sara, roomId);
      await pumpEventQueue();
      expect(view().lobby.seatOf(sara.id)?.seat, 1);

      backend.rooms.readyAs(sara);
      await pumpEventQueue();
      expect(view().lobby.seatOf(sara.id)?.ready, isTrue);

      final before = view().lobby;
      backend.sockets.lastRooms.serverSends('room:state', {
        ...backend.rooms.lobbyJson(roomId),
        'id': 'another-room',
      });
      await pumpEventQueue();
      expect(view().lobby, before);
    });

    test('host actions: bots, seats, kick, then start opens the match', () async {
      final controller = await open();
      backend.rooms.joinAs(sara, roomId);
      await pumpEventQueue();

      await controller.addBot(2);
      expect(view().lobby.seats[2], const BotSeat(2, level: BotLevel.normal));
      await controller.addBot(3, level: BotLevel.easy);
      expect(view().lobby.seats[3], const BotSeat(3, level: BotLevel.easy));
      await controller.removeBot(3);
      expect(view().lobby.seats[3], const EmptySeat(3));
      await controller.sit(3);
      expect(view().lobby.seatOf(nour.id)?.seat, 3);

      await expectLater(
        controller.start(),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.playersNotReady)),
      );
      await expectLater(
        controller.addBot(1),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.seatTaken)),
      );

      await controller.kick(sara.id);
      expect(view().lobby.seatOf(sara.id), isNull);

      await controller.start();
      await pumpEventQueue();
      expect(view().lobby.status, RoomStatus.playing);
      expect(view().matchId, startsWith('match-'));
    });

    test('a guest readies up and invites friends; host-only actions are refused', () async {
      await signIn();
      roomId = backend.rooms.openRoomAs(sara);
      await container.read(roomsApiProvider).joinByCode(backend.rooms.rooms[roomId]!.code);
      container.listen(lobbyControllerProvider(roomId), (_, _) {});
      await container.read(lobbyControllerProvider(roomId).future);
      final controller = container.read(lobbyControllerProvider(roomId).notifier);

      await controller.setReady(ready: true);
      expect(view().lobby.seatOf(nour.id)?.ready, isTrue);
      await controller.invite([omar.id]);
      expect(backend.rooms.invites.single.toId, omar.id);
      await expectLater(
        controller.addBot(2),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notHost)),
      );
      await expectLater(
        controller.invite(['user-999']),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notFriends)),
      );
    });

    test('kicked, closed and replaced each end the lobby once', () async {
      for (final (event, exit) in [
        ('room:kicked', RoomExit.kicked),
        ('room:closed', RoomExit.closed),
        ('room:replaced', RoomExit.replaced),
      ]) {
        container.dispose();
        backend = FakeBackend();
        nour = backend.seed(email: 'nour@lamma.example', password: 'pw', username: 'nour');
        container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
        await open();
        backend.sockets.lastRooms.serverSends(event, {'roomId': 'another-room'});
        await pumpEventQueue();
        expect(view().exit, isNull);
        backend.sockets.lastRooms.serverSends(event, {'roomId': roomId});
        backend.sockets.lastRooms.serverSends('room:closed', {'roomId': roomId});
        await pumpEventQueue();
        expect(view().exit, exit, reason: event);
      }
    });

    test('leaving ends the lobby; the last one out closes the room', () async {
      final controller = await open();
      await controller.leave();
      expect(view().exit, RoomExit.left);
      expect(backend.rooms.rooms[roomId]!.status, RoomStatus.closed);
    });

    test('rejoins after a reconnect, and gives up when no longer a member', () async {
      await open();
      container.listen(roomsConnectionProvider, (_, _) {});
      await pumpEventQueue();
      expect(container.read(roomsConnectionProvider).valueOrNull, RealtimeStatus.connected);
      final socket = backend.sockets.lastRooms..serverDisconnect();
      await pumpEventQueue();
      expect(container.read(roomsConnectionProvider).valueOrNull, RealtimeStatus.reconnecting);
      // Sara joins while the app is offline: the rejoin brings her in.
      backend.rooms.joinAs(sara, roomId);
      await Future<void>.delayed(const Duration(seconds: 2));
      await pumpEventQueue();
      expect(backend.sockets.lastRooms, isNot(same(socket)));
      expect(view().lobby.seatOf(sara.id), isNotNull);

      // Removed while offline: the rejoin is refused and the lobby ends.
      backend.sockets.lastRooms.serverDisconnect();
      backend.rooms
        ..socket = null
        ..kickFromApp(roomId);
      await Future<void>.delayed(const Duration(seconds: 2));
      await pumpEventQueue();
      expect(view().exit, RoomExit.closed);
    });

    test('a room the player is not in fails to load', () async {
      await signIn();
      roomId = backend.rooms.openRoomAs(sara);
      container.listen(lobbyControllerProvider(roomId), (_, _) {});
      await expectLater(
        container.read(lobbyControllerProvider(roomId).future),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.notFound)),
      );
    });
  });

  group('InvitesController', () {
    List<RoomInvite> invites() => container.read(invitesControllerProvider).requireValue;

    test('signed out, it holds nothing', () async {
      expect(await container.read(invitesControllerProvider.future), isEmpty);
    });

    test('loads pending invitations and adds new ones live, newest first', () async {
      final saraRoom = backend.rooms.openRoomAs(sara);
      backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
      await signIn();
      container.listen(invitesControllerProvider, (_, _) {});
      await container.read(invitesControllerProvider.future);
      expect(invites().map((i) => i.from.id), [sara.id]);

      final omarRoom = backend.rooms.openRoomAs(omar);
      backend.rooms.inviteAs(from: omar, to: nour, roomId: omarRoom);
      await pumpEventQueue();
      expect(invites().map((i) => i.from.id), [omar.id, sara.id]);
      expect(container.read(incomingInviteProvider)?.roomId, omarRoom);

      // The same room again replaces the old invitation.
      backend.rooms.inviteAs(from: omar, to: nour, roomId: omarRoom);
      await pumpEventQueue();
      expect(invites(), hasLength(2));
    });

    test('accept seats the player and removes the invitation; decline removes it', () async {
      final saraRoom = backend.rooms.openRoomAs(sara);
      final omarRoom = backend.rooms.openRoomAs(omar);
      backend.rooms
        ..inviteAs(from: sara, to: nour, roomId: saraRoom)
        ..inviteAs(from: omar, to: nour, roomId: omarRoom);
      await signIn();
      container.listen(invitesControllerProvider, (_, _) {});
      await container.read(invitesControllerProvider.future);
      final controller = container.read(invitesControllerProvider.notifier);

      await controller.decline(invites().firstWhere((i) => i.roomId == omarRoom));
      expect(invites().map((i) => i.roomId), [saraRoom]);

      final lobby = await controller.accept(invites().single);
      expect(lobby.seatOf(nour.id), isNotNull);
      expect(invites(), isEmpty);
    });

    test('an invitation to a full room goes away with the error', () async {
      final saraRoom = backend.rooms.openRoomAs(sara);
      backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
      await signIn();
      container.listen(invitesControllerProvider, (_, _) {});
      await container.read(invitesControllerProvider.future);
      backend.rooms.failNext = AppErrorCode.roomFull;

      await expectLater(
        container.read(invitesControllerProvider.notifier).accept(invites().single),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.roomFull)),
      );
      expect(invites(), isEmpty);
    });

    test('any other failure keeps the invitation', () async {
      final saraRoom = backend.rooms.openRoomAs(sara);
      backend.rooms.inviteAs(from: sara, to: nour, roomId: saraRoom);
      await signIn();
      container.listen(invitesControllerProvider, (_, _) {});
      await container.read(invitesControllerProvider.future);
      backend.rooms.failNext = AppErrorCode.rateLimited;

      await expectLater(
        container.read(invitesControllerProvider.notifier).accept(invites().single),
        throwsA(isA<AppFailure>()),
      );
      expect(invites(), hasLength(1));
    });

    test('loads again after a reconnect', () async {
      await signIn();
      container.listen(invitesControllerProvider, (_, _) {});
      await container.read(invitesControllerProvider.future);
      expect(invites(), isEmpty);

      backend.sockets.lastRooms.serverDisconnect();
      await pumpEventQueue();
      // Invited while offline: no event reached the app.
      final saraRoom = backend.rooms.openRoomAs(sara);
      backend.rooms
        ..socket = null
        ..inviteAs(from: sara, to: nour, roomId: saraRoom);
      await Future<void>.delayed(const Duration(seconds: 2));
      await pumpEventQueue();
      expect(invites().map((i) => i.roomId), [saraRoom]);

      // A failed reload keeps what is shown.
      backend.sockets.lastRooms.serverDisconnect();
      backend.rooms.failNext = AppErrorCode.network;
      await Future<void>.delayed(const Duration(seconds: 2));
      await pumpEventQueue();
      expect(invites(), hasLength(1));
    });
  });

  test('signing out drops both connections', () async {
    await signIn();
    final rooms = backend.sockets.lastRooms;
    await container.read(sessionControllerProvider.notifier).signOut();
    await pumpEventQueue();
    expect(rooms.disconnectCalled || rooms.disposed, isTrue);
    expect(container.read(roomsRealtimeClientProvider).status, RealtimeStatus.disconnected);
  });
}
