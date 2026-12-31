import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/presentation/live/motion/match_end.dart';
import 'package:lamma/features/match/presentation/live/score_felt.dart';
import 'package:lamma/features/match/presentation/table_games.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/application/lobby_controller.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/features/wallet/application/wallet_controller.dart';
import 'package:lamma/features/wallet/domain/wallet.dart';

/// The match's results (`m-results`): who won and by what, as the game shows it, and the way
/// on. The host can ask the same table for a rematch; everyone else goes back to the room's lobby,
/// where the rematch waits for them, or home.
class ResultsView extends ConsumerStatefulWidget {
  const ResultsView({required this.table, this.sawEnd = false, super.key});

  final TableState table;

  /// The player was at the table as the match ended, so its end is played (LAM-83).
  final bool sawEnd;

  @override
  ConsumerState<ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends ConsumerState<ResultsView> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    // The match just scored the player's rating and coins (Dec 31).
    Future.microtask(() {
      if (mounted) unawaited(ref.read(walletProvider.notifier).refresh());
    });
  }

  TableState get _table => widget.table;

  Future<void> _rematch() async {
    setState(() => _asking = true);
    try {
      await ref.read(lobbyControllerProvider(_table.roomId).notifier).rematch();
      if (mounted) context.go(AppRoutes.room(_table.roomId));
    } on Object catch (error) {
      if (mounted) {
        setState(() => _asking = false);
        showSnack(context, roomFailureText(context.l10n, error));
      }
    }
  }

  /// Dec 31: in Estimation, the player's place and the rating and coins it earned.
  String? _reward(AppLocalizations l10n) {
    final view = _table.view;
    if (view.gameType != GameType.estimation) return null;
    final place = view.ranking?.where((standing) => standing.seat == view.seat).firstOrNull?.place;
    if (place == null) return null;
    final reward = placeReward(place);
    final name = switch (place) {
      1 => l10n.placeKing,
      2 => l10n.placeSubKing,
      3 => l10n.placeSubKoz,
      _ => l10n.placeKoz,
    };
    return l10n.resultsReward(
      name,
      ltrIsolate(signedPoints(reward.rating)),
      ltrIsolate(signedPoints(reward.coins)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = _table.view;
    final provider = lobbyControllerProvider(_table.roomId);
    final room = ref.watch(provider).valueOrNull;
    final myId = ref.watch(sessionControllerProvider).user?.id ?? '';
    final lobby = room == null || room.exit != null ? null : room.lobby;
    final inRoom = lobby != null && lobby.status != RoomStatus.closed;
    final isHost = inRoom && lobby.isHost(myId);

    final results = tableGameOf(view.gameType).results(l10n, _table);

    final look = TableLookScope.of(context);

    return KeyedSubtree(
      key: const Key('match-over'),
      child: MatchEnd(
        play: widget.sawEnd && _table.live,
        won: results.won,
        child: SafeArea(
          child: LayoutBuilder(
            builder:
                (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: Padding(
                        // As wide as the table. Padding, not a narrower page: the wheel scrolls it
                        // from anywhere in the window.
                        padding: EdgeInsets.symmetric(
                          horizontal: math.max(20, (constraints.maxWidth - ScoreFelt.maxWidth) / 2),
                          vertical: 24,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              l10n.resultsOver(view.roundsScored),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 14, color: look.softText),
                            ),
                            const SizedBox(height: 4),
                            TitlePop(
                              child: Text(
                                results.title,
                                key: const Key('results-title'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Lalezar',
                                  fontSize: 40,
                                  height: 1.2,
                                  color: look.accentOnTable,
                                ),
                              ),
                            ),
                            if (_reward(l10n) case final reward?)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  reward,
                                  key: const Key('results-reward'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            const SizedBox(height: 24),
                            ...results.body,
                            const Spacer(),
                            const SizedBox(height: 24),
                            if (inRoom && !isHost && lobby.rematchUntil != null)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: Countdown(
                                  until: lobby.rematchUntil,
                                  builder:
                                      (context, left) => Text(
                                        l10n.lobbyRematch(clockText(left)),
                                        key: const Key('results-rematch-wait'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          color: look.accentOnTable,
                                        ),
                                      ),
                                ),
                              ),
                            if (inRoom)
                              _GoldButton(
                                key: Key(isHost ? 'results-rematch' : 'results-back-to-room'),
                                label: isHost ? results.rematchLabel : l10n.resultsBackToRoom,
                                onPressed:
                                    _asking
                                        ? null
                                        : isHost
                                        ? () => unawaited(_rematch())
                                        : () => context.go(AppRoutes.room(_table.roomId)),
                              ),
                            if (inRoom) const SizedBox(height: 10),
                            PaperClear(
                              child: SizedBox(
                                height: 50,
                                child: OutlinedButton(
                                  key: const Key('match-back-home'),
                                  onPressed: () => context.go(AppRoutes.home),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    backgroundColor: Colors.transparent,
                                    side: BorderSide(color: look.outline),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(LammaRadii.control),
                                    ),
                                  ),
                                  child: Text(
                                    l10n.resultsHome,
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
          ),
        ),
      ),
    );
  }
}

class _GoldButton extends StatelessWidget {
  const _GoldButton({required this.label, required this.onPressed, super.key});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: TableLookScope.of(context).accent,
          foregroundColor: LammaColors.ink,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}

/// One of the player's numbers, under the winners.
class StatCard extends StatelessWidget {
  const StatCard({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final look = TableLookScope.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: look.box, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: look.label)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}
