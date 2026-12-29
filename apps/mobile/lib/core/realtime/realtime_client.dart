import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/env.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/backoff.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/core/realtime/realtime_socket.dart';

/// Connection state shown by the UI (e.g. the table's "reconnecting" banner, Standards §11).
enum RealtimeStatus {
  /// Not connected and not trying (never started, or [RealtimeClient.disconnect] was called).
  disconnected,

  /// First connection attempt in progress.
  connecting,

  /// Handshake accepted; events flow.
  connected,

  /// The connection dropped or was refused; the next attempt is scheduled with backoff.
  reconnecting,
}

/// Reads the current access token for the socket handshake; `null` when signed out. [expired] is
/// the token the server last refused as expired: when it is still the current one, it is refreshed.
typedef AccessTokenReader = Future<String?> Function({String? expired});

/// The app's single Socket.IO connection to the API.
///
/// - Authenticates in the handshake (`auth.token`), never in event payloads: the server takes the
///   user id from the verified token only (Standards §10). The token is read again for every
///   attempt, so a reconnect after an access-token refresh uses the new one. When the server says
///   the token expired, the next attempt asks for a fresh one: a long match makes no REST call
///   whose 401 would refresh it.
/// - Reconnects on any drop it did not ask for, with [Backoff] (exponential, capped, jittered).
/// - `on` streams survive reconnects: handlers are re-attached to each new socket.
/// - `emit` fails fast with [AppErrorCode.network] while disconnected instead of buffering:
///   a queued game intent replayed later could act on a game state the player never saw.
class RealtimeClient {
  RealtimeClient({
    required this.url,
    required AccessTokenReader readToken,
    required RealtimeSocketFactory socketFactory,
    Backoff backoff = const Backoff(),
    Random? random,
    List<GameType> games = const [],
  }) : _games = games,
       _readToken = readToken,
       _socketFactory = socketFactory,
       _backoff = backoff,
       _random = random ?? Random();

  final Uri url;

  /// Sent with the token in the handshake (`auth.games`): what this app has a table for.
  final List<GameType> _games;
  final AccessTokenReader _readToken;
  final RealtimeSocketFactory _socketFactory;
  final Backoff _backoff;
  final Random _random;

  final _statusController = StreamController<RealtimeStatus>.broadcast();
  final _eventControllers = <String, StreamController<Object?>>{};

  RealtimeStatus _status = RealtimeStatus.disconnected;
  RealtimeSocket? _socket;
  Timer? _retryTimer;
  int _attempt = 0;
  bool _wanted = false;
  bool _disposed = false;

  /// Bumped by every connect/disconnect so an attempt still reading its token can tell it is stale.
  int _generation = 0;

  /// The token the server refused as expired, for the next attempt.
  String? _expiredToken;

  /// Sent before the server drops a socket whose token ran out (`AUTH_EXPIRED_EVENT`).
  static const _authExpiredEvent = 'auth:expired';

  /// The refusal of a handshake with an expired token (`SocketAuthError.AUTH_EXPIRED`).
  static const _authExpiredError = 'AUTH_EXPIRED';

  /// Socket.IO's reason when the client itself closed the connection.
  static const _clientDisconnectReason = 'io client disconnect';

  /// The current connection state.
  RealtimeStatus get status => _status;

  /// Every change of [status] (not replayed: read [status] for the current value).
  Stream<RealtimeStatus> get statusChanges => _statusController.stream;

  /// Number of the next reconnect attempt (0 after a successful connection). For diagnostics.
  int get attempt => _attempt;

  /// Starts connecting; a no-op when already connected or trying.
  Future<void> connect() async {
    _ensureNotDisposed();
    if (_wanted) return;
    _wanted = true;
    _generation++;
    _attempt = 0;
    _setStatus(RealtimeStatus.connecting);
    await _open();
  }

  /// Closes the connection and stops reconnecting.
  void disconnect() {
    _wanted = false;
    _generation++;
    _retryTimer?.cancel();
    _retryTimer = null;
    _closeSocket(notifyServer: true);
    _setStatus(RealtimeStatus.disconnected);
  }

  /// Sends [payload] as [event]. Throws [AppFailure] ([AppErrorCode.network]) when not connected.
  void emit<T>(RealtimeEvent<T> event, T payload) {
    final socket = _socket;
    if (_status != RealtimeStatus.connected || socket == null) {
      throw AppFailure(code: AppErrorCode.network, message: 'Not connected: ${event.name}');
    }
    socket.emit(event.name, event.encode(payload));
  }

  /// Sends [payload] as [event] and returns the server's acknowledgement (raw JSON).
  ///
  /// Throws [AppFailure] ([AppErrorCode.network]) when not connected, or when no answer came
  /// within [timeout] (the connection dropped or the server is stuck): the caller can't know
  /// whether the server acted, so it should reload the state it shows.
  Future<Object?> request<T>(
    RealtimeEvent<T> event,
    T payload, {
    Duration timeout = const Duration(seconds: 10),
  }) {
    final socket = _socket;
    if (_status != RealtimeStatus.connected || socket == null) {
      return Future.error(
        AppFailure(code: AppErrorCode.network, message: 'Not connected: ${event.name}'),
      );
    }
    final answer = Completer<Object?>();
    socket.emitWithAck(event.name, event.encode(payload), (ack) {
      if (!answer.isCompleted) answer.complete(ack);
    });
    return answer.future.timeout(
      timeout,
      onTimeout:
          () => throw AppFailure(code: AppErrorCode.network, message: 'No answer: ${event.name}'),
    );
  }

  /// Completes once [status] is [RealtimeStatus.connected] (at once when it already is). Throws
  /// [AppFailure] ([AppErrorCode.network]) after [timeout].
  Future<void> whenConnected({Duration timeout = const Duration(seconds: 15)}) async {
    if (_status == RealtimeStatus.connected) return;
    await statusChanges
        .firstWhere((status) => status == RealtimeStatus.connected)
        .timeout(
          timeout,
          onTimeout: () => throw const AppFailure(code: AppErrorCode.network, message: 'Offline'),
        );
  }

  /// Payloads of [event] from the server, across reconnects. A payload that does not decode is
  /// delivered as an [AppFailure] ([AppErrorCode.unknown]) error instead of crashing listeners.
  Stream<T> on<T>(RealtimeEvent<T> event) {
    _ensureNotDisposed();
    final controller = _eventControllers.putIfAbsent(event.name, () {
      final created = StreamController<Object?>.broadcast();
      _socket?.on(event.name, created.add);
      return created;
    });
    return controller.stream.transform(
      StreamTransformer<Object?, T>.fromHandlers(
        handleData: (json, sink) {
          try {
            sink.add(event.decode(json));
            // A malformed payload is a contract break with the server; report it typed.
            // ignore: avoid_catching_errors
          } on TypeError catch (error) {
            sink.addError(_badPayload(event.name, error));
          } on FormatException catch (error) {
            sink.addError(_badPayload(event.name, error));
          }
        },
      ),
    );
  }

  /// Disconnects and closes every stream. The client cannot be used afterwards.
  Future<void> dispose() async {
    if (_disposed) return;
    disconnect();
    _disposed = true;
    await _statusController.close();
    for (final controller in _eventControllers.values) {
      await controller.close();
    }
    _eventControllers.clear();
  }

  Future<void> _open() async {
    final generation = _generation;
    final token = await _readToken(expired: _expiredToken);
    // disconnect(), a new connect() or dispose() may have run while the token was being read.
    if (generation != _generation || !_wanted || _disposed) return;

    final socket = _socketFactory(url, {
      if (token != null) 'token': token,
      if (_games.isNotEmpty) 'games': [for (final game in _games) game.wire],
    });
    _socket = socket;
    socket
      ..onConnect(() {
        if (!identical(_socket, socket)) return;
        _attempt = 0;
        _setStatus(RealtimeStatus.connected);
      })
      ..onDisconnect((reason) {
        if (!identical(_socket, socket) || reason == _clientDisconnectReason) return;
        _scheduleReconnect();
      })
      ..on(_authExpiredEvent, (_) => _expiredToken = token)
      ..onConnectError((error) {
        if (!identical(_socket, socket)) return;
        // The error is `{message: AUTH_EXPIRED}`, or anything at all when the server is unreachable.
        if ('$error'.contains(_authExpiredError)) _expiredToken = token;
        _scheduleReconnect();
      });
    for (final MapEntry(key: name, value: controller) in _eventControllers.entries) {
      socket.on(name, controller.add);
    }
    socket.connect();
  }

  void _scheduleReconnect() {
    if (!_wanted || _retryTimer != null) return;
    _closeSocket(notifyServer: false);
    _setStatus(RealtimeStatus.reconnecting);
    final delay = _backoff.delayFor(_attempt, _random);
    _attempt++;
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      unawaited(_open());
    });
  }

  void _closeSocket({required bool notifyServer}) {
    final socket = _socket;
    _socket = null;
    if (socket == null) return;
    if (notifyServer) socket.disconnect();
    socket.dispose();
  }

  void _setStatus(RealtimeStatus next) {
    if (_status == next) return;
    _status = next;
    if (!_statusController.isClosed) _statusController.add(next);
  }

  void _ensureNotDisposed() {
    if (_disposed) throw StateError('RealtimeClient was disposed');
  }

  static AppFailure _badPayload(String name, Object error) =>
      AppFailure(code: AppErrorCode.unknown, message: 'Bad payload for $name: $error');
}

/// Token source for the socket handshake. Signed out (`null`) until the auth feature (LAM-49)
/// overrides it with the session's access token.
final accessTokenReaderProvider = Provider<AccessTokenReader>((ref) => ({expired}) async => null);

/// How sockets are created; tests override it with a fake.
final realtimeSocketFactoryProvider = Provider<RealtimeSocketFactory>(
  (ref) => SocketIoRealtimeSocket.new,
);

/// The app's shared realtime connection (not connected until a feature calls `connect`).
final realtimeClientProvider = Provider<RealtimeClient>((ref) {
  final client = RealtimeClient(
    url: Uri.parse(Env.apiUrl),
    readToken: ref.watch(accessTokenReaderProvider),
    socketFactory: ref.watch(realtimeSocketFactoryProvider),
    games: declaredGames,
  );
  ref.onDispose(client.dispose);
  return client;
});
