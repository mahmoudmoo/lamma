import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// The rooms REST API (LAM-57): open a room, join one by code, read a lobby, list invitations.
/// Everything that changes a lobby afterwards goes over the `/rooms` socket (`RoomsEvents`).
class RoomsApi {
  RoomsApi(this._client);

  final ApiClient _client;

  /// Opens a room with the caller as host in seat 0. 409 `ALREADY_IN_ROOM` while they sit in one.
  /// An Estimation room is asked for with no body, as before there was a second game.
  Future<CreatedRoom> create([GameType game = GameType.estimation]) => _client.post(
    '/rooms',
    body: game == GameType.estimation ? null : {'gameType': game.wire},
    decode: CreatedRoom.fromJson,
  );

  /// Takes a seat in the room [code] opens. 404 unknown code; 409 full, started or already in one.
  Future<LobbyState> joinByCode(String code) =>
      _client.post('/rooms/join', body: {'code': code}, decode: LobbyState.fromJson);

  /// The lobby of a room the caller sits in (404 otherwise).
  Future<LobbyState> get(String roomId) =>
      _client.get('/rooms/${Uri.encodeComponent(roomId)}', decode: LobbyState.fromJson);

  /// The open room the caller sits in, with the match it plays; null when none (Dec 31).
  Future<MyRoom?> mine() => _client.get('/rooms/mine', decode: MyRoom.fromJson);

  /// Pending invitations to lobbies that still take players, newest first.
  Future<List<RoomInvite>> invites() => _client.get(
    '/invites',
    decode: (json) => [for (final item in json! as List<Object?>) RoomInvite.fromJson(item)],
  );
}

final roomsApiProvider = Provider<RoomsApi>((ref) => RoomsApi(ref.watch(apiClientProvider)));
