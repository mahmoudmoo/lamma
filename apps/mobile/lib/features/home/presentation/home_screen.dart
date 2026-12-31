import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'package:lamma/features/home/presentation/game_cards.dart';
import 'package:lamma/features/home/presentation/home_background.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/application/invites_controller.dart';
import 'package:lamma/features/rooms/application/my_room.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/join_code_dialog.dart';
import 'package:lamma/features/rooms/presentation/room_entry.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/features/wallet/application/wallet_controller.dart';

/// Home (LAM-52, LAM-80): a dark card table with who you are, one card per game (a tap opens a room)
/// or a code to join one, the live invites inbox and the friends who are online now.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: LammaColors.feltDark,
        body: Stack(
          fit: StackFit.expand,
          children: [
            PaintedOnce(
              color: LammaColors.feltDark,
              paint: paintHomeBackground,
              safe: MediaQuery.viewPaddingOf(context),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Padding, not a narrower list: the wheel scrolls it from anywhere in the window.
                  final side = math.max<double>(20, (constraints.maxWidth - homeMaxWidth) / 2);
                  return _HomeContent(padding: EdgeInsetsDirectional.fromSTEB(side, 20, side, 24));
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The colours of Home, on its dark table.
abstract final class HomeColors {
  static const Color text = Colors.white;
  static const muted = Color(0xFFE4F0EA);
  static const brand = Color(0xFFFFC95C);

  /// The box of the invites, and its edge and the lines inside it.
  static const Color panel = LammaColors.feltLight;
  static const Color panelLine = Color(0xFF2F8567);

  /// The empty circle that adds a friend.
  static const Color addRing = LammaColors.partner;

  /// Text buttons.
  static const link = Color(0xFFFFD58A);
}

/// Home from top to bottom.
class _HomeContent extends ConsumerWidget {
  const _HomeContent({required this.padding});

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final me = ref.watch(sessionControllerProvider).user;
    return ListView(
      padding: padding,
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
                    style: const TextStyle(fontSize: 13, color: HomeColors.muted),
                  ),
                  Text(
                    me?.displayName ?? '',
                    key: const Key('home-name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: HomeColors.text,
                    ),
                  ),
                  const _WalletLine(),
                ],
              ),
            ),
            Text(
              l10n.brandWordmark,
              style: const TextStyle(fontFamily: 'Lalezar', fontSize: 34, color: HomeColors.brand),
            ),
          ],
        ),
        const SizedBox(height: 18),
        const _BackToGame(),
        const _GameTable(),
        _Heading(l10n.homeInvites),
        const _Invites(),
        _Heading(
          l10n.homeFriendsOnline,
          action: TextButton(
            key: const Key('home-see-all'),
            style: TextButton.styleFrom(foregroundColor: HomeColors.link),
            onPressed: () => context.go(AppRoutes.friends),
            child: Text(l10n.homeSeeAll),
          ),
        ),
        const _OnlineFriends(),
      ],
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
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: HomeColors.text,
                ),
              ),
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// The way to start: a card per game, or a code. One room is opened at a time: while a request is on
/// its way, further taps do nothing.
class _GameTable extends ConsumerStatefulWidget {
  const _GameTable();

  @override
  ConsumerState<_GameTable> createState() => _GameTableState();
}

class _GameTableState extends ConsumerState<_GameTable> {
  bool _busy = false;

  /// The game of the card that was tapped, while its room is being opened.
  GameType? _opening;

  Future<void> _open(Future<String> Function() open) async {
    if (_busy) return;
    setState(() => _busy = true);
    await enterRoom(context, ref, open);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _play(GameType game) async {
    if (_busy) return;
    _opening = game;
    await _open(() async => (await ref.read(roomsApiProvider).create(game)).id);
    if (mounted) setState(() => _opening = null);
  }

  Future<void> _joinWithCode() async {
    final code = await showJoinCodeDialog(context);
    if (code == null || !mounted) return;
    await _open(() async => (await ref.read(roomsApiProvider).joinByCode(code)).id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.homePickGame,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: HomeColors.text,
              fontSize: 24,
              fontWeight: FontWeight.w700,
              height: 1.3,
            ),
          ),
        ),
        const SizedBox(height: 14),
        GameCards(onPlay: _play, opening: _opening, enabled: !_busy),
        const SizedBox(height: 16),
        OutlinedButton(
          key: const Key('home-join-code'),
          onPressed: _busy ? null : _joinWithCode,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 52),
            backgroundColor: LammaColors.feltDark.withValues(alpha: 0.55),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white70,
            side: const BorderSide(color: LammaColors.partner, width: 1.5),
            textStyle: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          child: Text(l10n.homeJoinWithCode),
        ),
      ],
    );
  }
}

/// The player's rating and coins (Dec 31); the coins open the table look shop.
class _WalletLine extends ConsumerStatefulWidget {
  const _WalletLine();

  @override
  ConsumerState<_WalletLine> createState() => _WalletLineState();
}

class _WalletLineState extends ConsumerState<_WalletLine> {
  @override
  void initState() {
    super.initState();
    // A match may have ended, or a look been bought, since Home last showed.
    Future.microtask(() {
      if (mounted) unawaited(ref.read(walletProvider.notifier).refresh());
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final wallet = ref.watch(walletProvider).valueOrNull;
    if (wallet == null) return const SizedBox.shrink();
    final rating = signedPoints(wallet.rating);
    Widget chip(Key key, IconData icon, String text, String label, {VoidCallback? onTap}) =>
        Semantics(
          label: label,
          button: onTap != null,
          excludeSemantics: true,
          child: InkWell(
            key: key,
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: HomeColors.brand),
                  const SizedBox(width: 3),
                  Text(
                    text,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: HomeColors.text,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Wrap(
        spacing: 10,
        children: [
          chip(const Key('home-rating'), Icons.star_rounded, rating, l10n.walletRating(rating)),
          chip(
            const Key('home-coins'),
            Icons.monetization_on_rounded,
            '${wallet.coins}',
            l10n.walletCoins(wallet.coins),
            onTap: () => context.push(AppRoutes.tableLook),
          ),
        ],
      ),
    );
  }
}

/// A game still being played, or a lobby, that the player sits in (Dec 31): one tap goes back to
/// it. Nothing when they sit in none.
class _BackToGame extends ConsumerStatefulWidget {
  const _BackToGame();

  @override
  ConsumerState<_BackToGame> createState() => _BackToGameState();
}

class _BackToGameState extends ConsumerState<_BackToGame> {
  @override
  void initState() {
    super.initState();
    // Where the player sits may have changed since Home last showed.
    Future.microtask(() {
      if (mounted) ref.invalidate(myRoomProvider);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final room = ref.watch(myRoomProvider).valueOrNull;
    if (room == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        key: const Key('home-back-to-game'),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 10, 10),
        decoration: BoxDecoration(
          color: HomeColors.panel,
          border: Border.all(color: HomeColors.brand, width: 1.5),
          borderRadius: BorderRadius.circular(LammaRadii.card),
        ),
        child: Row(
          children: [
            const Icon(Icons.style, color: HomeColors.brand),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                room.playing ? l10n.homeBackGame : l10n.homeBackRoom(room.code),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: HomeColors.text,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              key: const Key('home-back-to-game-go'),
              onPressed: () => goBackTo(context, room),
              child: Text(l10n.homeBackAction),
            ),
          ],
        ),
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
          color: HomeColors.panel,
          border: Border.all(color: HomeColors.panelLine),
          borderRadius: BorderRadius.circular(LammaRadii.card),
        ),
        child: Text(
          l10n.homeNoInvites,
          key: const Key('home-no-invites'),
          style: const TextStyle(fontSize: 14, color: HomeColors.muted, height: 1.5),
        ),
      );
    }
    return RowsCard(
      color: HomeColors.panel,
      border: HomeColors.panelLine,
      divider: HomeColors.panelLine,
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
              inviteText(l10n, widget.invite),
              // On a narrow phone the whole invitation is readable, the game's name included.
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.4,
                color: HomeColors.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: Key('invite-decline-${widget.invite.roomId}'),
            style: TextButton.styleFrom(foregroundColor: HomeColors.link),
            onPressed: _busy ? null : _decline,
            child: Text(l10n.homeInviteDecline),
          ),
          FilledButton(
            key: Key('invite-accept-${widget.invite.roomId}'),
            style: FilledButton.styleFrom(
              backgroundColor: LammaColors.gold,
              foregroundColor: LammaColors.ink,
              padding: const EdgeInsets.symmetric(horizontal: 16),
            ),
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
                  color: HomeColors.text,
                  child: Avatar(
                    userId: friend.user.id,
                    name: friend.user.displayName,
                    imageUrl: friend.user.avatarUrl,
                    size: 56,
                    dotColor: PresenceColors.of(friend.presence),
                    dotRing: LammaColors.feltDark,
                    semanticLabel:
                        '${friend.user.displayName}, ${presenceText(l10n, friend.presence)}',
                  ),
                ),
              _StripItem(
                key: const Key('home-add-friend'),
                label: l10n.homeAddFriend,
                color: HomeColors.muted,
                onTap: () => context.go('${AppRoutes.friends}?tab=${FriendsTab.search.name}'),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: HomeColors.addRing, width: 2),
                  ),
                  child: const Icon(Icons.add, color: HomeColors.muted),
                ),
              ),
            ],
          ),
        ),
        Text(
          present.isEmpty ? l10n.homeNoFriendsOnline : l10n.homeBusyLegend,
          key: const Key('home-online-note'),
          style: const TextStyle(fontSize: 12, color: HomeColors.muted),
        ),
      ],
    );
  }
}

class _StripItem extends StatelessWidget {
  const _StripItem({
    required this.label,
    required this.child,
    required this.color,
    this.onTap,
    super.key,
  });

  final String label;
  final Widget child;
  final Color color;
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
            style: TextStyle(fontSize: 13, color: color),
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
