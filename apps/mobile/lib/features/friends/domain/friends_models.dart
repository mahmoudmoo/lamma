import 'package:flutter/foundation.dart';

/// Where a friend is (`PresenceStatus` in `packages/shared/src/friends.ts`).
enum PresenceStatus {
  online('ONLINE'),
  inRoom('IN_ROOM'),
  inMatch('IN_MATCH'),
  offline('OFFLINE');

  const PresenceStatus(this.wireValue);

  final String wireValue;

  /// Connected in any way: online, in a lobby or playing.
  bool get isPresent => this != offline;

  /// Waiting in a lobby or playing (the gold dot in the prototype).
  bool get isBusy => this == inRoom || this == inMatch;

  /// Throws [FormatException] for a value the API does not send.
  static PresenceStatus fromWire(Object? value) {
    for (final status in values) {
      if (status.wireValue == value) return status;
    }
    throw FormatException('Unknown presence status: $value');
  }
}

/// How a search result relates to the player who searched (`UserRelation`).
enum UserRelation {
  none('NONE'),
  friend('FRIEND'),
  requestSent('REQUEST_SENT'),
  requestReceived('REQUEST_RECEIVED');

  const UserRelation(this.wireValue);

  final String wireValue;

  static UserRelation fromWire(Object? value) {
    for (final relation in values) {
      if (relation.wireValue == value) return relation;
    }
    throw FormatException('Unknown relation: $value');
  }
}

/// The fields anyone signed in may see about another player (`PublicUserSchema`). Never an email.
@immutable
class PublicUser {
  const PublicUser({
    required this.id,
    required this.username,
    required this.displayName,
    this.avatarUrl,
  });

  factory PublicUser.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return PublicUser(
      id: map['id'] as String,
      username: map['username'] as String,
      displayName: map['displayName'] as String,
      avatarUrl: map['avatarUrl'] as String?,
    );
  }

  final String id;
  final String username;
  final String displayName;
  final String? avatarUrl;

  @override
  bool operator ==(Object other) =>
      other is PublicUser &&
      other.id == id &&
      other.username == username &&
      other.displayName == displayName &&
      other.avatarUrl == avatarUrl;

  @override
  int get hashCode => Object.hash(id, username, displayName, avatarUrl);
}

/// One result of `GET /users/search`.
@immutable
class UserSearchResult {
  const UserSearchResult({required this.user, required this.relation});

  factory UserSearchResult.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return UserSearchResult(
      user: PublicUser.fromJson(map),
      relation: UserRelation.fromWire(map['relation']),
    );
  }

  final PublicUser user;
  final UserRelation relation;
}

/// One entry of `GET /friends`.
@immutable
class Friend {
  const Friend({required this.user, required this.since, required this.presence});

  factory Friend.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return Friend(
      user: PublicUser.fromJson(map),
      since: DateTime.parse(map['since'] as String),
      presence: PresenceStatus.fromWire(map['presence']),
    );
  }

  final PublicUser user;
  final DateTime since;
  final PresenceStatus presence;

  Friend withPresence(PresenceStatus status) => Friend(user: user, since: since, presence: status);

  @override
  bool operator ==(Object other) =>
      other is Friend && other.user == user && other.since == since && other.presence == presence;

  @override
  int get hashCode => Object.hash(user, since, presence);
}

enum FriendRequestDirection { incoming, outgoing }

/// A pending friend request seen by one of its two players; [user] is the other player.
@immutable
class FriendRequest {
  const FriendRequest({
    required this.id,
    required this.direction,
    required this.user,
    required this.createdAt,
  });

  factory FriendRequest.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    final direction = switch (map['direction']) {
      'INCOMING' => FriendRequestDirection.incoming,
      'OUTGOING' => FriendRequestDirection.outgoing,
      final Object? other => throw FormatException('Unknown direction: $other'),
    };
    return FriendRequest(
      id: map['id'] as String,
      direction: direction,
      user: PublicUser.fromJson(map['user']),
      createdAt: DateTime.parse(map['createdAt'] as String),
    );
  }

  final String id;
  final FriendRequestDirection direction;
  final PublicUser user;
  final DateTime createdAt;
}

/// Answer of `POST /friend-requests`: still pending, or an instant friendship when the other
/// player had already asked.
sealed class SendFriendRequestResult {
  const SendFriendRequestResult();

  factory SendFriendRequestResult.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return switch (map['status']) {
      'PENDING' => FriendRequestPending(FriendRequest.fromJson(map['request'])),
      'ACCEPTED' => FriendRequestAccepted(Friend.fromJson(map['friend'])),
      final Object? other => throw FormatException('Unknown status: $other'),
    };
  }
}

class FriendRequestPending extends SendFriendRequestResult {
  const FriendRequestPending(this.request);

  final FriendRequest request;
}

class FriendRequestAccepted extends SendFriendRequestResult {
  const FriendRequestAccepted(this.friend);

  final Friend friend;
}

/// One friend's status (`presence:update`, and each entry of `presence:snapshot`).
@immutable
class PresenceUpdate {
  const PresenceUpdate({required this.userId, required this.status});

  factory PresenceUpdate.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return PresenceUpdate(
      userId: map['userId'] as String,
      status: PresenceStatus.fromWire(map['status']),
    );
  }

  final String userId;
  final PresenceStatus status;

  Map<String, Object?> toJson() => {'userId': userId, 'status': status.wireValue};
}
