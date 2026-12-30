import 'package:flutter/foundation.dart';

/// `POST /rooms/:id/voice-token`: where the room's call is and the pass to join it.
@immutable
class VoiceToken {
  const VoiceToken({required this.url, required this.token});

  factory VoiceToken.fromJson(Object? json) {
    final map = json! as Map<String, dynamic>;
    return VoiceToken(url: map['url'] as String, token: map['token'] as String);
  }

  final String url;
  final String token;
}

/// One player in the call, as the table shows them.
@immutable
class PeerVoice {
  const PeerVoice({this.speaking = false, this.micMuted = false});

  final bool speaking;
  final bool micMuted;

  @override
  bool operator ==(Object other) =>
      other is PeerVoice && other.speaking == speaking && other.micMuted == micMuted;

  @override
  int get hashCode => Object.hash(speaking, micMuted);
}

/// Where the player's voice call stands.
enum VoicePhase {
  /// Not in the call: the player hasn't agreed yet, or said not now.
  off,
  connecting,
  connected,

  /// The connection dropped; joining again.
  reconnecting,

  /// The microphone is blocked: chat only.
  micDenied,

  /// The call couldn't be reached.
  failed,

  /// The server has no voice service set up yet: nothing to retry until it has.
  notSetUp,
}

/// The call as the table shows it. [peers] holds everyone in the call by user id, the player too.
@immutable
class VoiceState {
  const VoiceState({
    this.phase = VoicePhase.off,
    this.micOn = true,
    this.callMuted = false,
    this.peers = const {},
  });

  final VoicePhase phase;

  /// The player's microphone is on.
  final bool micOn;

  /// The player muted everyone else.
  final bool callMuted;
  final Map<String, PeerVoice> peers;

  bool get inCall => phase == VoicePhase.connected || phase == VoicePhase.reconnecting;

  VoiceState copyWith({
    VoicePhase? phase,
    bool? micOn,
    bool? callMuted,
    Map<String, PeerVoice>? peers,
  }) => VoiceState(
    phase: phase ?? this.phase,
    micOn: micOn ?? this.micOn,
    callMuted: callMuted ?? this.callMuted,
    peers: peers ?? this.peers,
  );
}
