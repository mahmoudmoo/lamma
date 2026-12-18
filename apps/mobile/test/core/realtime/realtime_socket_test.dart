import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/realtime/realtime_socket.dart';

void main() {
  // autoConnect is off, so nothing here opens a network connection.
  test('the socket_io_client adapter registers handlers and is disposable offline', () {
    final socket =
        SocketIoRealtimeSocket(Uri.parse('http://localhost:1'), {'token': 't'})
          ..onConnect(() {})
          ..onDisconnect((_) {})
          ..onConnectError((_) {})
          ..on('event', (_) {})
          ..emit('event', {'a': 1});

    expect(socket.disconnect, returnsNormally);
    expect(socket.dispose, returnsNormally);
  });
}
