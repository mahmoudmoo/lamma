import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/env.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/features/rooms/data/rooms_events.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// The `/rooms` URL of [apiUrl]: Socket.IO reads the namespace from the path.
Uri roomsSocketUrl(String apiUrl) => Uri.parse(apiUrl).replace(path: roomsNamespace);

/// The lobby's own socket connection (namespace `/rooms`). It stays open while an onboarded player
/// is signed in, like the main one (`realtimeLinkProvider` connects both), because invitations
/// and kicks arrive on it.
final roomsRealtimeClientProvider = Provider<RealtimeClient>((ref) {
  final client = RealtimeClient(
    url: roomsSocketUrl(Env.apiUrl),
    readToken: ref.watch(accessTokenReaderProvider),
    socketFactory: ref.watch(realtimeSocketFactoryProvider),
    games: ref.watch(declaredGamesProvider),
  );
  ref.onDispose(client.dispose);
  return client;
});

/// Sends lobby events and reads their acks.
class RoomsSocket {
  RoomsSocket(this.client);

  final RealtimeClient client;

  /// Sends [event] once connected and returns the lobby the server answered with.
  /// Throws `AppFailure` with the server's error code when it refused.
  Future<LobbyState?> send<T>(RealtimeEvent<T> event, T payload) async {
    await client.whenConnected();
    return decodeRoomAck(await client.request(event, payload));
  }
}

final roomsSocketProvider = Provider<RoomsSocket>(
  (ref) => RoomsSocket(ref.watch(roomsRealtimeClientProvider)),
);
