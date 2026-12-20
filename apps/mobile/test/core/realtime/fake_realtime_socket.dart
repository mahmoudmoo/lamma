import 'dart:async';

import 'package:lamma/core/realtime/realtime_socket.dart';

/// Scriptable [RealtimeSocket]: tests drive the server side with [serverConnect],
/// [serverDisconnect], [serverRejects] and [serverSends].
class FakeRealtimeSocket implements RealtimeSocket {
  FakeRealtimeSocket(this.url, this.auth);

  final Uri url;
  final Map<String, Object?> auth;

  final emitted = <(String, Object?)>[];

  /// Answers `emitWithAck`: returns the ack, or [noAnswer] to leave the request hanging.
  Object? Function(String event, Object? data)? onRequest;

  /// Acks that [onRequest] chose not to answer yet, in order.
  final pendingAcks = <(String, Object?, void Function(Object?))>[];

  static const noAnswer = Object();
  final _handlers = <String, void Function(Object?)>{};
  late void Function() _onConnect;
  late void Function(String) _onDisconnect;
  late void Function(Object?) _onConnectError;

  bool connectCalled = false;
  bool disconnectCalled = false;
  bool disposed = false;

  @override
  void connect() => connectCalled = true;

  @override
  void disconnect() => disconnectCalled = true;

  @override
  void dispose() => disposed = true;

  @override
  void emit(String event, Object? data) => emitted.add((event, data));

  @override
  void emitWithAck(String event, Object? data, void Function(Object? ack) onAck) {
    emitted.add((event, data));
    final answer = onRequest == null ? noAnswer : onRequest!(event, data);
    if (identical(answer, noAnswer)) {
      pendingAcks.add((event, data, onAck));
    } else {
      // Socket.IO delivers acks asynchronously.
      scheduleMicrotask(() => onAck(answer));
    }
  }

  @override
  void on(String event, void Function(Object? data) handler) => _handlers[event] = handler;

  @override
  void onConnect(void Function() handler) => _onConnect = handler;

  @override
  void onDisconnect(void Function(String reason) handler) => _onDisconnect = handler;

  @override
  void onConnectError(void Function(Object? error) handler) => _onConnectError = handler;

  void serverConnect() => _onConnect();

  void serverDisconnect([String reason = 'transport close']) => _onDisconnect(reason);

  void serverRejects([Object? error = 'UNAUTHORIZED']) => _onConnectError(error);

  void serverSends(String event, Object? data) => _handlers[event]?.call(data);
}

/// Records every socket a client creates.
class FakeSocketFactory {
  FakeSocketFactory({this.onCreate});

  /// Called with each new socket, before the client registers its handlers.
  final void Function(FakeRealtimeSocket socket)? onCreate;

  final sockets = <FakeRealtimeSocket>[];

  /// The newest socket of the main namespace (not the lobby's `/rooms` or the table's `/match`).
  FakeRealtimeSocket get last =>
      sockets.lastWhere((socket) => socket.url.path != '/rooms' && socket.url.path != '/match');

  /// The newest `/rooms` socket.
  FakeRealtimeSocket get lastRooms => sockets.lastWhere((socket) => socket.url.path == '/rooms');

  /// The newest `/match` socket.
  FakeRealtimeSocket get lastMatch => sockets.lastWhere((socket) => socket.url.path == '/match');

  RealtimeSocket call(Uri url, Map<String, Object?> auth) {
    final socket = FakeRealtimeSocket(url, auth);
    sockets.add(socket);
    onCreate?.call(socket);
    return socket;
  }
}
