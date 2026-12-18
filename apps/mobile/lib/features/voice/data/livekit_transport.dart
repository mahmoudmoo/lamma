import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lamma/features/voice/data/voice_transport.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

/// [VoiceTransport] over LiveKit: audio only, echo cancellation and noise suppression on, the
/// speakerphone on Android. Identities are user ids (the server's token sets them).
class LiveKitTransport implements VoiceTransport {
  LiveKitTransport();

  final _signals = StreamController<VoiceSignal>.broadcast();
  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  bool _callMuted = false;
  bool _leaving = false;

  @override
  Stream<VoiceSignal> get signals => _signals.stream;

  @override
  Future<void> connect(String url, String token) async {
    // The defaults are what the call needs: echo cancellation, noise suppression and
    // automatic gain on the microphone, DTX to send nothing during silence.
    final room = lk.Room();
    _room = room;
    _listener =
        room.createListener()..on<lk.RoomEvent>((event) {
          switch (event) {
            case lk.RoomReconnectingEvent():
              _signals.add(const CallReconnecting());
            case lk.RoomReconnectedEvent():
              _signals.add(const CallReconnected());
            case lk.RoomDisconnectedEvent():
              if (!_leaving) _signals.add(const CallLost());
            case lk.TrackSubscribedEvent(:final publication):
              if (_callMuted) unawaited(publication.disable());
              _emitPeers();
            case lk.ParticipantConnectedEvent() ||
                lk.ParticipantDisconnectedEvent() ||
                lk.ActiveSpeakersChangedEvent() ||
                lk.TrackMutedEvent() ||
                lk.TrackUnmutedEvent() ||
                lk.TrackPublishedEvent() ||
                lk.TrackUnpublishedEvent() ||
                lk.LocalTrackPublishedEvent() ||
                lk.LocalTrackUnpublishedEvent():
              _emitPeers();
            default:
              break;
          }
        });
    await room.connect(url, token);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      await lk.Hardware.instance.setSpeakerphoneOn(true);
    }
    _emitPeers();
  }

  @override
  Future<void> setMic({required bool on}) async {
    final local = _room?.localParticipant;
    if (local == null) return;
    try {
      await local.setMicrophoneEnabled(on);
    } on Object catch (error) {
      if (on) throw MicUnavailable(error);
    }
    _emitPeers();
  }

  @override
  Future<void> setCallMuted({required bool muted}) async {
    _callMuted = muted;
    final room = _room;
    if (room == null) return;
    for (final participant in room.remoteParticipants.values) {
      for (final publication in participant.audioTrackPublications) {
        await (muted ? publication.disable() : publication.enable());
      }
    }
  }

  @override
  Future<void> disconnect() async {
    _leaving = true;
    await _listener?.dispose();
    _listener = null;
    final room = _room;
    _room = null;
    if (room != null) {
      await room.disconnect();
      await room.dispose();
    }
    unawaited(_signals.close());
  }

  void _emitPeers() {
    final room = _room;
    if (room == null || _signals.isClosed) return;
    final local = room.localParticipant;
    _signals.add(
      PeersChanged({
        for (final participant in room.remoteParticipants.values)
          participant.identity: PeerVoice(
            speaking: participant.isSpeaking,
            micMuted: participant.isMuted,
          ),
        if (local != null)
          local.identity: PeerVoice(speaking: local.isSpeaking, micMuted: local.isMuted),
      }),
    );
  }
}
