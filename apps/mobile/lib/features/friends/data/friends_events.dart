import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

/// Server events on the main namespace for a player's own connections
/// (`PresenceServerEvent` and `FriendEvent` in `packages/shared`). The client never emits them.
abstract final class FriendsEvents {
  /// One friend's status changed.
  static const presenceUpdate = RealtimeEvent<PresenceUpdate>(
    'presence:update',
    encode: _encodeUpdate,
    decode: PresenceUpdate.fromJson,
  );

  /// The status of every friend, sent once to each new connection.
  static const presenceSnapshot = RealtimeEvent<List<PresenceUpdate>>(
    'presence:snapshot',
    encode: _encodeSnapshot,
    decode: _decodeSnapshot,
  );

  /// Someone asked to be your friend (direction `INCOMING`).
  static const friendRequest = RealtimeEvent<FriendRequest>(
    'friend:request',
    encode: _unsupported,
    decode: FriendRequest.fromJson,
  );

  /// A request of yours was accepted: the new friend.
  static const friendAccepted = RealtimeEvent<Friend>(
    'friend:accepted',
    encode: _unsupported,
    decode: Friend.fromJson,
  );
}

Object? _encodeUpdate(PresenceUpdate update) => update.toJson();

Object? _encodeSnapshot(List<PresenceUpdate> friends) => {
  'friends': [for (final update in friends) update.toJson()],
};

List<PresenceUpdate> _decodeSnapshot(Object? json) {
  final map = json! as Map<String, dynamic>;
  return [for (final item in map['friends'] as List<Object?>) PresenceUpdate.fromJson(item)];
}

Never _unsupported(Object? _) => throw UnsupportedError('Server-only event');
