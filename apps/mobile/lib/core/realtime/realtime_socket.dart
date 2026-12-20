import 'package:socket_io_client/socket_io_client.dart' as io;

/// The few Socket.IO operations `RealtimeClient` needs. A seam so the client's reconnect logic is
/// unit-tested against a fake instead of a server.
abstract interface class RealtimeSocket {
  void connect();

  void disconnect();

  /// Releases the socket and its handlers; it is never reused.
  void dispose();

  void emit(String event, Object? data);

  /// Sends [data] as [event] and calls [onAck] with the server's acknowledgement.
  void emitWithAck(String event, Object? data, void Function(Object? ack) onAck);

  void on(String event, void Function(Object? data) handler);

  void onConnect(void Function() handler);

  /// [handler] receives Socket.IO's reason (`io client disconnect`, `transport close`, …).
  void onDisconnect(void Function(String reason) handler);

  void onConnectError(void Function(Object? error) handler);
}

/// Creates a socket for [url] whose handshake carries [auth].
typedef RealtimeSocketFactory = RealtimeSocket Function(Uri url, Map<String, Object?> auth);

/// [RealtimeSocket] over `socket_io_client`.
///
/// Built-in reconnection is off on purpose: `RealtimeClient` owns reconnecting so it can read a
/// fresh access token for every attempt (the handshake `auth` is fixed per socket) and expose a
/// single connection-state stream. WebSocket only: no long-polling fallback to keep sticky
/// sessions out of the deployment.
class SocketIoRealtimeSocket implements RealtimeSocket {
  SocketIoRealtimeSocket(Uri url, Map<String, Object?> auth)
    : _socket = io.io(
        url.toString(),
        io.OptionBuilder()
            .setTransports(['websocket'])
            .disableAutoConnect()
            .disableReconnection()
            .enableForceNew()
            .setAuth(auth)
            .build(),
      );

  final io.Socket _socket;

  @override
  void connect() => _socket.connect();

  @override
  void disconnect() => _socket.disconnect();

  @override
  void dispose() => _socket.dispose();

  @override
  void emit(String event, Object? data) => _socket.emit(event, data);

  @override
  void emitWithAck(String event, Object? data, void Function(Object? ack) onAck) =>
      _socket.emitWithAck(event, data, ack: onAck);

  @override
  void on(String event, void Function(Object? data) handler) => _socket.on(event, handler);

  @override
  void onConnect(void Function() handler) => _socket.onConnect((_) => handler());

  @override
  void onDisconnect(void Function(String reason) handler) =>
      _socket.onDisconnect((reason) => handler('$reason'));

  @override
  void onConnectError(void Function(Object? error) handler) => _socket.onConnectError(handler);
}
