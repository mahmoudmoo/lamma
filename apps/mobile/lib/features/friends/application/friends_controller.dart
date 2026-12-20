import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/friends/data/friends_api.dart';
import 'package:lamma/features/friends/data/friends_events.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

/// The signed-in player's friends and pending requests, kept live by the socket.
@immutable
class FriendsData {
  const FriendsData({this.friends = const [], this.incoming = const [], this.outgoing = const []});

  /// Online friends first (playing, then in a lobby, then online), then offline; by name within.
  final List<Friend> friends;
  final List<FriendRequest> incoming;
  final List<FriendRequest> outgoing;

  /// Friends who are connected right now, for the home screen's strip.
  List<Friend> get present => [
    for (final friend in friends)
      if (friend.presence.isPresent) friend,
  ];

  /// How [userId] relates to the signed-in player, from this (live) data.
  UserRelation relationTo(String userId) {
    if (friends.any((friend) => friend.user.id == userId)) return UserRelation.friend;
    if (outgoing.any((request) => request.user.id == userId)) return UserRelation.requestSent;
    if (incoming.any((request) => request.user.id == userId)) return UserRelation.requestReceived;
    return UserRelation.none;
  }

  FriendsData copyWith({
    List<Friend>? friends,
    List<FriendRequest>? incoming,
    List<FriendRequest>? outgoing,
  }) => FriendsData(
    friends: friends != null ? sortFriends(friends) : this.friends,
    incoming: incoming ?? this.incoming,
    outgoing: outgoing ?? this.outgoing,
  );
}

/// Sort order of the friends list: present before offline, then by display name.
List<Friend> sortFriends(Iterable<Friend> friends) {
  int rank(PresenceStatus status) => switch (status) {
    PresenceStatus.online => 0,
    PresenceStatus.inRoom => 1,
    PresenceStatus.inMatch => 2,
    PresenceStatus.offline => 3,
  };
  return [...friends]..sort((a, b) {
    final byPresence = rank(a.presence).compareTo(rank(b.presence));
    if (byPresence != 0) return byPresence;
    return a.user.displayName.toLowerCase().compareTo(b.user.displayName.toLowerCase());
  });
}

/// Loads friends and requests once per signed-in player, then applies the socket's presence and
/// friend events to them, so the Friends screen and Home change without a refresh (LAM-52).
///
/// Actions throw `AppFailure` for the screen to show; the list only changes once the API agreed.
class FriendsController extends AsyncNotifier<FriendsData> {
  /// The latest presence per user from the socket. It can arrive before (or while) the lists load,
  /// so it is kept apart and applied over whatever the API returned.
  final _presence = <String, PresenceStatus>{};

  @override
  Future<FriendsData> build() async {
    final session = ref.watch(sessionControllerProvider);
    _presence.clear();
    if (!session.isSignedIn || session.needsOnboarding) return const FriendsData();

    final realtime = ref.watch(realtimeClientProvider);
    final subscriptions = <StreamSubscription<Object?>>[
      realtime.on(FriendsEvents.presenceSnapshot).listen(_onPresence, onError: _ignore),
      realtime
          .on(FriendsEvents.presenceUpdate)
          .listen((update) => _onPresence([update]), onError: _ignore),
      realtime.on(FriendsEvents.friendRequest).listen(_onRequest, onError: _ignore),
      realtime.on(FriendsEvents.friendAccepted).listen(_onAccepted, onError: _ignore),
    ];
    ref.onDispose(() {
      for (final subscription in subscriptions) {
        unawaited(subscription.cancel());
      }
    });

    final api = ref.read(friendsApiProvider);
    // Future.wait rethrows the first AppFailure as is (a record's `.wait` would wrap it).
    final results = await Future.wait<Object>([
      api.friends(),
      api.requests(FriendRequestDirection.incoming),
      api.requests(FriendRequestDirection.outgoing),
    ]);
    return FriendsData(
      incoming: results[1] as List<FriendRequest>,
      outgoing: results[2] as List<FriendRequest>,
    ).copyWith(friends: _live(results[0] as List<Friend>));
  }

  /// Loads everything again (pull to refresh, retry after an error).
  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  /// Sends a friend request to [userId]. When they had already asked, this makes you friends
  /// ([FriendRequestAccepted]).
  Future<SendFriendRequestResult> sendRequest(String userId) async {
    final result = await ref.read(friendsApiProvider).sendRequest(userId);
    _update(
      (data) => switch (result) {
        FriendRequestPending(:final request) => data.copyWith(
          outgoing: [request, ...data.outgoing.where((r) => r.id != request.id)],
        ),
        FriendRequestAccepted(:final friend) => _addFriend(data, friend),
      },
    );
    return result;
  }

  Future<void> accept(String requestId) async {
    final friend = await ref.read(friendsApiProvider).accept(requestId);
    _update((data) => _addFriend(data, friend));
  }

  Future<void> decline(String requestId) async {
    await ref.read(friendsApiProvider).decline(requestId);
    _update((data) => data.copyWith(incoming: _without(data.incoming, requestId)));
  }

  /// Withdraws a request you sent.
  Future<void> cancel(String requestId) async {
    await ref.read(friendsApiProvider).cancel(requestId);
    _update((data) => data.copyWith(outgoing: _without(data.outgoing, requestId)));
  }

  Future<void> removeFriend(String userId) async {
    await ref.read(friendsApiProvider).removeFriend(userId);
    _update((data) => data.copyWith(friends: [...data.friends.where((f) => f.user.id != userId)]));
  }

  void _onPresence(List<PresenceUpdate> updates) {
    for (final update in updates) {
      _presence[update.userId] = update.status;
    }
    _update((data) => data.copyWith(friends: _live(data.friends)));
  }

  void _onRequest(FriendRequest request) => _update(
    (data) => data.copyWith(incoming: [request, ...data.incoming.where((r) => r.id != request.id)]),
  );

  void _onAccepted(Friend friend) => _update((data) => _addFriend(data, friend));

  /// Adds [friend] (replacing an older entry) and drops any request between the two players.
  FriendsData _addFriend(FriendsData data, Friend friend) {
    final id = friend.user.id;
    final known = _presence[id];
    return data.copyWith(
      friends: [
        ...data.friends.where((f) => f.user.id != id),
        if (known != null) friend.withPresence(known) else friend,
      ],
      incoming: [...data.incoming.where((r) => r.user.id != id)],
      outgoing: [...data.outgoing.where((r) => r.user.id != id)],
    );
  }

  List<Friend> _live(List<Friend> friends) => [
    for (final friend in friends) friend.withPresence(_presence[friend.user.id] ?? friend.presence),
  ];

  /// Applies [change] to the loaded data; events that arrive before the first load are folded in
  /// by the load itself (presence) or by the API answer (requests), so they are dropped here.
  void _update(FriendsData Function(FriendsData data) change) {
    final data = state.valueOrNull;
    if (data == null) return;
    state = AsyncData(change(data));
  }

  static List<FriendRequest> _without(List<FriendRequest> requests, String id) => [
    ...requests.where((r) => r.id != id),
  ];

  /// A payload that does not decode is a contract break; the next load corrects the lists.
  static void _ignore(Object error) {}
}

final friendsControllerProvider = AsyncNotifierProvider<FriendsController, FriendsData>(
  FriendsController.new,
);

/// Number of friend requests waiting for an answer (the badge on the Friends tab).
final incomingRequestCountProvider = Provider<int>(
  (ref) => ref.watch(friendsControllerProvider).valueOrNull?.incoming.length ?? 0,
);
