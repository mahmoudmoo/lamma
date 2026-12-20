import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/domain/friends_models.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// Picks friends to invite (online first, several at once, at most [maxInvitesPerEvent]).
/// Returns the chosen user ids, or null when dismissed. Friends already in the room
/// ([seatedIds]) are shown but can't be picked.
Future<List<String>?> showInviteFriendsSheet(
  BuildContext context, {
  required Set<String> seatedIds,
}) => showModalBottomSheet<List<String>>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: LammaColors.ground,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(LammaRadii.sheet)),
  ),
  builder: (context) => InviteFriendsSheet(seatedIds: seatedIds),
);

class InviteFriendsSheet extends ConsumerStatefulWidget {
  const InviteFriendsSheet({required this.seatedIds, super.key});

  final Set<String> seatedIds;

  @override
  ConsumerState<InviteFriendsSheet> createState() => _InviteFriendsSheetState();
}

class _InviteFriendsSheetState extends ConsumerState<InviteFriendsSheet> {
  final _picked = <String>{};

  void _toggle(String userId) {
    setState(() {
      if (_picked.remove(userId)) return;
      if (_picked.length >= maxInvitesPerEvent) {
        showSnack(context, context.l10n.inviteSheetLimit);
        return;
      }
      _picked.add(userId);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final friends = ref.watch(friendsControllerProvider);
    final list = friends.valueOrNull?.friends;
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.lobbyInviteFriends,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              if (list == null && friends.isLoading)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (list == null || list.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    l10n.inviteSheetEmpty,
                    key: const Key('invite-sheet-empty'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: LammaColors.muted, height: 1.5),
                  ),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: RowsCard(
                      children: [
                        for (final friend in list)
                          _FriendPick(
                            key: ValueKey('invite-${friend.user.id}'),
                            friend: friend,
                            seated: widget.seatedIds.contains(friend.user.id),
                            picked: _picked.contains(friend.user.id),
                            onTap: () => _toggle(friend.user.id),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('invite-sheet-send'),
                onPressed:
                    _picked.isEmpty ? null : () => Navigator.of(context).pop(_picked.toList()),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                child: Text(l10n.inviteSheetSend(_picked.isEmpty ? 1 : _picked.length)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FriendPick extends StatelessWidget {
  const _FriendPick({
    required this.friend,
    required this.seated,
    required this.picked,
    required this.onTap,
    super.key,
  });

  final Friend friend;
  final bool seated;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final row = PlayerRow(
      user: friend.user,
      subtitle: seated ? l10n.inviteSheetInRoom : presenceText(l10n, friend.presence),
      dotColor: PresenceColors.of(friend.presence),
      trailing: [
        if (!seated)
          Checkbox(value: picked, onChanged: (_) => onTap())
        else
          const Icon(Icons.event_seat, color: LammaColors.muted),
      ],
    );
    if (seated) return row;
    return InkWell(onTap: onTap, child: row);
  }
}
