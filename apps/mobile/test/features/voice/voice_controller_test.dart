import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/voice/application/voice_controller.dart';
import 'package:lamma/features/voice/data/call_keep_alive.dart';
import 'package:lamma/features/voice/data/voice_api.dart';
import 'package:lamma/features/voice/data/voice_transport.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';
import 'package:lamma/features/voice/presentation/voice_controls.dart';

import '../../helpers/fake_voice.dart';

void main() {
  late FakeVoiceServer voice;
  late ProviderContainer container;
  late ProviderSubscription<VoiceState> listening;

  setUp(() {
    voice = FakeVoiceServer();
    container = ProviderContainer(
      overrides: [
        voiceApiProvider.overrideWithValue(voice.api),
        voiceTransportFactoryProvider.overrideWithValue(voice.create),
        callKeepAliveProvider.overrideWithValue(voice.keepAlive),
      ],
    );
    listening = container.listen(voiceControllerProvider('room-1'), (_, _) {});
  });

  tearDown(() => container.dispose());

  VoiceController controller() => container.read(voiceControllerProvider('room-1').notifier);
  VoiceState state() => container.read(voiceControllerProvider('room-1'));

  test('join, mute the mic, mute the call; the choices stay for the next call', () async {
    expect(state().phase, VoicePhase.off);
    await controller().join(title: 't', text: 'x');
    expect(state().phase, VoicePhase.connected);
    expect(container.read(voicePrefsProvider).consent, isTrue);
    await controller().toggleMic();
    await controller().toggleCall();
    expect(voice.last.mic, isFalse);
    expect(voice.last.callMuted, isTrue);
    // Already in the call: joining again does nothing.
    await controller().join(title: 't', text: 'x');
    expect(voice.transports, hasLength(1));

    listening.close();
    await pumpEventQueue();
    expect(voice.last.disconnected, isTrue);
    listening = container.listen(voiceControllerProvider('room-1'), (_, _) {});
    expect(state().micOn, isFalse);
    expect(state().callMuted, isTrue);
  });

  test('mic choices before joining apply when the call opens', () async {
    await controller().toggleMic();
    expect(voice.transports, isEmpty);
    await controller().join(title: 't', text: 'x');
    expect(voice.last.mic, isFalse);
  });

  test('a microphone that fails to turn back on stays off', () async {
    await controller().join(title: 't', text: 'x');
    await controller().toggleMic();
    voice.last.micBlocked = true;
    await controller().toggleMic();
    expect(state().micOn, isFalse);
    expect(container.read(voicePrefsProvider).micOn, isFalse);
    expect(state().phase, VoicePhase.connected);
  });

  test('declining stays off; the seat states follow the call', () async {
    controller().decline();
    expect(container.read(voicePrefsProvider).consent, isFalse);
    expect(seatVoiceOf(state(), 'u-1'), SeatVoice.none);
    await controller().join(title: 't', text: 'x');
    voice.last.peers({
      'u-1': const PeerVoice(speaking: true),
      'u-2': const PeerVoice(),
      'u-3': const PeerVoice(micMuted: true),
    });
    await pumpEventQueue();
    expect(seatVoiceOf(state(), 'u-1'), SeatVoice.speaking);
    expect(seatVoiceOf(state(), 'u-2'), SeatVoice.silent);
    expect(seatVoiceOf(state(), 'u-3'), SeatVoice.micMuted);
    expect(seatVoiceOf(state(), 'u-4'), SeatVoice.notInCall);
    expect(seatVoiceOf(state(), null), SeatVoice.none);
  });
}
