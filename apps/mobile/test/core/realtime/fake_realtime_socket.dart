import 'package:lamma/core/realtime/realtime_socket.dart';

/// Scriptable [RealtimeSocket]: tests drive the server side with [serverConnect],
/// [serverDisconnect], [serverRejects] and [serverSends].
class FakeRealtimeSocket implements RealtimeSocket {
  FakeRealtimeSocket(this.url, this.auth);

  final Uri url;
  final Map<String, Object?> auth;

  final emitted = <(String, Object?)>[];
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
  final sockets = <FakeRealtimeSocket>[];

  FakeRealtimeSocket get last => sockets.last;

  RealtimeSocket call(Uri url, Map<String, Object?> auth) {
    final socket = FakeRealtimeSocket(url, auth);
    sockets.add(socket);
    return socket;
  }
}
