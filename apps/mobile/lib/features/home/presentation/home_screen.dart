import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/new_look.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/friends/application/friends_controller.dart';
import 'package:lamma/features/friends/presentation/friends_screen.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/home/presentation/game_cards.dart';
import 'package:lamma/features/home/presentation/home_background.dart';
import 'package:lamma/features/looks/presentation/look_paint.dart';
import 'package:lamma/features/rooms/application/invites_controller.dart';
import 'package:lamma/features/rooms/data/rooms_api.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/game_picker.dart';
import 'package:lamma/features/rooms/presentation/join_code_dialog.dart';
import 'package:lamma/features/rooms/presentation/room_entry.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';

/// Home (prototype `m-home`, LAM-52): who you are, the play card (open a room or join one by code,
/// LAM-60), the live invites inbox and the friends who are online now.
///
/// In the new look (LAM-80) it is a dark card table with one card per game in place of the play card.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(newLookEnabledProvider)
          ? const _DarkHome()
          : const Scaffold(
            body: SafeArea(
              child: _HomeContent(
                tone: HomeTone.light,
                padding: EdgeInsetsDirectional.fromSTEB(24, 20, 24, 24),
                play: _PlayCard(),
              ),
            ),
          );
}

class _DarkHome extends StatelessWidget {
  const _DarkHome();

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
                  return _HomeContent(
                    tone: HomeTone.dark,
                    padding: EdgeInsetsDirectional.fromSTEB(side, 20, side, 24),
                    play: const _GameTable(),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The colours of what both homes show: the light one, and the dark table of the new look.
@immutable
class HomeTone {
  const HomeTone({
    required this.page,
    required this.text,
    required this.muted,
    required this.brand,
    required this.panel,
    required this.panelLine,
    required this.panelDivider,
    required this.addRing,
    this.link,
    this.button,
    this.onButton,
    this.buttonPadding,
    this.inviteLines = 2,
  });

  static const light = HomeTone(
    page: LammaColors.ground,
    text: LammaColors.ink,
    muted: LammaColors.muted,
    brand: LammaColors.felt,
    panel: LammaColors.surface,
    panelLine: LammaColors.line,
    panelDivider: Color(0xFFEEE8DC),
    addRing: Color(0xFFB9B09D),
  );

  static const dark = HomeTone(
    page: LammaColors.feltDark,
    text: Colors.white,
    muted: Color(0xFFE4F0EA),
    brand: Color(0xFFFFC95C),
    panel: LammaColors.feltLight,
    panelLine: Color(0xFF2F8567),
    panelDivider: Color(0xFF2F8567),
    addRing: LammaColors.partner,
    link: Color(0xFFFFD58A),
    button: LammaColors.gold,
    onButton: LammaColors.ink,
    // On a narrow phone the whole invitation is readable, the game's name included.
    buttonPadding: EdgeInsets.symmetric(horizontal: 16),
    inviteLines: 6,
  );

  /// Behind everything; the presence dot is cut out of it.
  final Color page;
  final Color text;
  final Color muted;
  final Color brand;

  /// The box of the invites, its edge and the lines inside it.
  final Color panel;
  final Color panelLine;
  final Color panelDivider;

  /// The empty circle that adds a friend.
  final Color addRing;

  /// Text and filled buttons; null keeps the theme's.
  final Color? link;
  final Color? button;
  final Color? onButton;
  final EdgeInsetsGeometry? buttonPadding;

  /// How many lines an invitation may take.
  final int inviteLines;
}

/// Home from top to bottom, with [play] (how to start a game) in the middle.
class _HomeContent extends ConsumerWidget {
  const _HomeContent({required this.tone, required this.padding, required this.play});

  final HomeTone tone;
  final EdgeInsetsGeometry padding;
  final Widget play;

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
                  Text(l10n.homeGreeting, style: TextStyle(fontSize: 13, color: tone.muted)),
                  Text(
                    me?.displayName ?? '',
                    key: const Key('home-name'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: tone.text),
                  ),
                ],
              ),
            ),
            Text(
              l10n.brandWordmark,
              style: TextStyle(fontFamily: 'Lalezar', fontSize: 34, color: tone.brand),
            ),
          ],
        ),
        const SizedBox(height: 18),
        play,
        _Heading(l10n.homeInvites, tone: tone),
        _Invites(tone: tone),
        _Heading(
          l10n.homeFriendsOnline,
          tone: tone,
          action: TextButton(
            key: const Key('home-see-all'),
            style: TextButton.styleFrom(foregroundColor: tone.link),
            onPressed: () => context.go(AppRoutes.friends),
            child: Text(l10n.homeSeeAll),
          ),
        ),
        _OnlineFriends(tone: tone),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.tone, this.action});

  final String text;
  final HomeTone tone;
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
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.text),
              ),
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

/// Opens rooms from Home, one at a time: while a request is on its way, further taps do nothing.
mixin _OpensRooms<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool _busy = false;

  Future<void> _open(Future<String> Function() open) async {
    if (_busy) return;
    setState(() => _busy = true);
    await enterRoom(context, ref, open);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _create(GameType game) =>
      _open(() async => (await ref.read(roomsApiProvider).create(game)).id);

  Future<void> _joinWithCode() async {
    final code = await showJoinCodeDialog(context);
    if (code == null || !mounted) return;
    await _open(() async => (await ref.read(roomsApiProvider).joinByCode(code)).id);
  }
}

class _PlayCardState extends ConsumerState<_PlayCard> with _OpensRooms {
  Future<void> _newRoom() async {
    final game = await showGamePicker(context, title: context.l10n.gamePickerTitle);
    if (game == null || !mounted) return;
    await _create(game);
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
            l10n.homeHeroTitle,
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

/// The new look's way to start: a card per game, or a code.
class _GameTable extends ConsumerStatefulWidget {
  const _GameTable();

  @override
  ConsumerState<_GameTable> createState() => _GameTableState();
}

class _GameTableState extends ConsumerState<_GameTable> with _OpensRooms {
  /// The game of the card that was tapped, while its room is being opened.
  GameType? _opening;

  Future<void> _play(GameType game) async {
    if (_busy) return;
    _opening = game;
    await _create(game);
    if (mounted) setState(() => _opening = null);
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
            style: TextStyle(
              color: HomeTone.dark.text,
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

class _Invites extends ConsumerWidget {
  const _Invites({required this.tone});

  final HomeTone tone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final invites = ref.watch(invitesControllerProvider).valueOrNull ?? const <RoomInvite>[];
    if (invites.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: tone.panel,
          border: Border.all(color: tone.panelLine),
          borderRadius: BorderRadius.circular(LammaRadii.card),
        ),
        child: Text(
          l10n.homeNoInvites,
          key: const Key('home-no-invites'),
          style: TextStyle(fontSize: 14, color: tone.muted, height: 1.5),
        ),
      );
    }
    return RowsCard(
      color: tone.panel,
      border: tone.panelLine,
      divider: tone.panelDivider,
      children: [
        for (final invite in invites)
          InviteRow(key: ValueKey('invite-row-${invite.roomId}'), invite: invite, tone: tone),
      ],
    );
  }
}

/// One invitation in the inbox: who sent it, Decline and Join.
class InviteRow extends ConsumerStatefulWidget {
  const InviteRow({required this.invite, this.tone = HomeTone.light, super.key});

  final RoomInvite invite;
  final HomeTone tone;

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
    final tone = widget.tone;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Avatar(userId: from.id, name: from.displayName, imageUrl: from.avatarUrl, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              inviteText(l10n, widget.invite),
              maxLines: tone.inviteLines,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.4,
                color: tone.text,
              ),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: Key('invite-decline-${widget.invite.roomId}'),
            style: TextButton.styleFrom(foregroundColor: tone.link),
            onPressed: _busy ? null : _decline,
            child: Text(l10n.homeInviteDecline),
          ),
          FilledButton(
            key: Key('invite-accept-${widget.invite.roomId}'),
            style: FilledButton.styleFrom(
              backgroundColor: tone.button,
              foregroundColor: tone.onButton,
              padding: tone.buttonPadding,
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
  const _OnlineFriends({required this.tone});

  final HomeTone tone;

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
                  color: tone.text,
                  child: Avatar(
                    userId: friend.user.id,
                    name: friend.user.displayName,
                    imageUrl: friend.user.avatarUrl,
                    size: 56,
                    dotColor: PresenceColors.of(friend.presence),
                    dotRing: tone.page,
                    semanticLabel:
                        '${friend.user.displayName}, ${presenceText(l10n, friend.presence)}',
                  ),
                ),
              _StripItem(
                key: const Key('home-add-friend'),
                label: l10n.homeAddFriend,
                color: tone.muted,
                onTap: () => context.go('${AppRoutes.friends}?tab=${FriendsTab.search.name}'),
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: tone.addRing, width: 2),
                  ),
                  child: Icon(Icons.add, color: tone.muted),
                ),
              ),
            ],
          ),
        ),
        Text(
          present.isEmpty ? l10n.homeNoFriendsOnline : l10n.homeBusyLegend,
          key: const Key('home-online-note'),
          style: TextStyle(fontSize: 12, color: tone.muted),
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
