import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/rooms/application/invites_controller.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/game_picker.dart';
import 'package:lamma/features/rooms/presentation/join_code_dialog.dart';
import 'package:lamma/features/rooms/presentation/room_entry.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';

/// Home (prototype `m-home`, LAM-52): who you are, the play card (open a room or join one by code,
/// LAM-60), the live invites inbox and the friends who are online now.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final me = ref.watch(sessionControllerProvider).user;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 24, 24),
          children: [
            Row(
              children: [
                if (me != null)
                  Avatar(userId: me.id, name: me.displayName, imageUrl: me.avatarUrl, size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.homeGreeting,
                        style: const TextStyle(fontSize: 13, color: LammaColors.muted),
                      ),
                      Text(
                        me?.displayName ?? '',
                        key: const Key('home-name'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                Text(
                  l10n.brandWordmark,
                  style: const TextStyle(
                    fontFamily: 'Lalezar',
                    fontSize: 34,
                    color: LammaColors.felt,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const _PlayCard(),
            _Heading(l10n.homeInvites),
            const _Invites(),
            _Heading(
              l10n.homeFriendsOnline,
              action: TextButton(
                key: const Key('home-see-all'),
                onPressed: () => context.go(AppRoutes.friends),
                child: Text(l10n.homeSeeAll),
              ),
            ),
            const _OnlineFriends(),
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 18, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

class _PlayCard extends ConsumerStatefulWidget {
  const _PlayCard();

  @override
  ConsumerState<_PlayCard> createState() => _PlayCardState();
}

class _PlayCardState extends ConsumerState<_PlayCard> {
  bool _busy = false;

  Future<void> _open(Future<String> Function() open) async {
    if (_busy) return;
    setState(() => _busy = true);
    await enterRoom(context, ref, open);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _newRoom() async {
    var game = GameType.estimation;
    if (ref.read(tarneebEnabledProvider)) {
      final chosen = await showGamePicker(context, title: context.l10n.gamePickerTitle);
      if (chosen == null || !mounted) return;
      game = chosen;
    }
    await _open(() async => (await ref.read(roomsApiProvider).create(game)).id);
  }

  Future<void> _joinWithCode() async {
    final code = await showJoinCodeDialog(context);
    if (code == null || !mounted) return;
    await _open(() async => (await ref.read(roomsApiProvider).joinByCode(code)).id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: LammaColors.felt, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ref.watch(tarneebEnabledProvider) ? l10n.homeHeroTitleGames : l10n.homeHeroTitle,
            style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.homeHeroBody,
            style: const TextStyle(color: Color(0xFFCFE3DA), fontSize: 14, height: 1.6),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const Key('home-new-room'),
                  onPressed: _busy ? null : _newRoom,
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(l10n.homeNewRoom),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                    disabledBackgroundColor: LammaColors.gold.withValues(alpha: 0.55),
                    disabledForegroundColor: LammaColors.ink.withValues(alpha: 0.7),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                key: const Key('home-join-code'),
                onPressed: _busy ? null : _joinWithCode,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: Colors.white70,
                  side: const BorderSide(color: Color(0xFF5E9C86)),
                ),
                child: Text(l10n.homeJoinWithCode),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Invites extends ConsumerWidget {
  const _Invites();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final invites = ref.watch(invitesControllerProvider).valueOrNull ?? const <RoomInvite>[];
    if (invites.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: LammaColors.surface,
          border: Border.all(color: LammaColors.line),
          borderRadius: BorderRadius.circular(LammaRadii.card),
        ),
        child: Text(
          l10n.homeNoInvites,
          key: const Key('home-no-invites'),
          style: const TextStyle(fontSize: 14, color: LammaColors.muted, height: 1.5),
        ),
      );
    }
    return RowsCard(
      children: [
        for (final invite in invites)
          InviteRow(key: ValueKey('invite-row-${invite.roomId}'), invite: invite),
      ],
    );
  }
}

/// One invitation in the inbox: who sent it, Decline and Join.
class InviteRow extends ConsumerStatefulWidget {
  const InviteRow({required this.invite, super.key});

  final RoomInvite invite;

  @override
  ConsumerState<InviteRow> createState() => _InviteRowState();
}

class _InviteRowState extends ConsumerState<InviteRow> {
  bool _busy = false;

  Future<void> _accept() async {
    setState(() => _busy = true);
    final invites = ref.read(invitesControllerProvider.notifier);
    await enterRoom(context, ref, () async => (await invites.accept(widget.invite)).id);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _decline() async {
    setState(() => _busy = true);
    try {
      await ref.read(invitesControllerProvider.notifier).decline(widget.invite);
    } on Object catch (error) {
      if (mounted) showSnack(context, roomFailureText(context.l10n, error));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final from = widget.invite.from;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Avatar(userId: from.id, name: from.displayName, imageUrl: from.avatarUrl, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              inviteText(l10n, widget.invite, naming: ref.watch(tarneebEnabledProvider)),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.4),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: Key('invite-decline-${widget.invite.roomId}'),
            onPressed: _busy ? null : _decline,
            child: Text(l10n.homeInviteDecline),
          ),
          FilledButton(
            key: Key('invite-accept-${widget.invite.roomId}'),
            onPressed: _busy ? null : _accept,
            child: Text(l10n.homeInviteAccept),
          ),
        ],
      ),
    );
  }
}

class _OnlineFriends extends ConsumerWidget {
  const _OnlineFriends();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final present = ref.watch(friendsControllerProvider).valueOrNull?.present ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 86,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final friend in present)
                _StripItem(
                  key: ValueKey('online-${friend.user.id}'),
                  label: friend.user.displayName,
                  child: Avatar(
                    userId: friend.user.id,
                    name: friend.user.displayName,
                    imageUrl: friend.user.avatarUrl,
                    size: 56,
                    dotColor: PresenceColors.of(friend.presence),
                    semanticLabel:
                        '${friend.user.displayName}, ${presenceText(l10n, friend.presence)}',
                  ),
                ),
              _StripItem(
                key: const Key('home-add-friend'),
                label: l10n.homeAddFriend,
                muted: true,
                onTap: () => context.go('${AppRoutes.friends}?tab=${FriendsTab.search.name}'),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFB9B09D), width: 2),
                  ),
                  child: const Icon(Icons.add, color: LammaColors.muted),
                ),
              ),
            ],
          ),
        ),
        Text(
          present.isEmpty ? l10n.homeNoFriendsOnline : l10n.homeBusyLegend,
          key: const Key('home-online-note'),
          style: const TextStyle(fontSize: 12, color: LammaColors.muted),
        ),
      ],
    );
  }
}

class _StripItem extends StatelessWidget {
  const _StripItem({
    required this.label,
    required this.child,
    this.muted = false,
    this.onTap,
    super.key,
  });

  final String label;
  final Widget child;
  final bool muted;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = SizedBox(
      width: 64,
      child: Column(
        children: [
          child,
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: muted ? LammaColors.muted : LammaColors.ink),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child:
          onTap == null
              ? content
              : InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(12),
                child: Semantics(button: true, child: content),
              ),
    );
  }
}
