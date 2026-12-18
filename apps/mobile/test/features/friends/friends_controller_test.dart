import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/auth/application/realtime_link.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

import '../../core/realtime/fake_realtime_socket.dart';
import '../../helpers/fake_backend.dart';

void main() {
  late FakeBackend backend;
  late ProviderContainer container;
  late Me nour;
  late Me karim;
  late Me salma;
  late Me omar;

  setUp(() {
    backend = FakeBackend();
    karim = backend.seed(
      email: 'karim@lamma.example',
      password: 'pw',
      username: 'karim',
      displayName: 'Karim',
    );
    salma = backend.seed(
      email: 'salma@lamma.example',
      password: 'pw',
      username: 'salma',
      displayName: 'Salma',
    );
    omar = backend.seed(
      email: 'omar@lamma.example',
      password: 'pw',
      username: 'omar',
      displayName: 'Omar',
    );
    nour = backend.seed(email: 'nour@lamma.example', password: 'pw', username: 'nour');
    container = ProviderContainer(overrides: backend.overrides(MemorySecureStore()));
    addTearDown(container.dispose);
  });

  Future<void> signIn([String email = 'nour@lamma.example']) =>
      container.read(sessionControllerProvider.notifier).signIn(email: email, password: 'pw');

  FriendsController controller() => container.read(friendsControllerProvider.notifier);
  FriendsData data() => container.read(friendsControllerProvider).requireValue;

  /// Opens the socket the way the app does and returns it.
  Future<FakeRealtimeSocket> connect() async {
    container.read(realtimeLinkProvider);
    await pumpEventQueue();
    return backend.sockets.last..serverConnect();
  }

  Map<String, Object?> friendJson(Me user, String presence) => {
    'id': user.id,
    'username': user.username,
    'displayName': user.displayName,
    'avatarUrl': null,
    'since': '2026-12-01T00:00:00.000Z',
    'presence': presence,
  };

  test('signed out, it holds nothing and calls nothing', () async {
    final loaded = await container.read(friendsControllerProvider.future);

    expect(loaded.friends, isEmpty);
    expect(loaded.incoming, isEmpty);
    expect(container.read(incomingRequestCountProvider), 0);
  });

  test('loads friends (present first, then by name) and both request boxes', () async {
    backend.friendsApi
      ..befriend(nour, omar)
      ..befriend(nour, salma)
      ..befriend(nour, karim)
      ..presence[salma.id] = PresenceStatus.inMatch
      ..request(karim, omar)
      ..request(omar, nour);
    backend.friendsApi.request(
      nour,
      backend.seed(email: 'zed@x.example', password: 'pw', username: 'zed'),
    );
    await signIn();

    final loaded = await container.read(friendsControllerProvider.future);

    expect(loaded.friends.map((f) => f.user.username), ['salma', 'karim', 'omar']);
    expect(loaded.present.map((f) => f.user.username), ['salma']);
    expect(loaded.incoming.single.user.username, 'omar');
    expect(loaded.outgoing.single.user.username, 'zed');
    expect(container.read(incomingRequestCountProvider), 1);
    expect(loaded.relationTo(karim.id), UserRelation.friend);
  });

  test('a failed load is an error that reload recovers from', () async {
    await signIn();
    backend.failNext = const AppFailure(code: AppErrorCode.network);

    await expectLater(container.read(friendsControllerProvider.future), throwsA(isA<AppFailure>()));

    await controller().reload();
    expect(container.read(friendsControllerProvider).hasValue, isTrue);
  });

  test('sortFriends orders online, in a lobby, playing, then offline', () {
    Friend friend(String name, PresenceStatus presence) => Friend(
      user: PublicUser(id: name, username: name, displayName: name),
      since: DateTime.utc(2026),
      presence: presence,
    );
    final sorted = sortFriends([
      friend('b', PresenceStatus.offline),
      friend('a', PresenceStatus.offline),
      friend('c', PresenceStatus.inMatch),
      friend('d', PresenceStatus.inRoom),
      friend('e', PresenceStatus.online),
    ]);

    expect(sorted.map((f) => f.user.id), ['e', 'd', 'c', 'a', 'b']);
  });

  group('socket events', () {
    test('the snapshot and later updates change presence and order without a reload', () async {
      backend.friendsApi
        ..befriend(nour, omar)
        ..befriend(nour, salma);
      await signIn();
      await container.read(friendsControllerProvider.future);
      final socket = await connect();
      expect(socket.auth['token'], isNotNull, reason: 'the handshake carries the access token');

      socket.serverSends('presence:snapshot', {
        'friends': [
          {'userId': omar.id, 'status': 'ONLINE'},
          {'userId': salma.id, 'status': 'OFFLINE'},
        ],
      });
      await pumpEventQueue();
      expect(data().friends.map((f) => f.user.username), ['omar', 'salma']);

      socket
        ..serverSends('presence:update', {'userId': salma.id, 'status': 'IN_ROOM'})
        ..serverSends('presence:update', {'userId': omar.id, 'status': 'OFFLINE'});
      await pumpEventQueue();
      expect(data().friends.first.user.username, 'salma');
      expect(data().friends.first.presence, PresenceStatus.inRoom);
      expect(data().present, hasLength(1));
    });

    test('presence that arrives before the lists load is applied to them', () async {
      backend.friendsApi.befriend(nour, omar);
      await signIn();
      final socket = await connect();

      final gate = backend.friendsApi.friendsGate = Completer<void>();
      final loading = container.read(friendsControllerProvider.future);
      socket.serverSends('presence:update', {'userId': omar.id, 'status': 'IN_MATCH'});
      await pumpEventQueue();
      expect(container.read(friendsControllerProvider).isLoading, isTrue);
      gate.complete();
      final loaded = await loading;

      expect(loaded.friends.single.presence, PresenceStatus.inMatch);
    });

    test('friend:request adds an incoming request once; friend:accepted adds the friend', () async {
      final requestId = backend.friendsApi.request(nour, omar);
      await signIn();
      await container.read(friendsControllerProvider.future);
      final socket = await connect();

      final request = {
        'id': 'request-77',
        'direction': 'INCOMING',
        'user': {'id': karim.id, 'username': 'karim', 'displayName': 'K', 'avatarUrl': null},
        'createdAt': '2026-12-18T10:00:00.000Z',
      };
      socket
        ..serverSends('friend:request', request)
        ..serverSends('friend:request', request);
      await pumpEventQueue();
      expect(data().incoming.map((r) => r.id), ['request-77']);
      expect(container.read(incomingRequestCountProvider), 1);

      socket
        ..serverSends('presence:update', {'userId': omar.id, 'status': 'ONLINE'})
        ..serverSends('friend:accepted', friendJson(omar, 'OFFLINE'));
      await pumpEventQueue();
      expect(data().friends.single.user.id, omar.id);
      expect(
        data().friends.single.presence,
        PresenceStatus.online,
        reason: 'a presence already known wins over the payload',
      );
      expect(data().outgoing.where((r) => r.id == requestId), isEmpty);
    });

    test('a malformed payload is ignored', () async {
      backend.friendsApi.befriend(nour, omar);
      await signIn();
      await container.read(friendsControllerProvider.future);
      final socket = await connect();

      socket
        ..serverSends('presence:update', {'userId': omar.id, 'status': 'DANCING'})
        ..serverSends('friend:request', {'id': 1});
      await pumpEventQueue();

      expect(data().friends.single.presence, PresenceStatus.offline);
      expect(data().incoming, isEmpty);
    });
  });

  group('actions', () {
    test('sendRequest adds an outgoing request, or makes friends when they had asked', () async {
      backend.friendsApi.request(omar, nour);
      await signIn();
      await container.read(friendsControllerProvider.future);

      final pending = await controller().sendRequest(salma.id);
      expect(pending, isA<FriendRequestPending>());
      expect(data().relationTo(salma.id), UserRelation.requestSent);

      final accepted = await controller().sendRequest(omar.id);
      expect(accepted, isA<FriendRequestAccepted>());
      expect(data().relationTo(omar.id), UserRelation.friend);
      expect(data().incoming, isEmpty);
      expect(backend.friendsApi.areFriends(nour, omar), isTrue);
    });

    test('accept, decline and cancel change the server and the lists', () async {
      final fromOmar = backend.friendsApi.request(omar, nour);
      final fromSalma = backend.friendsApi.request(salma, nour);
      final toKarim = backend.friendsApi.request(nour, karim);
      await signIn();
      await container.read(friendsControllerProvider.future);

      await controller().accept(fromOmar);
      await controller().decline(fromSalma);
      await controller().cancel(toKarim);

      expect(data().friends.single.user.id, omar.id);
      expect(data().incoming, isEmpty);
      expect(data().outgoing, isEmpty);
      expect(backend.friendsApi.hasRequest(salma, nour), isFalse);
      expect(backend.friendsApi.hasRequest(nour, karim), isFalse);
    });

    test('removeFriend drops the friend; a failure leaves the list as it was', () async {
      backend.friendsApi
        ..befriend(nour, omar)
        ..befriend(nour, salma);
      await signIn();
      await container.read(friendsControllerProvider.future);

      backend.failNext = const AppFailure(code: AppErrorCode.rateLimited, statusCode: 429);
      await expectLater(controller().removeFriend(omar.id), throwsA(isA<AppFailure>()));
      expect(data().friends, hasLength(2));

      await controller().removeFriend(omar.id);
      expect(data().friends.single.user.id, salma.id);
      expect(backend.friendsApi.areFriends(nour, omar), isFalse);
    });

    test('signing out empties the lists', () async {
      backend.friendsApi.befriend(nour, omar);
      await signIn();
      await container.read(friendsControllerProvider.future);

      await container.read(sessionControllerProvider.notifier).signOut();

      expect((await container.read(friendsControllerProvider.future)).friends, isEmpty);
    });
  });

  group('realtime link', () {
    test('connects once an onboarded player is signed in and disconnects on sign-out', () async {
      container.read(realtimeLinkProvider);
      await pumpEventQueue();
      expect(backend.sockets.sockets, isEmpty);

      await signIn();
      await pumpEventQueue();
      final socket = backend.sockets.last;
      expect(socket.connectCalled, isTrue);

      await container.read(sessionControllerProvider.notifier).signOut();
      expect(socket.disposed, isTrue);
    });

    test('stays offline while the player still has to pick a username', () async {
      backend.seed(email: 'new@lamma.example', password: 'pw');
      container.read(realtimeLinkProvider);
      await signIn('new@lamma.example');
      await pumpEventQueue();

      expect(backend.sockets.sockets, isEmpty);
    });

    test('signing in as someone else reconnects', () async {
      container.read(realtimeLinkProvider);
      await signIn();
      await pumpEventQueue();
      final first = backend.sockets.last;

      await signIn('omar@lamma.example');
      await pumpEventQueue();

      expect(first.disposed, isTrue);
      expect(
        backend.sockets.sockets.where((s) => s.url.path != '/rooms' && s.url.path != '/match'),
        hasLength(2),
      );
    });
  });
}
