import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/rooms/application/invites_controller.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/room_entry.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';

/// Shows an invitation the moment it arrives, over whatever screen is open, with a short
/// vibration. Join opens the lobby; Later leaves it in the Home inbox.
///
/// Sits in `MaterialApp.router`'s builder, above the navigator, so [navigatorContext] gives it a
/// context that can open dialogs and change routes.
class InviteBannerHost extends ConsumerStatefulWidget {
  const InviteBannerHost({required this.navigatorContext, required this.child, super.key});

  final BuildContext? Function() navigatorContext;
  final Widget child;

  @override
  ConsumerState<InviteBannerHost> createState() => _InviteBannerHostState();
}

class _InviteBannerHostState extends ConsumerState<InviteBannerHost> {
  RoomInvite? _shown;

  void _close() {
    setState(() => _shown = null);
    ref.read(incomingInviteProvider.notifier).state = null;
  }

  Future<void> _join(RoomInvite invite) async {
    _close();
    final context = widget.navigatorContext();
    if (context == null) return;
    final invites = ref.read(invitesControllerProvider.notifier);
    await enterRoom(context, ref, () async => (await invites.accept(invite)).id);
  }

  @override
  Widget build(BuildContext context) {
    ref
      ..listen(incomingInviteProvider, (previous, next) {
        if (next == null || next.roomId == _shown?.roomId) return;
        setState(() => _shown = next);
        unawaited(HapticFeedback.vibrate());
      })
      // Answered from Home, or gone (the room filled up or started): nothing left to show.
      ..listen(invitesControllerProvider, (previous, next) {
        final shown = _shown;
        final invites = next.valueOrNull;
        if (shown != null && invites != null && !invites.any((i) => i.roomId == shown.roomId)) {
          _close();
        }
      });

    final invite = _shown;
    return Stack(
      children: [
        widget.child,
        if (invite != null)
          PositionedDirectional(
            top: 0,
            start: 0,
            end: 0,
            child: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: _Banner(
                  invite: invite,
                  text: inviteText(context.l10n, invite, naming: ref.watch(tarneebEnabledProvider)),
                  onJoin: () => _join(invite),
                  onLater: _close,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.invite,
    required this.text,
    required this.onJoin,
    required this.onLater,
  });

  final RoomInvite invite;
  final String text;
  final VoidCallback onJoin;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final from = invite.from;
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const Key('invite-banner'),
        elevation: 6,
        color: LammaColors.felt,
        borderRadius: BorderRadius.circular(LammaRadii.card),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 8, 10),
          child: Row(
            children: [
              Avatar(userId: from.id, name: from.displayName, imageUrl: from.avatarUrl, size: 40),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    height: 1.4,
                  ),
                ),
              ),
              TextButton(
                key: const Key('invite-banner-later'),
                onPressed: onLater,
                style: TextButton.styleFrom(foregroundColor: Colors.white70),
                child: Text(l10n.inviteLater),
              ),
              FilledButton(
                key: const Key('invite-banner-join'),
                onPressed: onJoin,
                style: FilledButton.styleFrom(
                  backgroundColor: LammaColors.gold,
                  foregroundColor: LammaColors.ink,
                ),
                child: Text(l10n.homeInviteAccept),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
