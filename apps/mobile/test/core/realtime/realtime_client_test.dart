import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/realtime/backoff.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/core/realtime/realtime_event.dart';
import 'package:lamma/core/realtime/realtime_socket.dart';

import 'backoff_test.dart' show FixedRandom;
import 'fake_realtime_socket.dart';

/// A typed test event: `{ "n": int }` ↔ int.
final counter = RealtimeEvent<int>(
  'test:counter',
  encode: (n) => {'n': n},
  decode: (json) => (json! as Map<String, dynamic>)['n'] as int,
);

void main() {
  late FakeSocketFactory sockets;
  late List<String?> tokens;
  late int tokenReads;

  /// What the client passed as `expired` on each read.
  late List<String?> expiredTokens;

  RealtimeClient build({Backoff backoff = const Backoff()}) {
    tokenReads = 0;
    return RealtimeClient(
      url: Uri.parse('http://api.test'),
      readToken: ({expired}) async {
        expiredTokens.add(expired);
        return tokens[tokenReads++ % tokens.length];
      },
      socketFactory: sockets.call,
      backoff: backoff,
      // No jitter: delays are exactly half of each exponential step (250, 500, 1000 ms …).
      random: FixedRandom(0),
    );
  }

  setUp(() {
    sockets = FakeSocketFactory();
    tokens = ['token-1'];
    expiredTokens = [];
  });

  group('connect', () {
    test('connects with the token in the handshake and reports the states', () {
      fakeAsync((async) {
        final client = build();
        final states = <RealtimeStatus>[];
        client.statusChanges.listen(states.add);

        expect(client.status, RealtimeStatus.disconnected);
        unawaited(client.connect());
        async.flushMicrotasks();

        final socket = sockets.last;
        expect(socket.url, Uri.parse('http://api.test'));
        expect(socket.auth, {'token': 'token-1'});
        expect(socket.connectCalled, isTrue);
        expect(client.status, RealtimeStatus.connecting);

        socket.serverConnect();
        async.flushMicrotasks();
        expect(client.status, RealtimeStatus.connected);
        expect(states, [RealtimeStatus.connecting, RealtimeStatus.connected]);
      });
    });

    test('sends no token when signed out', () {
      fakeAsync((async) {
        tokens = [null];
        unawaited(build().connect());
        async.flushMicrotasks();
        expect(sockets.last.auth, isEmpty);
      });
    });

    test('a second connect while connecting or connected is a no-op', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        unawaited(client.connect());
        async.flushMicrotasks();
        expect(sockets.sockets, hasLength(1));
      });
    });
  });

  group('reconnect with backoff', () {
    test('a dropped connection reconnects after the backoff delay with a fresh token', () {
      fakeAsync((async) {
        tokens = ['token-1', 'token-2'];
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        final first =
            sockets.last
              ..serverConnect()
              ..serverDisconnect();
        expect(client.status, RealtimeStatus.reconnecting);
        expect(first.disposed, isTrue);
        expect(first.disconnectCalled, isFalse);

        async.elapse(const Duration(milliseconds: 249));
        expect(sockets.sockets, hasLength(1));
        async.elapse(const Duration(milliseconds: 1));
        expect(sockets.sockets, hasLength(2));
        expect(sockets.last.auth, {'token': 'token-2'});

        sockets.last.serverConnect();
        expect(client.status, RealtimeStatus.connected);
        expect(client.attempt, 0);
      });
    });

    test('a token that runs out while connected is refreshed for the next attempt', () {
      fakeAsync((async) {
        tokens = ['token-1', 'token-2'];
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last
          ..serverConnect()
          ..serverSends('auth:expired', null)
          ..serverDisconnect('io server disconnect');
        async.elapse(const Duration(seconds: 1));
        expect(expiredTokens, [null, 'token-1']);
        expect(sockets.last.auth, {'token': 'token-2'});
      });
    });

    test('a handshake refused for an expired token asks for a new one, any other does not', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last.serverRejects('xhr poll error');
        async.elapse(const Duration(seconds: 1));
        expect(expiredTokens, [null, null]);
        sockets.last.serverRejects({'message': 'AUTH_EXPIRED'});
        async.elapse(const Duration(seconds: 2));
        expect(expiredTokens, [null, null, 'token-1']);
      });
    });

    test('delays grow on consecutive failures and reset after a success', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();

        final created = <Duration>[];
        var last = async.elapsed;
        for (var i = 0; i < 4; i++) {
          sockets.last.serverRejects();
          final count = sockets.sockets.length;
          while (sockets.sockets.length == count) {
            async.elapse(const Duration(milliseconds: 10));
          }
          created.add(async.elapsed - last);
          last = async.elapsed;
        }
        expect(created.map((d) => d.inMilliseconds), [250, 500, 1000, 2000]);
        expect(client.attempt, 4);

        sockets.last.serverConnect();
        expect(client.attempt, 0);
        sockets.last.serverDisconnect();
        async.elapse(const Duration(milliseconds: 250));
        expect(sockets.sockets, hasLength(6));
      });
    });

    test('a refused handshake followed by a disconnect schedules only one retry', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        final socket =
            sockets.last
              ..serverRejects()
              // Late events from the old socket are ignored.
              ..serverDisconnect()
              ..serverConnect();

        expect(client.status, RealtimeStatus.reconnecting);
        async.elapse(const Duration(seconds: 1));
        expect(sockets.sockets, hasLength(2));
        expect(socket.disposed, isTrue);
      });
    });

    test('the server kicking the client also reconnects (e.g. with a refreshed token)', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last
          ..serverConnect()
          ..serverDisconnect('io server disconnect');
        expect(client.status, RealtimeStatus.reconnecting);
        async.elapse(const Duration(milliseconds: 250));
        expect(sockets.sockets, hasLength(2));
      });
    });

    test('a client-initiated disconnect reason does not reconnect', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last
          ..serverConnect()
          ..serverDisconnect('io client disconnect');
        async.elapse(const Duration(minutes: 1));
        expect(sockets.sockets, hasLength(1));
        expect(client.status, RealtimeStatus.connected);
      });
    });
  });

  group('disconnect', () {
    test('closes the socket and stops pending retries', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last.serverRejects();

        client.disconnect();
        expect(client.status, RealtimeStatus.disconnected);
        async.elapse(const Duration(minutes: 1));
        expect(sockets.sockets, hasLength(1));
      });
    });

    test('tells the server when connected', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        final socket = sockets.last..serverConnect();

        client.disconnect();
        expect(socket.disconnectCalled, isTrue);
        expect(socket.disposed, isTrue);
      });
    });

    test('while the token is being read, no socket is opened', () {
      fakeAsync((async) {
        final token = Completer<String?>();
        final client = RealtimeClient(
          url: Uri.parse('http://api.test'),
          readToken: ({expired}) => token.future,
          socketFactory: sockets.call,
        );
        unawaited(client.connect());
        client.disconnect();
        token.complete('late');
        async.flushMicrotasks();
        expect(sockets.sockets, isEmpty);
      });
    });

    test('disconnect + connect while a token is pending opens exactly one socket', () {
      fakeAsync((async) {
        final pending = <Completer<String?>>[];
        final client = RealtimeClient(
          url: Uri.parse('http://api.test'),
          readToken: ({expired}) {
            final completer = Completer<String?>();
            pending.add(completer);
            return completer.future;
          },
          socketFactory: sockets.call,
        );
        unawaited(client.connect());
        client.disconnect();
        unawaited(client.connect());
        for (final completer in pending) {
          completer.complete('t');
        }
        async.flushMicrotasks();
        expect(sockets.sockets, hasLength(1));
      });
    });

    test('connect works again after a disconnect', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        client.disconnect();
        unawaited(client.connect());
        async.flushMicrotasks();
        expect(sockets.sockets, hasLength(2));
        expect(client.status, RealtimeStatus.connecting);
      });
    });
  });

  group('typed emit and on', () {
    test('emit encodes the payload when connected', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last.serverConnect();

        client.emit(counter, 7);
        final (name, data) = sockets.last.emitted.single;
        expect(name, 'test:counter');
        expect(data, {'n': 7});
      });
    });

    test('emit fails fast with a network failure when not connected', () {
      final client = build();
      expect(
        () => client.emit(counter, 1),
        throwsA(isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.network)),
      );
    });

    test('on decodes payloads and keeps listening across reconnects', () {
      fakeAsync((async) {
        final client = build();
        final received = <int>[];
        // Subscribed before the first socket exists.
        client.on(counter).listen(received.add);
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last
          ..serverConnect()
          ..serverSends('test:counter', {'n': 1})
          ..serverSends('other', {'n': 99})
          ..serverDisconnect();
        async.elapse(const Duration(milliseconds: 250));
        sockets.last
          ..serverConnect()
          ..serverSends('test:counter', {'n': 2});

        // Subscribed while connected: attached to the live socket.
        final lateReceived = <int>[];
        final other = RealtimeEvent<int>('test:other', encode: (n) => n, decode: (j) => j! as int);
        client.on(other).listen(lateReceived.add);
        sockets.last.serverSends('test:other', 5);
        async.flushMicrotasks();

        expect(received, [1, 2]);
        expect(lateReceived, [5]);
      });
    });

    test('a payload that does not decode becomes a typed error, not a crash', () {
      fakeAsync((async) {
        final client = build();
        final errors = <Object>[];
        final parsed = RealtimeEvent<int>(
          'test:parsed',
          encode: (n) => '$n',
          decode: (j) => int.parse(j! as String),
        );
        client.on(counter).listen((_) {}, onError: errors.add);
        client.on(parsed).listen((_) {}, onError: errors.add);
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last
          ..serverConnect()
          ..serverSends('test:counter', 'not a map')
          ..serverSends('test:parsed', 'x');
        async.flushMicrotasks();

        expect(errors, hasLength(2));
        expect(errors.every((e) => e is AppFailure && e.code == AppErrorCode.unknown), isTrue);
      });
    });
  });

  group('requests with an answer', () {
    test('request sends the payload and completes with the ack', () {
      fakeAsync((async) {
        final client = build();
        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last
          ..onRequest = ((event, data) => {'echo': data})
          ..serverConnect();

        Object? answer;
        unawaited(client.request(counter, 3).then((value) => answer = value));
        async.flushMicrotasks();

        final (name, data) = sockets.last.emitted.single;
        expect(name, 'test:counter');
        expect(data, {'n': 3});
        expect(answer, {
          'echo': {'n': 3},
        });
      });
    });

    test('request fails at once when not connected, and after a timeout without an answer', () {
      fakeAsync((async) {
        final client = build();
        Object? offline;
        client.request(counter, 1).catchError((Object e) => offline = e);
        async.flushMicrotasks();
        expect(offline, isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.network));

        unawaited(client.connect());
        async.flushMicrotasks();
        sockets.last.serverConnect();
        Object? timedOut;
        client
            .request(counter, 2, timeout: const Duration(seconds: 2))
            .catchError((Object e) => timedOut = e);
        async.elapse(const Duration(seconds: 1));
        expect(timedOut, isNull);
        expect(sockets.last.pendingAcks, hasLength(1));
        async.elapse(const Duration(seconds: 2));
        expect(timedOut, isA<AppFailure>().having((f) => f.code, 'code', AppErrorCode.network));
        // A late ack is ignored.
        sockets.last.pendingAcks.single.$3({'late': true});
      });
    });

    test('whenConnected waits for the connection, or gives up offline', () {
      fakeAsync((async) {
        final client = build();
        var ready = false;
        unawaited(client.whenConnected().then((_) => ready = true));
        unawaited(client.connect());
        async.flushMicrotasks();
        expect(ready, isFalse);
        sockets.last.serverConnect();
        async.flushMicrotasks();
        expect(ready, isTrue);

        var again = false;
        unawaited(client.whenConnected().then((_) => again = true));
        async.flushMicrotasks();
        expect(again, isTrue, reason: 'already connected');

        client.disconnect();
        Object? offline;
        client
            .whenConnected(timeout: const Duration(seconds: 3))
            .catchError((Object e) => offline = e);
        async.elapse(const Duration(seconds: 4));
        expect(offline, isA<AppFailure>().having((f) => f.message, 'message', 'Offline'));
      });
    });
  });

  group('dispose', () {
    test('closes the streams and rejects further use', () async {
      final client = build();
      final done = Completer<void>();
      client.statusChanges.listen(null, onDone: done.complete);
      client.on(counter).listen(null);

      await client.dispose();
      await client.dispose();

      await done.future;
      await expectLater(client.connect(), throwsStateError);
      expect(() => client.on(counter), throwsStateError);
    });
  });

  test('RealtimeEvent names itself in logs', () {
    expect(counter.toString(), 'RealtimeEvent(test:counter)');
  });

  group('providers', () {
    test('realtimeClientProvider wires the token reader and the socket factory', () async {
      final container = ProviderContainer(
        overrides: [
          accessTokenReaderProvider.overrideWithValue(({expired}) async => 'from-session'),
          realtimeSocketFactoryProvider.overrideWithValue(sockets.call),
        ],
      );
      addTearDown(container.dispose);

      await container.read(realtimeClientProvider).connect();
      expect(sockets.last.auth, {
        'token': 'from-session',
        'games': ['ESTIMATION', 'TARNEEB', 'TRIX'],
      });
    });

    test('defaults: signed out, real socket_io_client sockets', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(await container.read(accessTokenReaderProvider)(), isNull);
      expect(container.read(realtimeSocketFactoryProvider), isA<RealtimeSocketFactory>());
    });
  });
}
