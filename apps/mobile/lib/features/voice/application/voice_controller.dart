import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/voice/data/call_keep_alive.dart';
import 'package:lamma/features/voice/data/voice_api.dart';
import 'package:lamma/features/voice/data/voice_transport.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';

/// The player's voice choices for as long as the app runs: whether they agreed to the call, and
/// their mic and speaker buttons, so the next match starts the way they left the last one.
@immutable
class VoicePrefs {
  const VoicePrefs({this.consent, this.micOn = true, this.callMuted = false});

  /// Null until asked; false after "Not now" (asked again at the next match).
  final bool? consent;
  final bool micOn;
  final bool callMuted;

  VoicePrefs copyWith({bool? consent, bool? micOn, bool? callMuted}) => VoicePrefs(
    consent: consent ?? this.consent,
    micOn: micOn ?? this.micOn,
    callMuted: callMuted ?? this.callMuted,
  );
}

class VoicePrefsNotifier extends Notifier<VoicePrefs> {
  @override
  VoicePrefs build() => const VoicePrefs();

  void update(VoicePrefs Function(VoicePrefs prefs) change) => state = change(state);
}

final NotifierProvider<VoicePrefsNotifier, VoicePrefs> voicePrefsProvider =
    NotifierProvider<VoicePrefsNotifier, VoicePrefs>(VoicePrefsNotifier.new);

/// The voice call of one room's table (LAM-64). The player joins once they agree (the app asks
/// once per session, before the microphone permission); the call leaves when the table closes.
/// A dropped call is joined again a few times before it shows as unavailable.
class VoiceController extends AutoDisposeFamilyNotifier<VoiceState, String> {
  /// Waits before each new try after the call dropped or couldn't be reached.
  static const retryDelays = [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 4)];

  late String _roomId;
  late CallKeepAlive _keepAlive;
  VoiceTransport? _transport;
  StreamSubscription<VoiceSignal>? _signals;
  Timer? _retry;
  var _attempt = 0;
  var _disposed = false;
  ({String title, String text})? _notification;

  @override
  VoiceState build(String roomId) {
    _roomId = roomId;
    _keepAlive = ref.read(callKeepAliveProvider);
    ref.onDispose(() {
      _disposed = true;
      unawaited(_drop());
    });
    final prefs = ref.read(voicePrefsProvider);
    return VoiceState(micOn: prefs.micOn, callMuted: prefs.callMuted);
  }

  /// Joins the call (the player agreed). [title] and [text] word the ongoing-call notification
  /// Android shows while the app is in the background. Does nothing while already in it.
  Future<void> join({required String title, required String text}) async {
    if (state.phase == VoicePhase.connecting || state.inCall) return;
    ref.read(voicePrefsProvider.notifier).update((p) => p.copyWith(consent: true));
    _notification = (title: title, text: text);
    _attempt = 0;
    _retry?.cancel();
    await _connect();
  }

  /// "Not now": no call at this table; the app asks again at the next one.
  void decline() {
    ref.read(voicePrefsProvider.notifier).update((p) => p.copyWith(consent: false));
    state = state.copyWith(phase: VoicePhase.off);
  }

  /// The player's microphone on or off.
  Future<void> toggleMic() async {
    final on = !state.micOn;
    state = state.copyWith(micOn: on);
    ref.read(voicePrefsProvider.notifier).update((p) => p.copyWith(micOn: on));
    final transport = _transport;
    if (transport == null || !state.inCall) return;
    try {
      await transport.setMic(on: on);
    } on MicUnavailable {
      if (_disposed) return;
      state = state.copyWith(micOn: false);
      ref.read(voicePrefsProvider.notifier).update((p) => p.copyWith(micOn: false));
    }
  }

  /// Everyone else silenced for this player, or heard again.
  Future<void> toggleCall() async {
    final muted = !state.callMuted;
    state = state.copyWith(callMuted: muted);
    ref.read(voicePrefsProvider.notifier).update((p) => p.copyWith(callMuted: muted));
    final transport = _transport;
    if (transport != null && state.inCall) await transport.setCallMuted(muted: muted);
  }

  Future<void> _connect() async {
    state = state.copyWith(phase: _attempt == 0 ? VoicePhase.connecting : VoicePhase.reconnecting);
    final transport = ref.read(voiceTransportFactoryProvider)();
    _transport = transport;
    _signals = transport.signals.listen(_onSignal);
    try {
      final token = await ref.read(voiceApiProvider).token(_roomId);
      if (!identical(_transport, transport)) return;
      await transport.connect(token.url, token.token);
      if (!identical(_transport, transport)) return;
      await transport.setCallMuted(muted: state.callMuted);
      try {
        await transport.setMic(on: state.micOn);
      } on MicUnavailable {
        await _drop();
        if (!_disposed) state = state.copyWith(phase: VoicePhase.micDenied, peers: const {});
        return;
      }
      if (!identical(_transport, transport)) return;
      _attempt = 0;
      state = state.copyWith(phase: VoicePhase.connected);
      final notification = _notification;
      if (notification != null) {
        await _keepAlive.start(title: notification.title, text: notification.text);
      }
    } on Object catch (error) {
      if (!identical(_transport, transport)) return;
      await _drop();
      // The server has no voice service: say so once, and don't retry a call that can't exist.
      if (error is AppFailure && error.code == AppErrorCode.voiceNotConfigured) {
        if (!_disposed) state = state.copyWith(phase: VoicePhase.notSetUp, peers: const {});
        return;
      }
      _tryAgainLater();
    }
  }

  void _onSignal(VoiceSignal signal) {
    if (_disposed) return;
    switch (signal) {
      case PeersChanged(:final peers):
        state = state.copyWith(peers: peers);
      case CallReconnecting():
        state = state.copyWith(phase: VoicePhase.reconnecting);
      case CallReconnected():
        state = state.copyWith(phase: VoicePhase.connected);
      case CallLost():
        unawaited(_drop().then((_) => _tryAgainLater()));
    }
  }

  void _tryAgainLater() {
    if (_disposed) return;
    if (_attempt >= retryDelays.length) {
      state = state.copyWith(phase: VoicePhase.failed, peers: const {});
      return;
    }
    state = state.copyWith(phase: VoicePhase.reconnecting, peers: const {});
    _retry = Timer(retryDelays[_attempt++], () {
      if (!_disposed) unawaited(_connect());
    });
  }

  Future<void> _drop() async {
    _retry?.cancel();
    final transport = _transport;
    _transport = null;
    // Not awaited: a subscription's cancel can wait on its stream, and the call is gone anyway.
    unawaited(_signals?.cancel());
    _signals = null;
    if (transport != null) {
      await transport.disconnect();
      await _keepAlive.stop();
    }
  }
}

final AutoDisposeNotifierProviderFamily<VoiceController, VoiceState, String>
voiceControllerProvider = NotifierProvider.autoDispose.family<VoiceController, VoiceState, String>(
  VoiceController.new,
);
