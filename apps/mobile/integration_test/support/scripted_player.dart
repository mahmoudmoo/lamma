import 'package:dio/dio.dart';
import 'package:lamma/core/env.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/core/realtime/realtime_socket.dart';
import 'package:lamma/features/auth/data/account_api.dart';
import 'package:lamma/features/auth/data/auth_api.dart';
import 'package:lamma/features/auth/domain/me.dart';
import 'package:lamma/features/friends/data/friends_api.dart';
import 'package:lamma/features/rooms/application/rooms_connection.dart';
import 'package:lamma/features/rules/data/rules_api.dart';
import 'package:lamma/features/stickers/data/stickers_api.dart';

/// A second player the journey drives in code, against the same real API: signs up through REST
/// and plays the lobby over its own `/rooms` socket, using the app's own API classes.
class ScriptedPlayer {
  ScriptedPlayer._(this.session, this.me, this._client);

  final AuthSession session;
  final Me me;
  final ApiClient _client;
  RealtimeClient? _rooms;

  /// Signs up a new account with [username] and finishes onboarding.
  static Future<ScriptedPlayer> signUp({
    required String email,
    required String username,
    required String displayName,
    String password = 'a-long-test-password',
  }) async {
    final session = await AuthApi(
      ApiClient.create(baseUrl: Env.apiUrl),
    ).register(email: email, password: password);
    final client = ApiClient.create(
      baseUrl: Env.apiUrl,
      authInterceptors: [
        InterceptorsWrapper(
          onRequest: (options, handler) {
            options.headers['authorization'] = 'Bearer ${session.accessToken}';
            handler.next(options);
          },
        ),
      ],
    );
    final me = await AccountApi(client).updateProfile(username: username, displayName: displayName);
    return ScriptedPlayer._(session, me, client);
  }

  FriendsApi get friends => FriendsApi(_client);

  RulesApi get rules => RulesApi(_client);

  StickersApi get stickers => StickersApi(_client);

  /// The lobby socket, connected.
  Future<RoomsSocket> rooms() async {
    final client =
        _rooms ??= RealtimeClient(
          url: roomsSocketUrl(Env.apiUrl),
          readToken: ({expired}) async => session.accessToken,
          socketFactory: SocketIoRealtimeSocket.new,
        );
    await client.connect();
    await client.whenConnected();
    return RoomsSocket(client);
  }

  Future<void> dispose() async {
    await _rooms?.dispose();
    _client.close();
  }
}
