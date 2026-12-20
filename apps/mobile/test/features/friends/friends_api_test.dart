import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/friends/data/friends_api.dart';
import 'package:lamma/features/friends/data/friends_events.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

/// Answers each request with the body registered for `METHOD path`, recording the requests.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.bodies);

  final Map<String, (int, Object?)> bodies;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = bodies['${options.method} ${options.path}'] ?? (204, null);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const Map<String, Object?> _karim = {
  'id': 'u2',
  'username': 'karim',
  'displayName': 'Karim',
  'avatarUrl': 'https://cdn.example/k.webp',
};
const Map<String, Object?> _friend = {
  ..._karim,
  'since': '2026-12-01T10:00:00.000Z',
  'presence': 'IN_MATCH',
};
const Map<String, Object?> _request = {
  'id': 'r1',
  'direction': 'OUTGOING',
  'user': _karim,
  'createdAt': '2026-12-18T09:00:00.000Z',
};

void main() {
  late _Adapter adapter;
  late FriendsApi api;

  setUp(() {
    adapter = _Adapter({
      'GET /users/search': (
        200,
        [
          {..._karim, 'relation': 'REQUEST_RECEIVED'},
        ],
      ),
      'GET /friends': (200, [_friend]),
      'GET /friend-requests': (200, [_request]),
      'POST /friend-requests': (201, {'status': 'PENDING', 'request': _request}),
      'POST /friend-requests/r%2F1/accept': (200, _friend),
    });
    api = FriendsApi(ApiClient.create(baseUrl: 'http://api.test', adapter: adapter));
  });

  test('search sends the prefix and decodes the relation', () async {
    final results = await api.search('ka');

    expect(adapter.requests.single.queryParameters, {'q': 'ka'});
    expect(results.single.user.username, 'karim');
    expect(results.single.user.avatarUrl, 'https://cdn.example/k.webp');
    expect(results.single.relation, UserRelation.requestReceived);
  });

  test('friends and requests decode their payloads', () async {
    final friends = await api.friends();
    final outgoing = await api.requests(FriendRequestDirection.outgoing);

    expect(friends.single.presence, PresenceStatus.inMatch);
    expect(friends.single.since, DateTime.utc(2026, 12, 1, 10));
    expect(adapter.requests[1].queryParameters, {'box': 'outgoing'});
    expect(outgoing.single.direction, FriendRequestDirection.outgoing);
    expect(outgoing.single.user.id, 'u2');
  });

  test('every action hits its endpoint, with ids encoded', () async {
    final sent = await api.sendRequest('u2');
    final accepted = await api.accept('r/1');
    await api.decline('r1');
    await api.cancel('r1');
    await api.removeFriend('u2');

    expect(sent, isA<FriendRequestPending>());
    expect(accepted.user.displayName, 'Karim');
    expect(adapter.requests.first.data, {'toUserId': 'u2'});
    expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
      'POST /friend-requests',
      'POST /friend-requests/r%2F1/accept',
      'POST /friend-requests/r1/decline',
      'DELETE /friend-requests/r1',
      'DELETE /friends/u2',
    ]);
  });

  group('models', () {
    test('wire values round-trip and unknown ones are rejected', () {
      for (final status in PresenceStatus.values) {
        expect(PresenceStatus.fromWire(status.wireValue), status);
      }
      for (final relation in UserRelation.values) {
        expect(UserRelation.fromWire(relation.wireValue), relation);
      }
      expect(() => PresenceStatus.fromWire('AWAY'), throwsFormatException);
      expect(() => UserRelation.fromWire(null), throwsFormatException);
      expect(PresenceStatus.offline.isPresent, isFalse);
      expect(PresenceStatus.inRoom.isBusy, isTrue);
      expect(PresenceStatus.online.isBusy, isFalse);
    });

    test('an accepted send decodes the friend; unknown shapes are rejected', () {
      final accepted = SendFriendRequestResult.fromJson({'status': 'ACCEPTED', 'friend': _friend});
      expect((accepted as FriendRequestAccepted).friend.user.id, 'u2');
      expect(
        () => SendFriendRequestResult.fromJson(const {'status': 'MAYBE'}),
        throwsFormatException,
      );
      expect(
        () => FriendRequest.fromJson(Map.of(_request)..['direction'] = 'SIDEWAYS'),
        throwsFormatException,
      );
    });

    test('equality covers every field', () {
      final a = Friend.fromJson(_friend);
      final b = Friend.fromJson(_friend);
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a.withPresence(PresenceStatus.online), isNot(a));
      expect(PublicUser.fromJson(_karim), a.user);
    });

    test('presence events decode and encode', () {
      final update = FriendsEvents.presenceUpdate.decode({'userId': 'u2', 'status': 'ONLINE'});
      expect(update.status, PresenceStatus.online);
      expect(FriendsEvents.presenceUpdate.encode(update), {'userId': 'u2', 'status': 'ONLINE'});

      final snapshot = FriendsEvents.presenceSnapshot.decode({
        'friends': [
          {'userId': 'u2', 'status': 'IN_ROOM'},
        ],
      });
      expect(snapshot.single.status, PresenceStatus.inRoom);
      expect(FriendsEvents.presenceSnapshot.encode(snapshot), {
        'friends': [
          {'userId': 'u2', 'status': 'IN_ROOM'},
        ],
      });
      expect(FriendsEvents.friendAccepted.decode(_friend).presence, PresenceStatus.inMatch);
      expect(FriendsEvents.friendRequest.decode(_request).id, 'r1');
      expect(
        () => FriendsEvents.friendRequest.encode(FriendsEvents.friendRequest.decode(_request)),
        throwsUnsupportedError,
      );
      expect(
        () => FriendsEvents.friendAccepted.encode(Friend.fromJson(_friend)),
        throwsUnsupportedError,
      );
    });
  });
}
