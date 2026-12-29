import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/env.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/features/match/data/match_events.dart';

/// The `/match` URL of [apiUrl]: Socket.IO reads the namespace from the path.
Uri matchSocketUrl(String apiUrl) => Uri.parse(apiUrl).replace(path: matchNamespace);

/// The table's socket connection (namespace `/match`). It opens and closes with the others
/// (`realtimeLinkProvider`); the server only sends a match to a socket that joined it.
final matchRealtimeClientProvider = Provider<RealtimeClient>((ref) {
  final client = RealtimeClient(
    url: matchSocketUrl(Env.apiUrl),
    readToken: ref.watch(accessTokenReaderProvider),
    socketFactory: ref.watch(realtimeSocketFactoryProvider),
    games: ref.watch(declaredGamesProvider),
  );
  ref.onDispose(client.dispose);
  return client;
});
