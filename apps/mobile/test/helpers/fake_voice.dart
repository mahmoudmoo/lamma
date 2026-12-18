import 'dart:async';

import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/voice/data/call_keep_alive.dart';
import 'package:lamma/features/voice/data/voice_api.dart';
import 'package:lamma/features/voice/data/voice_transport.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';

/// The voice side of the fake server (LAM-64): passes to the call, and every call the app opened.
class FakeVoiceServer {
  /// Rooms the app asked a pass for, in order.
  final tokensAsked = <String>[];

  /// When set, the next pass is refused with this, then it is cleared.
  AppFailure? failNext;

  /// Every call the app opened, oldest first.
  final transports = <FakeVoiceTransport>[];

  /// Calls opened from now on fail to connect while this is above zero (one less each time).
  int failConnects = 0;

  /// Calls opened from now on can't open the microphone.
  bool micBlocked = false;

  late final api = _FakeVoiceApi(this);
  final keepAlive = FakeCallKeepAlive();

  FakeVoiceTransport get last => transports.last;

  VoiceTransport create() {
    final transport = FakeVoiceTransport(failConnect: failConnects > 0, micBlocked: micBlocked);
    if (failConnects > 0) failConnects--;
    transports.add(transport);
    return transport;
  }
}

class _FakeVoiceApi implements VoiceApi {
  _FakeVoiceApi(this._server);

  final FakeVoiceServer _server;

  @override
  Future<VoiceToken> token(String roomId) async {
    _server.tokensAsked.add(roomId);
    final failure = _server.failNext;
    _server.failNext = null;
    if (failure != null) throw failure;
    return VoiceToken(url: 'wss://voice.example', token: 'token-$roomId');
  }
}

/// A call in memory: records what the app asked of it; tests play its signals.
class FakeVoiceTransport implements VoiceTransport {
  FakeVoiceTransport({this.failConnect = false, this.micBlocked = false});

  final bool failConnect;

  /// The microphone won't open (no permission, or no device).
  bool micBlocked;
  final _signals = StreamController<VoiceSignal>.broadcast();

  String? url;
  String? token;
  bool? mic;
  bool? callMuted;
  bool disconnected = false;

  @override
  Stream<VoiceSignal> get signals => _signals.stream;

  @override
  Future<void> connect(String url, String token) async {
    if (failConnect) throw StateError('No call server');
    this.url = url;
    this.token = token;
  }

  @override
  Future<void> setMic({required bool on}) async {
    if (on && micBlocked) throw MicUnavailable(StateError('NotAllowedError'));
    mic = on;
  }

  @override
  Future<void> setCallMuted({required bool muted}) async => callMuted = muted;

  @override
  Future<void> disconnect() async {
    disconnected = true;
    unawaited(_signals.close());
  }

  /// Plays a signal from the call.
  void send(VoiceSignal signal) {
    if (!_signals.isClosed) _signals.add(signal);
  }

  /// Everyone in the call now.
  void peers(Map<String, PeerVoice> peers) => send(PeersChanged(peers));
}

class FakeCallKeepAlive implements CallKeepAlive {
  final shown = <({String title, String text})>[];
  int stops = 0;

  bool get showing => shown.length > stops;

  @override
  Future<void> start({required String title, required String text}) async =>
      shown.add((title: title, text: text));

  @override
  Future<void> stop() async => stops++;
}
