import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/voice/application/voice_controller.dart';
import 'package:lamma/features/voice/domain/voice_models.dart';

/// How a seat shows in the call.
enum SeatVoice {
  /// The player isn't in a call, or the seat is a bot: nothing to show.
  none,
  speaking,
  silent,
  micMuted,
  notInCall,
}

/// [userId]'s seat in [voice]; nothing while the player themselves is not in the call.
SeatVoice seatVoiceOf(VoiceState voice, String? userId) {
  if (userId == null || !voice.inCall) return SeatVoice.none;
  final peer = voice.peers[userId];
  if (peer == null) return SeatVoice.notInCall;
  if (peer.speaking) return SeatVoice.speaking;
  return peer.micMuted ? SeatVoice.micMuted : SeatVoice.silent;
}

/// Joins the call with the notification wording of the player's language.
Future<void> joinVoice(BuildContext context, WidgetRef ref, String roomId) {
  final l10n = context.l10n;
  return ref
      .read(voiceControllerProvider(roomId).notifier)
      .join(title: l10n.voiceNotificationTitle, text: l10n.voiceNotificationText);
}

/// Asks once per session, before the system's microphone prompt, whether to join the table's
/// call; says why the microphone is needed. Not a dialog, so the table stays playable.
class VoiceConsentCard extends ConsumerWidget {
  const VoiceConsentCard({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Material(
      key: const Key('voice-consent'),
      color: LammaColors.surface,
      elevation: 6,
      borderRadius: BorderRadius.circular(LammaRadii.card),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 16, 10),
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: LammaColors.ink),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.mic_none_rounded, color: LammaColors.felt),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.voiceAskTitle,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(l10n.voiceAskBody, style: const TextStyle(fontSize: 14, height: 1.4)),
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Wrap(
                  spacing: 6,
                  children: [
                    TextButton(
                      key: const Key('voice-later'),
                      onPressed: () => ref.read(voiceControllerProvider(roomId).notifier).decline(),
                      child: Text(l10n.voiceAskLater),
                    ),
                    FilledButton(
                      key: const Key('voice-join'),
                      onPressed: () => unawaited(joinVoice(context, ref, roomId)),
                      child: Text(l10n.voiceAskJoin),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A line over the felt while the call can't be used: blocked mic, unreachable, reconnecting.
class VoiceBanner extends ConsumerWidget {
  const VoiceBanner({required this.roomId, super.key});

  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final phase = ref.watch(voiceControllerProvider(roomId).select((v) => v.phase));
    final text = switch (phase) {
      VoicePhase.micDenied => l10n.voiceDenied,
      VoicePhase.failed => l10n.voiceFailed,
      VoicePhase.notSetUp => l10n.voiceNotSetUp,
      VoicePhase.reconnecting => l10n.voiceReconnecting,
      _ => null,
    };
    if (text == null) return const SizedBox.shrink();
    final canRetry = phase != VoicePhase.reconnecting && phase != VoicePhase.notSetUp;
    return Container(
      key: const Key('voice-banner'),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: LammaColors.ink.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(LammaRadii.control),
      ),
      child: Row(
        children: [
          const Icon(Icons.mic_off_rounded, size: 18, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, color: Colors.white))),
          if (canRetry)
            TextButton(
              key: const Key('voice-retry'),
              onPressed: () => unawaited(joinVoice(context, ref, roomId)),
              style: TextButton.styleFrom(foregroundColor: LammaColors.gold),
              child: Text(l10n.actionRetry),
            ),
        ],
      ),
    );
  }
}

/// The player's two call buttons: their microphone, and the whole call for them. While not in
/// the call (after "Not now"), one button joins it.
class VoiceButtons extends ConsumerWidget {
  const VoiceButtons({
    required this.roomId,
    required this.myId,
    this.direction = Axis.vertical,
    super.key,
  });

  final String roomId;
  final String? myId;

  /// Side by side where the table is short.
  final Axis direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final voice = ref.watch(voiceControllerProvider(roomId));
    final controller = ref.read(voiceControllerProvider(roomId).notifier);
    if (voice.phase == VoicePhase.off) {
      final asked = ref.watch(voicePrefsProvider.select((p) => p.consent)) != null;
      if (!asked) return const SizedBox.shrink();
      return _RoundButton(
        key: const Key('voice-join-call'),
        tooltip: l10n.voiceJoinCall,
        icon: Icons.headset_mic_outlined,
        onPressed: () => unawaited(joinVoice(context, ref, roomId)),
      );
    }
    if (!voice.inCall) return const SizedBox.shrink();
    final speaking = voice.peers[myId]?.speaking ?? false;
    return Flex(
      direction: direction,
      mainAxisSize: MainAxisSize.min,
      children: [
        _RoundButton(
          key: const Key('voice-mic'),
          tooltip: voice.micOn ? l10n.voiceMuteMic : l10n.voiceUnmuteMic,
          icon: voice.micOn ? Icons.mic_rounded : Icons.mic_off_rounded,
          active: voice.micOn,
          ring: voice.micOn && speaking,
          onPressed: () => unawaited(controller.toggleMic()),
        ),
        const SizedBox.square(dimension: 8),
        _RoundButton(
          key: const Key('voice-call'),
          tooltip: voice.callMuted ? l10n.voiceUnmuteCall : l10n.voiceMuteCall,
          icon: voice.callMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
          active: !voice.callMuted,
          onPressed: () => unawaited(controller.toggleCall()),
        ),
      ],
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.active = true,
    this.ring = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;

  /// The player is talking right now.
  final bool ring;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: ring ? LammaColors.speaking : Colors.transparent, width: 3),
    ),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      style: IconButton.styleFrom(
        backgroundColor: active ? TableLookScope.of(context).box : LammaColors.redSuit,
        fixedSize: const Size(44, 44),
      ),
      color: Colors.white,
      icon: Icon(icon, size: 20),
    ),
  );
}
