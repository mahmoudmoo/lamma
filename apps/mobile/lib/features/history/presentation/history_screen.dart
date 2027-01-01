import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/history/application/history_controller.dart';
import 'package:lamma/features/history/domain/history_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// "Dec 18, 2026 · 9:30 PM" in the app's language and the device's time zone.
String matchDateText(BuildContext context, DateTime at) {
  final local = at.toLocal();
  final material = MaterialLocalizations.of(context);
  final time = material.formatTimeOfDay(
    TimeOfDay.fromDateTime(local),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  return '${material.formatMediumDate(local)} · $time';
}

/// A past match's seat as the history shows it: "You" for the player.
String historyName(AppLocalizations l10n, MatchSummary match, int seat) =>
    seat == match.mySeat ? l10n.tableYou : playerName(l10n, match.players, seat);

/// The player's finished matches, newest first, a page at a time (LAM-62).
class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final history = ref.watch(historyControllerProvider);
    return Scaffold(
      appBar: AppBar(
        // Opened by its address, there is no page to go back to.
        leading: BackButton(
          onPressed: () => context.canPop() ? context.pop() : context.go(AppRoutes.home),
        ),
        title: Text(l10n.historyTitle),
      ),
      body: history.when(
        skipLoadingOnReload: true,
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (error, _) => _Failed(
              key: const Key('history-failed'),
              message: l10n.historyLoadFailed,
              onRetry: () => ref.invalidate(historyControllerProvider),
            ),
        data: (list) {
          if (list.items.isEmpty) return const _Empty();
          return ListView(
            key: const Key('history-list'),
            padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24),
            children: [
              RowsCard(children: [for (final match in list.items) _MatchRow(match: match)]),
              if (list.hasMore || list.moreFailed) ...[
                const SizedBox(height: 14),
                if (list.moreFailed)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      l10n.historyLoadFailed,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: LammaColors.muted),
                    ),
                  ),
                Center(
                  child:
                      list.loadingMore
                          ? const CircularProgressIndicator()
                          : OutlinedButton(
                            key: const Key('history-more'),
                            onPressed:
                                () => unawaited(
                                  ref.read(historyControllerProvider.notifier).loadMore(),
                                ),
                            child: Text(list.moreFailed ? l10n.actionRetry : l10n.historyLoadMore),
                          ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _MatchRow extends StatelessWidget {
  const _MatchRow({required this.match});

  final MatchSummary match;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final others = [
      for (final player in match.players)
        if (player.seat != match.mySeat) playerName(l10n, match.players, player.seat),
    ];
    final first = match.myPlace == 1;
    final comma = l10n.localeName == 'ar' ? '، ' : ', ';
    final date = matchDateText(context, match.endedAt);
    // Partners share a place (1, 1, 3, 3), so a team game says who won instead (TARNEEB_RULES §7).
    final (String line, String who, String place) = switch (match.gameType) {
      GameType.estimation => (date, others.join(comma), l10n.historyPlace(match.myPlace)),
      GameType.trix => (
        '${l10n.gameTrix} · $date',
        others.join(comma),
        l10n.historyPlace(match.myPlace),
      ),
      GameType.tarneeb => (
        '${l10n.gameTarneeb} · $date',
        l10n.historyWithAgainst(
          playerName(l10n, match.players, partnerOf(match.mySeat)),
          joinNames(l10n, [
            for (final seat in seatsOfTeam(1 - teamOfSeat(match.mySeat)))
              playerName(l10n, match.players, seat),
          ]),
        ),
        first ? l10n.historyWon : l10n.historyLost,
      ),
    };
    return InkWell(
      key: ValueKey('history-${match.id}'),
      onTap: () => unawaited(context.push(AppRoutes.historyMatch(match.id))),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line, style: const TextStyle(fontSize: 13, color: LammaColors.muted)),
                  const SizedBox(height: 2),
                  Text(
                    who,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  place,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: first ? LammaColors.success : LammaColors.muted,
                  ),
                ),
                Text(
                  pointsText(match.totalOf(match.mySeat)),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right, size: 20, color: LammaColors.muted),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Center(
      key: const Key('history-empty'),
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.style_outlined, size: 44, color: LammaColors.muted),
            const SizedBox(height: 12),
            Text(
              l10n.historyEmpty,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              l10n.historyEmptyBody,
              textAlign: TextAlign.center,
              style: const TextStyle(color: LammaColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({required this.message, required this.onRetry, super.key});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('history-retry'),
              onPressed: onRetry,
              child: Text(context.l10n.actionRetry),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared by the detail screen: the error with a retry button.
Widget historyFailed(String message, VoidCallback onRetry) =>
    _Failed(key: const Key('history-failed'), message: message, onRetry: onRetry);
