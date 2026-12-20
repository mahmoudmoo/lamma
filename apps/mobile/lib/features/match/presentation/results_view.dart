import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rooms/application/lobby_controller.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';

/// "a", "a and b", "a, b and c" in the app's language.
String joinNames(AppLocalizations l10n, List<String> names) {
  if (names.length < 2) return names.join();
  final comma = l10n.localeName == 'ar' ? '، ' : ', ';
  final head = names.sublist(0, names.length - 1).join(comma);
  return l10n.resultsAnd(head, names.last);
}

/// The match's results (`m-results`): who won, the podium, two of the player's own numbers, and
/// the way on. The host can ask the same table for a rematch; everyone else goes back to the
/// room's lobby, where the rematch waits for them, or home.
class ResultsView extends ConsumerStatefulWidget {
  const ResultsView({required this.table, super.key});

  final TableState table;

  @override
  ConsumerState<ResultsView> createState() => _ResultsViewState();
}

class _ResultsViewState extends ConsumerState<ResultsView> {
  bool _asking = false;

  TableState get _table => widget.table;

  String _name(AppLocalizations l10n, int seat) =>
      seat == _table.view.seat ? l10n.tableYou : seatName(l10n, _table, seat);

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

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = _table.view;
    final provider = lobbyControllerProvider(_table.roomId);
    ref.listen(provider, (previous, next) {
      final matchId = next.valueOrNull?.matchId;
      if (matchId != null && matchId != view.matchId) context.go(AppRoutes.match(matchId));
    });
    final room = ref.watch(provider).valueOrNull;
    final myId = ref.watch(sessionControllerProvider).user?.id ?? '';
    final lobby = room == null || room.exit != null ? null : room.lobby;
    final inRoom = lobby != null && lobby.status != RoomStatus.closed;
    final isHost = inRoom && lobby.isHost(myId);

    final ranking = view.ranking ?? _fallbackRanking(view);
    final winners = [
      for (final s in ranking)
        if (s.place == 1) s.seat,
    ];
    final title =
        winners.length == 1 && winners.single == view.seat
            ? l10n.resultsYouWon
            : winners.length == 1
            ? l10n.resultsWon(_name(l10n, winners.single))
            : l10n.resultsTie(joinNames(l10n, [for (final seat in winners) _name(l10n, seat)]));

    return ColoredBox(
      key: const Key('match-over'),
      color: LammaColors.felt,
      child: SafeArea(
        child: LayoutBuilder(
          builder:
              (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 24, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.resultsOver(view.history.length),
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 14, color: Color(0xFFCFE3DA)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            title,
                            key: const Key('results-title'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Lalezar',
                              fontSize: 40,
                              height: 1.2,
                              color: LammaColors.gold,
                            ),
                          ),
                          const SizedBox(height: 24),
                          _Podium(table: _table, ranking: ranking, nameOf: (s) => _name(l10n, s)),
                          if (ranking.length > 3)
                            for (final standing in ranking.skip(3))
                              _LowerPlace(
                                table: _table,
                                standing: standing,
                                name: _name(l10n, standing.seat),
                              ),
                          if (view.history.isNotEmpty) ...[
                            const SizedBox(height: 18),
                            _Stats(view: view),
                          ],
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
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: LammaColors.gold,
                                      ),
                                    ),
                              ),
                            ),
                          if (inRoom)
                            _GoldButton(
                              key: Key(isHost ? 'results-rematch' : 'results-back-to-room'),
                              label: isHost ? l10n.resultsRematch : l10n.resultsBackToRoom,
                              onPressed:
                                  _asking
                                      ? null
                                      : isHost
                                      ? () => unawaited(_rematch())
                                      : () => context.go(AppRoutes.room(_table.roomId)),
                            ),
                          if (inRoom) const SizedBox(height: 10),
                          SizedBox(
                            height: 50,
                            child: OutlinedButton(
                              key: const Key('match-back-home'),
                              onPressed: () => context.go(AppRoutes.home),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: Colors.white,
                                backgroundColor: Colors.transparent,
                                side: const BorderSide(color: Color(0xFF5E9C86)),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(LammaRadii.control),
                                ),
                              ),
                              child: Text(
                                l10n.resultsHome,
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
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
    );
  }

  /// Places from the totals, for a view that has none: tied totals share a place (1, 1, 3, 4).
  static List<Standing> _fallbackRanking(MatchView view) {
    final seats = [for (var s = 0; s < view.totals.length; s++) s]
      ..sort((a, b) => view.totals[b].compareTo(view.totals[a]));
    return [
      for (final seat in seats)
        Standing(
          seat,
          view.totals[seat],
          1 + seats.where((s) => view.totals[s] > view.totals[seat]).length,
        ),
    ];
  }
}

/// The first three places on steps: first in the middle, second at the start, third at the end.
class _Podium extends StatelessWidget {
  const _Podium({required this.table, required this.ranking, required this.nameOf});

  final TableState table;
  final List<Standing> ranking;
  final String Function(int seat) nameOf;

  static const _heights = [150.0, 110.0, 80.0];

  @override
  Widget build(BuildContext context) {
    final steps = [if (ranking.length > 1) 1, 0, if (ranking.length > 2) 2];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (final index in steps)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 5),
              child: _Step(
                table: table,
                standing: ranking[index],
                name: nameOf(ranking[index].seat),
                height: _heights[index],
              ),
            ),
          ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.table,
    required this.standing,
    required this.name,
    required this.height,
  });

  final TableState table;
  final Standing standing;
  final String name;
  final double height;

  @override
  Widget build(BuildContext context) {
    final first = standing.place == 1;
    final size = first ? 64.0 : 54.0;
    return Column(
      key: ValueKey('standing-${standing.seat}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: first ? Border.all(color: LammaColors.gold, width: 3) : null,
          ),
          child: PlayerAvatar(player: table.playerAt(standing.seat), name: name, size: size),
        ),
        const SizedBox(height: 6),
        Text(
          context.l10n.resultsNameTotal(name, '${standing.total}'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Container(
          height: height,
          alignment: Alignment.topCenter,
          padding: const EdgeInsets.only(top: 10),
          decoration: BoxDecoration(
            color: first ? LammaColors.gold : LammaColors.feltLight,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
          ),
          child: Text(
            '${standing.place}',
            style: TextStyle(
              fontSize: first ? 34 : 28,
              fontWeight: FontWeight.w700,
              color: first ? LammaColors.ink : const Color(0xFFCFE3DA),
            ),
          ),
        ),
      ],
    );
  }
}

/// Fourth place, under the podium.
class _LowerPlace extends StatelessWidget {
  const _LowerPlace({required this.table, required this.standing, required this.name});

  final TableState table;
  final Standing standing;
  final String name;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('standing-${standing.seat}'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: const BoxDecoration(
        color: LammaColors.feltDark,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      child: Row(
        children: [
          PlayerAvatar(player: table.playerAt(standing.seat), name: name, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Text('${standing.place} · $name', style: const TextStyle(fontSize: 14))),
          Text(
            '${standing.total}',
            textDirection: TextDirection.ltr,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

/// The player's best round and how often they took exactly what they said.
class _Stats extends StatelessWidget {
  const _Stats({required this.view});

  final MatchView view;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    SeatScore mine(RoundRecord record) => record.scores.firstWhere((s) => s.seat == view.seat);
    final best = view.history.reduce((a, b) => mine(b).total > mine(a).total ? b : a);
    final made = view.history.where((record) => mine(record).made).length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _StatCard(
            key: const Key('results-best-round'),
            label: l10n.resultsBestRound,
            value: l10n.resultsBestRoundValue(
              best.roundNumber,
              ltrIsolate(signedPoints(mine(best).total)),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _StatCard(
            key: const Key('results-made-it'),
            label: l10n.resultsMadeIt,
            value: l10n.resultsMadeItValue(made, view.history.length),
          ),
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: LammaColors.feltDark,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFFA9D1C1))),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        ],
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
          backgroundColor: LammaColors.gold,
          foregroundColor: LammaColors.ink,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
        ),
        child: Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    );
  }
}
