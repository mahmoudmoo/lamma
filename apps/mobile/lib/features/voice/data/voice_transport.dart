import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/features/voice/data/livekit_transport.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';

/// What the call reports, in order.
sealed class VoiceSignal {
  const VoiceSignal();
}

/// Everyone in the call now, the player included, by user id.
final class PeersChanged extends VoiceSignal {
  const PeersChanged(this.peers);

  final Map<String, PeerVoice> peers;
}

/// The connection dropped and the call tries to get it back by itself.
final class CallReconnecting extends VoiceSignal {
  const CallReconnecting();
}

final class CallReconnected extends VoiceSignal {
  const CallReconnected();
}

/// The call ended without the player leaving it (the network, or the server removed them).
final class CallLost extends VoiceSignal {
  const CallLost();
}

/// The microphone could not be opened (no permission, or no device).
class MicUnavailable implements Exception {
  const MicUnavailable(this.cause);

  final Object cause;

  @override
  String toString() => 'MicUnavailable($cause)';
}

/// One voice call: LiveKit in the app, a fake in tests.
abstract interface class VoiceTransport {
  Stream<VoiceSignal> get signals;

  /// Joins the call, with echo cancellation and noise suppression on, and routes it to the
  /// speakerphone on Android.
  Future<void> connect(String url, String token);

  /// Turns the microphone on or off. Throws [MicUnavailable] when it can't open.
  Future<void> setMic({required bool on});

  /// Silences everyone else for this player (and anyone who joins later).
  Future<void> setCallMuted({required bool muted});

  /// Leaves the call. Safe to call more than once.
  Future<void> disconnect();
}

final Provider<VoiceTransport Function()> voiceTransportFactoryProvider =
    Provider<VoiceTransport Function()>((ref) => LiveKitTransport.new);
