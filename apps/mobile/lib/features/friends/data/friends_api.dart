import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';

/// The friends API (LAM-51): username search, friend requests and the friends list. Goes through
/// the authenticated client, so the bearer token and refresh-on-401 apply.
class FriendsApi {
  FriendsApi(this._client);

  final ApiClient _client;

  /// Players whose username starts with [prefix] (at least 2 characters).
  Future<List<UserSearchResult>> search(String prefix) => _client.get(
    '/users/search',
    query: {'q': prefix},
    decode: (json) => [for (final item in json! as List<Object?>) UserSearchResult.fromJson(item)],
  );

  Future<List<Friend>> friends() => _client.get(
    '/friends',
    decode: (json) => [for (final item in json! as List<Object?>) Friend.fromJson(item)],
  );

  Future<List<FriendRequest>> requests(FriendRequestDirection box) => _client.get(
    '/friend-requests',
    query: {'box': box.name},
    decode: (json) => [for (final item in json! as List<Object?>) FriendRequest.fromJson(item)],
  );

  Future<SendFriendRequestResult> sendRequest(String toUserId) => _client.post(
    '/friend-requests',
    body: {'toUserId': toUserId},
    decode: SendFriendRequestResult.fromJson,
  );

  Future<Friend> accept(String requestId) => _client.post(
    '/friend-requests/${Uri.encodeComponent(requestId)}/accept',
    decode: Friend.fromJson,
  );

  Future<void> decline(String requestId) =>
      _client.post('/friend-requests/${Uri.encodeComponent(requestId)}/decline', decode: (_) {});

  /// Withdraws a request you sent.
  Future<void> cancel(String requestId) =>
      _client.delete('/friend-requests/${Uri.encodeComponent(requestId)}');

  Future<void> removeFriend(String userId) =>
      _client.delete('/friends/${Uri.encodeComponent(userId)}');
}

final friendsApiProvider = Provider<FriendsApi>((ref) => FriendsApi(ref.watch(apiClientProvider)));
