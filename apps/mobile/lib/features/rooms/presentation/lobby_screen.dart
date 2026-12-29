import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/realtime/realtime_client.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/chat/domain/chat_models.dart';
import 'package:lamma/features/chat/presentation/chat_sheet.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/application/lobby_controller.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/invite_friends_sheet.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/features/rules/data/rules_api.dart';
import 'package:lamma/features/rules/presentation/rules_sheet.dart';

/// A room's lobby (prototype `Lobby`, LAM-60): the code to share, four seats, invites, ready and
/// start. Kicks, a closed room and the match starting move the player on by themselves.
class LobbyScreen extends ConsumerStatefulWidget {
  const LobbyScreen({required this.roomId, super.key});

  final String roomId;

  @override
  ConsumerState<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends ConsumerState<LobbyScreen> {
  bool _busy = false;

  LobbyController get _controller => ref.read(lobbyControllerProvider(widget.roomId).notifier);

  /// Runs a lobby action, showing the server's refusal as a snack bar.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (error) {
      if (mounted) showSnack(context, roomFailureText(context.l10n, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmLeave(LobbyState lobby, String myId) async {
    final l10n = context.l10n;
    final leave = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            title: Text(l10n.lobbyLeaveTitle),
            content: Text(lobby.isHost(myId) ? l10n.lobbyLeaveHostBody : l10n.lobbyLeaveBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(l10n.actionCancel),
              ),
              FilledButton(
                key: const Key('lobby-leave-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(l10n.lobbyLeaveConfirm),
              ),
            ],
          ),
    );
    if (leave ?? false) await _run(_controller.leave);
  }

  Future<void> _invite(LobbyState lobby) async {
    final ids = await showInviteFriendsSheet(
      context,
      seatedIds: {for (final seat in lobby.players) seat.user.id},
    );
    if (ids == null || ids.isEmpty || !mounted) return;
    await _run(() async {
      await _controller.invite(ids);
      if (mounted) showSnack(context, context.l10n.invitesSent(ids.length));
    });
  }

  Future<void> _seatActions(LobbyState lobby, LobbySeat seat, String myId) async {
    final l10n = context.l10n;
    final isHost = lobby.isHost(myId);
    final actions = <(Key, IconData, String, Future<void> Function())>[
      if (seat is EmptySeat) ...[
        (
          const Key('seat-sit'),
          Icons.event_seat,
          l10n.lobbySitHere,
          () => _controller.sit(seat.seat),
        ),
        if (isHost) ...[
          (
            const Key('seat-add-bot'),
            Icons.smart_toy_outlined,
            l10n.lobbyAddBot,
            () => _controller.addBot(seat.seat),
          ),
          (
            const Key('seat-add-easy-bot'),
            Icons.smart_toy_outlined,
            l10n.lobbyAddEasyBot,
            () => _controller.addBot(seat.seat, level: BotLevel.easy),
          ),
        ],
      ],
      if (seat is BotSeat && isHost)
        (
          const Key('seat-remove-bot'),
          Icons.remove_circle_outline,
          l10n.lobbyRemoveBot,
          () => _controller.removeBot(seat.seat),
        ),
      if (seat is HumanSeat && isHost && seat.user.id != myId)
        (
          const Key('seat-kick'),
          Icons.person_remove_outlined,
          l10n.lobbyKick(seat.user.displayName),
          () => _controller.kick(seat.user.id),
        ),
    ];
    if (actions.isEmpty) return;
    final chosen = await showModalBottomSheet<Future<void> Function()>(
      context: context,
      showDragHandle: true,
      builder:
          (context) => SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (key, icon, label, run) in actions)
                  ListTile(
                    key: key,
                    leading: Icon(icon),
                    title: Text(label),
                    onTap: () => Navigator.of(context).pop(run),
                  ),
              ],
            ),
          ),
    );
    if (chosen != null) await _run(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = lobbyControllerProvider(widget.roomId);
    final myId = ref.watch(sessionControllerProvider).user?.id ?? '';

    ref.listen(provider, (previous, next) {
      final before = previous?.valueOrNull;
      final view = next.valueOrNull;
      if (view == null) return;
      if (view.matchId != null && before?.matchId == null) {
        context.go(AppRoutes.match(view.matchId!));
        return;
      }
      final exit = view.exit;
      if (exit != null && before?.exit == null) {
        final message = roomExitText(l10n, exit);
        if (message != null) showSnack(context, message);
        context.go(AppRoutes.home);
        return;
      }
      if (before != null &&
          !before.lobby.isHost(myId) &&
          view.lobby.isHost(myId) &&
          view.lobby.seatOf(myId) != null) {
        showSnack(context, l10n.lobbyNowHost);
      }
    });

    final async = ref.watch(provider);
    final view = async.valueOrNull;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (view == null) {
          context.go(AppRoutes.home);
        } else {
          unawaited(_confirmLeave(view.lobby, myId));
        }
      },
      child: Scaffold(
        body: SafeArea(
          child:
              view == null
                  ? async.hasError
                      ? _LoadFailed(error: async.error)
                      : const Center(child: CircularProgressIndicator())
                  : _LobbyBody(
                    lobby: view.lobby,
                    myId: myId,
                    busy: _busy,
                    onLeave: () => _confirmLeave(view.lobby, myId),
                    onSeat: (seat) => _seatActions(view.lobby, seat, myId),
                    onInvite: () => _invite(view.lobby),
                  ),
        ),
        // In the bar slot, not the body, so messages pop up above Ready and Start, never over them.
        bottomNavigationBar:
            view == null
                ? null
                : SafeArea(
                  top: false,
                  child: _LobbyFooter(
                    lobby: view.lobby,
                    myId: myId,
                    busy: _busy,
                    starting: view.matchId != null,
                    onReady: ({required ready}) => _run(() => _controller.setReady(ready: ready)),
                    onStart: () => _run(_controller.start),
                  ),
                ),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.lobbyLoadFailed,
              key: const Key('lobby-load-failed'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              roomFailureText(l10n, error),
              textAlign: TextAlign.center,
              style: const TextStyle(color: LammaColors.muted),
            ),
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('lobby-back-home'),
              onPressed: () => context.go(AppRoutes.home),
              child: Text(l10n.lobbyBackHome),
            ),
          ],
        ),
      ),
    );
  }
}

class _LobbyBody extends ConsumerWidget {
  const _LobbyBody({
    required this.lobby,
    required this.myId,
    required this.busy,
    required this.onLeave,
    required this.onSeat,
    required this.onInvite,
  });

  final LobbyState lobby;
  final String myId;
  final bool busy;
  final VoidCallback onLeave;
  final void Function(LobbySeat seat) onSeat;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final connection = ref.watch(roomsConnectionProvider).valueOrNull;
    final reconnecting = connection != null && connection != RealtimeStatus.connected;
    final hostName = lobby.host?.user.displayName ?? '';
    return Column(
      children: [
        if (reconnecting)
          Container(
            key: const Key('lobby-reconnecting'),
            width: double.infinity,
            color: LammaColors.gold.withValues(alpha: 0.25),
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 16),
            child: Text(
              l10n.lobbyReconnecting,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        if (lobby.rematchUntil != null)
          Container(
            key: const Key('lobby-rematch'),
            width: double.infinity,
            color: LammaColors.gold,
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Countdown(
              until: lobby.rematchUntil,
              builder:
                  (context, left) => Text(
                    l10n.lobbyRematch(clockText(left)),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                  ),
            ),
          ),
        Expanded(
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 20),
            children: [
              Row(
                children: [
                  IconButton(
                    key: const Key('lobby-leave'),
                    tooltip: l10n.lobbyLeave,
                    onPressed: busy ? null : onLeave,
                    icon: const BackButtonIcon(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            l10n.lobbyTitle(hostName),
                            key: const Key('lobby-title'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (ref.watch(tarneebEnabledProvider))
                          Text(
                            gameName(l10n, lobby.gameType),
                            key: const Key('lobby-game'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: LammaColors.felt,
                            ),
                          ),
                        Text(
                          l10n.lobbySeated(lobby.taken),
                          key: const Key('lobby-seated'),
                          style: const TextStyle(fontSize: 13, color: LammaColors.muted),
                        ),
                      ],
                    ),
                  ),
                  ChatButton(
                    roomId: lobby.id,
                    members: {
                      for (final seat in lobby.players)
                        seat.user.id: ChatMember(
                          userId: seat.user.id,
                          name: seat.user.displayName,
                          avatarUrl: seat.user.avatarUrl,
                        ),
                    },
                    onDark: false,
                  ),
                  const SizedBox(width: 4),
                  _CodeChip(code: lobby.code),
                ],
              ),
              const SizedBox(height: 16),
              if (lobby.gameType == GameType.tarneeb)
                _TeamTable(lobby: lobby, myId: myId, onSeat: busy ? null : onSeat)
              else
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.05,
                  children: [
                    for (final seat in lobby.seats)
                      _SeatTile(
                        key: ValueKey('seat-${seat.seat}'),
                        seat: seat,
                        lobby: lobby,
                        myId: myId,
                        onTap: busy ? null : () => onSeat(seat),
                      ),
                  ],
                ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                key: const Key('lobby-invite'),
                onPressed: busy || lobby.taken >= seatCount ? null : onInvite,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: Text(l10n.lobbyInviteFriends),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
              const SizedBox(height: 12),
              _RulesCard(lobby: lobby, myId: myId),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.mic_none, size: 20, color: LammaColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.lobbyVoiceNote,
                      style: const TextStyle(fontSize: 13, color: LammaColors.muted, height: 1.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The room's house rules at a glance (LAM-68). The host edits them before the match; the
/// others read them.
class _RulesCard extends ConsumerWidget {
  const _RulesCard({required this.lobby, required this.myId});

  final LobbyState lobby;
  final String myId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final editable = lobby.isHost(myId) && lobby.status == RoomStatus.lobby;
    return Material(
      color: LammaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LammaRadii.control),
        side: const BorderSide(color: LammaColors.line),
      ),
      child: InkWell(
        key: const Key('lobby-rules'),
        borderRadius: BorderRadius.circular(LammaRadii.control),
        onTap:
            () => unawaited(
              showRulesSheet(
                context,
                rules: lobby.rules,
                offerDefault: editable,
                note: editable ? l10n.rulesClearsReady : l10n.rulesHostOnly,
                onSave:
                    editable
                        ? (rules, {required asDefault}) async {
                          await ref
                              .read(lobbyControllerProvider(lobby.id).notifier)
                              .setRules(rules);
                          if (asDefault) await ref.read(rulesApiProvider).saveDefault(rules);
                        }
                        : null,
              ),
            ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              const Icon(Icons.rule_rounded, color: LammaColors.felt),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.rulesTitle,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      rulesSummary(l10n, lobby.rules),
                      key: const Key('lobby-rules-summary'),
                      style: const TextStyle(fontSize: 13, color: LammaColors.muted),
                    ),
                  ],
                ),
              ),
              RulesBadge(rules: lobby.rules),
              Icon(
                editable ? Icons.edit_outlined : Icons.chevron_right_rounded,
                size: 20,
                color: LammaColors.muted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The status line and the one main button (Start for the host, Ready for the others).
class _LobbyFooter extends StatelessWidget {
  const _LobbyFooter({
    required this.lobby,
    required this.myId,
    required this.busy,
    required this.starting,
    required this.onReady,
    required this.onStart,
  });

  final LobbyState lobby;
  final String myId;
  final bool busy;
  final bool starting;
  final void Function({required bool ready}) onReady;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isHost = lobby.isHost(myId);
    final mine = lobby.seatOf(myId);
    final hostName = lobby.host?.user.displayName ?? '';
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 16),
      decoration: const BoxDecoration(
        color: LammaColors.surface,
        border: Border(top: BorderSide(color: LammaColors.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            starting ? l10n.lobbyMatchStarting : _statusLine(l10n, isHost, mine, hostName),
            key: const Key('lobby-status'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: LammaColors.muted, height: 1.5),
          ),
          const SizedBox(height: 10),
          if (isHost)
            FilledButton(
              key: const Key('lobby-start'),
              onPressed: busy || starting || !lobby.canStart ? null : onStart,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(l10n.lobbyStart),
            )
          else if (mine != null && mine.ready)
            OutlinedButton(
              key: const Key('lobby-unready'),
              onPressed: busy || starting ? null : () => onReady(ready: false),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(l10n.lobbyCancelReady),
            )
          else
            FilledButton(
              key: const Key('lobby-ready'),
              onPressed: busy || starting || mine == null ? null : () => onReady(ready: true),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
              child: Text(l10n.lobbyImReady),
            ),
        ],
      ),
    );
  }

  String _statusLine(AppLocalizations l10n, bool isHost, HumanSeat? mine, String hostName) {
    final empty = lobby.taken < seatCount;
    if (isHost) {
      final waiting = lobby.notReady;
      final parts = [
        if (waiting.isNotEmpty)
          l10n.lobbyWaitingFor(
            waiting
                .map((seat) => seat.user.displayName)
                .join(l10n.localeName == 'ar' ? '، ' : ', '),
          )
        else
          l10n.lobbyAllReady,
        if (empty) l10n.lobbyEmptyGetBots,
      ];
      return parts.join(' · ');
    }
    if (mine != null && mine.ready) return l10n.lobbyWaitingForHost(hostName);
    return l10n.lobbyPressReady;
  }
}

class _CodeChip extends StatelessWidget {
  const _CodeChip({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Material(
      color: LammaColors.surface,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: LammaColors.line),
        borderRadius: BorderRadius.circular(LammaRadii.control),
      ),
      child: InkWell(
        key: const Key('lobby-copy-code'),
        borderRadius: BorderRadius.circular(LammaRadii.control),
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: code));
          if (context.mounted) showSnack(context, l10n.lobbyCodeCopied);
        },
        child: Tooltip(
          message: l10n.lobbyCopyCode,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Column(
              children: [
                Text(
                  l10n.lobbyCode,
                  style: const TextStyle(fontSize: 11, color: LammaColors.muted),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      code,
                      key: const Key('lobby-code'),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.copy, size: 16, color: LammaColors.muted),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The Tarneeb lobby's seats, laid out as at the table (TARNEEB_RULES §1): the player at the
/// bottom facing their partner, the other team left and right. Like the table, not mirrored in
/// Arabic.
class _TeamTable extends StatelessWidget {
  const _TeamTable({required this.lobby, required this.myId, required this.onSeat});

  final LobbyState lobby;
  final String myId;
  final void Function(LobbySeat seat)? onSeat;

  static const _tileHeight = 164.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mySeat = lobby.seatOf(myId)?.seat ?? 0;
    Widget tile(TableSide side) {
      final seat = lobby.seats.firstWhere((seat) => sideOf(seat.seat, mySeat) == side);
      final tap = onSeat;
      return SizedBox(
        height: _tileHeight,
        child: _SeatTile(
          key: ValueKey('seat-${seat.seat}'),
          seat: seat,
          lobby: lobby,
          myId: myId,
          // Partners are seats of the same parity: 0 and 2 against 1 and 3.
          myTeam: seat.seat.isEven == mySeat.isEven,
          onTap: tap == null ? null : () => tap(seat),
        ),
      );
    }

    Widget middle(TableSide side) => FractionallySizedBox(widthFactor: 0.5, child: tile(side));

    return Column(
      key: const Key('lobby-teams'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(child: middle(TableSide.top)),
        const SizedBox(height: 10),
        Row(
          textDirection: TextDirection.ltr,
          children: [
            Expanded(child: tile(TableSide.left)),
            const SizedBox(width: 12),
            Expanded(child: tile(TableSide.right)),
          ],
        ),
        const SizedBox(height: 10),
        Center(child: middle(TableSide.bottom)),
        const SizedBox(height: 10),
        Text(
          l10n.lobbyTeamsHint,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: LammaColors.muted, height: 1.5),
        ),
      ],
    );
  }
}

class _SeatTile extends StatelessWidget {
  const _SeatTile({
    required this.seat,
    required this.lobby,
    required this.myId,
    required this.onTap,
    this.myTeam,
    super.key,
  });

  /// Which team the seat plays for, as the viewer sees it; null in a game without teams.
  final bool? myTeam;

  final LobbySeat seat;
  final LobbyState lobby;
  final String myId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isHost = lobby.isHost(myId);
    final (Widget picture, String title, String subtitle, Color? accent) = switch (seat) {
      HumanSeat(:final user) => (
        Avatar(userId: user.id, name: user.displayName, imageUrl: user.avatarUrl, size: 56),
        user.id == myId ? '${user.displayName} · ${l10n.lobbyYou}' : user.displayName,
        lobby.isHost(user.id)
            ? l10n.lobbyHost
            : lobby.isReady(seat as HumanSeat)
            ? l10n.lobbyReady
            : l10n.lobbyNotReady,
        lobby.isReady(seat as HumanSeat) ? LammaColors.success : null,
      ),
      BotSeat(:final level) => (
        const CircleAvatar(
          radius: 28,
          backgroundColor: Color(0xFFE6EFEA),
          child: Icon(Icons.smart_toy_outlined, color: LammaColors.felt, size: 28),
        ),
        botLabel(l10n, level),
        '',
        null,
      ),
      EmptySeat() => (
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xFFB9B09D), width: 2),
          ),
          child: const Icon(Icons.add, color: LammaColors.muted),
        ),
        isHost ? l10n.lobbyAddBot : l10n.lobbySitHere,
        l10n.lobbyEmptySeat,
        null,
      ),
    };
    final readyMark = seat is HumanSeat && accent != null;
    final team = myTeam;
    final teamColor =
        team == null
            ? null
            : team
            ? LammaColors.felt
            : LammaColors.gold;
    return Semantics(
      button: onTap != null,
      label: seat is EmptySeat ? l10n.lobbyEmptySeat : null,
      child: Material(
        color: seat is EmptySeat ? Colors.transparent : LammaColors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: teamColor ?? (readyMark ? LammaColors.success : LammaColors.line),
            width:
                teamColor != null
                    ? 2
                    : readyMark
                    ? 1.5
                    : 1,
          ),
          borderRadius: BorderRadius.circular(LammaRadii.card),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(LammaRadii.card),
          onTap: seat is EmptySeat ? onTap : null,
          onLongPress: seat is EmptySeat ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (team != null) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: teamColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                      child: Text(
                        team ? l10n.lobbyYourTeam : l10n.lobbyOtherTeam,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: team ? Colors.white : LammaColors.ink,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                picture,
                const SizedBox(height: 8),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                if (subtitle.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (readyMark) ...[
                        const Icon(Icons.check_circle, size: 14, color: LammaColors.success),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: accent ?? LammaColors.muted),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
