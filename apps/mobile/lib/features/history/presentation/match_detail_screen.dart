import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/history/application/history_controller.dart';
import 'package:lamma/features/history/domain/history_models.dart';
import 'package:lamma/features/history/presentation/history_screen.dart';
import 'package:lamma/features/match/domain/deal_check.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/match/presentation/tarneeb/tarneeb_texts.dart';
import 'package:lamma/features/match/presentation/trix/trix_texts.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/features/rules/presentation/rules_sheet.dart';

/// One past match (LAM-62): the final standings, then every round with its call, what each seat
/// said and took, the points, and a check of the deal against the code shown before the call.
class MatchDetailScreen extends ConsumerWidget {
  const MatchDetailScreen({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final detail = ref.watch(matchDetailProvider(matchId));
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.historyMatchTitle),
        actions: [
          if (detail.valueOrNull case final match?) RulesLink(rules: match.rules),
          const SizedBox(width: 8),
        ],
      ),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error:
            (error, _) => Center(
              key: const Key('history-failed'),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(matchLoadFailureText(l10n, error), textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const Key('history-retry'),
                      onPressed: () => ref.invalidate(matchDetailProvider(matchId)),
                      child: Text(l10n.actionRetry),
                    ),
                  ],
                ),
              ),
            ),
        data: (match) => _Detail(match: match),
      ),
    );
  }
}

String _name(AppLocalizations l10n, MatchDetail match, int seat) =>
    seat == match.mySeat ? l10n.tableYou : playerName(l10n, match.players, seat);

class _Detail extends StatelessWidget {
  const _Detail({required this.match});

  final MatchDetail match;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final standings = match.standings;
    const heading = TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: LammaColors.muted);
    return ListView(
      key: const Key('match-detail'),
      padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 20, 24),
      children: [
        Text(
          matchDateText(context, match.endedAt ?? match.startedAt),
          style: const TextStyle(fontSize: 13, color: LammaColors.muted),
        ),
        const SizedBox(height: 14),
        Text(l10n.historyStandings, style: heading),
        const SizedBox(height: 8),
        if (standings == null)
          Text(l10n.historyUnfinished, key: const Key('match-unfinished'))
        else
          RowsCard(
            children: [
              if (match.gameType == GameType.tarneeb)
                for (final team in _teamsByPlace(match, standings))
                  Padding(
                    key: ValueKey('detail-team-$team'),
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
                    child: TeamRow(
                      players: match.players,
                      team: team,
                      mySeat: match.mySeat,
                      value: pointsText(standings.firstWhere((s) => s.seat == team).total),
                    ),
                  )
              else
                for (final standing in standings)
                  Padding(
                    key: ValueKey('detail-standing-${standing.seat}'),
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 10, 14, 10),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${standing.place}',
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                          ),
                        ),
                        PlayerAvatar(
                          player: match.players.firstWhere((p) => p.seat == standing.seat),
                          name: _name(l10n, match, standing.seat),
                          size: 34,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _name(l10n, match, standing.seat),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          pointsText(standing.total),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
            ],
          ),
        if (match.rounds.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(l10n.historyRounds, style: heading),
          const SizedBox(height: 8),
          for (final round in match.rounds) ...[
            _RoundCard(match: match, round: round),
            const SizedBox(height: 10),
          ],
        ],
      ],
    );
  }
}

/// The winning team first; partners share a place and a total.
List<int> _teamsByPlace(MatchDetail match, List<Standing> standings) => [
  for (final standing in standings)
    if (standing.seat < 2) standing.seat,
];

class _RoundCard extends StatefulWidget {
  const _RoundCard({required this.match, required this.round});

  final MatchDetail match;
  final PastRound round;

  @override
  State<_RoundCard> createState() => _RoundCardState();
}

class _RoundCardState extends State<_RoundCard> {
  bool? _verified;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final round = widget.round;
    final reveal = round.reveal;
    return Container(
      key: ValueKey('round-${round.number}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: LammaColors.surface,
        border: Border.all(color: LammaColors.line),
        borderRadius: BorderRadius.circular(LammaRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.historyRoundTitle(round.number),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          ...switch (round) {
            HistoryRound() => _estimation(l10n, round),
            TarneebHistoryRound() => _tarneeb(l10n, round),
            TrixHistoryRound() => _trix(l10n, round),
          },
          const SizedBox(height: 10),
          if (reveal == null)
            Text(l10n.historyNotRevealed, style: _small)
          else if (_verified == null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: ValueKey('check-deal-${round.number}'),
                onPressed: () => setState(() => _verified = verifyDeal(reveal)),
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: Text(l10n.historyCheckDeal),
              ),
            )
          else
            Row(
              key: ValueKey('deal-result-${round.number}'),
              children: [
                Icon(
                  _verified! ? Icons.verified : Icons.error_outline,
                  size: 18,
                  color: _verified! ? LammaColors.success : LammaColors.redSuit,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    _verified! ? l10n.tableDealVerified : l10n.tableDealFailed,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _verified! ? LammaColors.success : LammaColors.redSuit,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  static const _small = TextStyle(fontSize: 12, color: LammaColors.muted);

  /// The call, then what each seat said, took and scored.
  List<Widget> _estimation(AppLocalizations l10n, HistoryRound round) {
    final match = widget.match;
    final caller = round.caller;
    final contract = round.contract;
    final scores = round.scores;
    return [
      if (caller != null && contract != null)
        Text.rich(
          sentenceWith(
            (call) => l10n.tableEstimateHint(_name(l10n, match, caller), call),
            callSpan(l10n, contract, iconSize: 13),
          ),
          style: const TextStyle(fontSize: 13, color: LammaColors.muted),
        )
      else if (scores != null || round.reveal != null)
        Text(l10n.historyAllPassed, style: const TextStyle(fontSize: 13, color: LammaColors.muted)),
      if (scores != null) ...[
        const SizedBox(height: 10),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(3),
            1: FlexColumnWidth(),
            2: FlexColumnWidth(),
            3: FlexColumnWidth(1.3),
          },
          children: [
            TableRow(
              children: [
                const SizedBox(),
                Text(l10n.historySaid, style: _small, textAlign: TextAlign.center),
                Text(l10n.historyTook, style: _small, textAlign: TextAlign.center),
                Text(l10n.historyPoints, style: _small, textAlign: TextAlign.center),
              ],
            ),
            for (var seat = 0; seat < scores.length; seat++)
              TableRow(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      _name(l10n, match, seat),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: seat == match.mySeat ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ),
                  _cell('${round.estimates?[seat] ?? '–'}'),
                  _cell('${round.tricks?[seat] ?? '–'}'),
                  _cell(signedPoints(scores[seat]), bold: true),
                ],
              ),
          ],
        ),
      ],
    ];
  }

  /// Who bought and how it went, then what each team took and scored.
  List<Widget> _tarneeb(AppLocalizations l10n, TarneebHistoryRound round) {
    final match = widget.match;
    final outcome = round.outcome;
    if (outcome == null) {
      return [
        if (round.reveal != null)
          Text(
            l10n.historyAllPassed,
            style: const TextStyle(fontSize: 13, color: LammaColors.muted),
          ),
      ];
    }
    final mine = teamOfSeat(match.mySeat);
    return [
      Text.rich(
        outcomeSpan(l10n, match.players, outcome, mySeat: match.mySeat),
        style: const TextStyle(fontSize: 13, color: LammaColors.muted),
      ),
      const SizedBox(height: 10),
      Table(
        columnWidths: const {
          0: FlexColumnWidth(3),
          1: FlexColumnWidth(1.3),
          2: FlexColumnWidth(1.3),
        },
        children: [
          TableRow(
            children: [
              const SizedBox(),
              Text(l10n.historyTook, style: _small, textAlign: TextAlign.center),
              Text(l10n.historyPoints, style: _small, textAlign: TextAlign.center),
            ],
          ),
          for (final team in [mine, 1 - mine])
            TableRow(
              key: ValueKey('round-${round.number}-team-$team'),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    teamLabel(l10n, team, mySeat: match.mySeat),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: team == mine ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                _cell('${outcome.tricks[team]}'),
                _cell(signedPoints(outcome.scores[team]), bold: true),
              ],
            ),
        ],
      ),
    ];
  }

  /// Whose kingdom and which game, then what each seat took and scored.
  List<Widget> _trix(AppLocalizations l10n, TrixHistoryRound round) {
    final match = widget.match;
    final king = round.king;
    final game = round.contract;
    final scores = round.scores;
    if (king == null || game == null || scores == null) return const [];
    final byTricks = game.byTricks;
    return [
      Text(
        '${l10n.trixKingdomOf(_name(l10n, match, king))} · ${trixContractName(l10n, game)}',
        style: const TextStyle(fontSize: 13, color: LammaColors.muted),
      ),
      const SizedBox(height: 10),
      Table(
        columnWidths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(), 2: FlexColumnWidth(1.3)},
        children: [
          TableRow(
            children: [
              const SizedBox(),
              Text(byTricks ? l10n.historyTook : '', style: _small, textAlign: TextAlign.center),
              Text(l10n.historyPoints, style: _small, textAlign: TextAlign.center),
            ],
          ),
          for (var seat = 0; seat < scores.length; seat++)
            TableRow(
              key: ValueKey('round-${round.number}-seat-$seat'),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    _name(l10n, match, seat),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: seat == match.mySeat ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                ),
                _cell(byTricks ? '${round.tricks?[seat] ?? '–'}' : ''),
                _cell(signedPoints(scores[seat]), bold: true),
              ],
            ),
        ],
      ),
    ];
  }

  static Widget _cell(String text, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      text,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      style: TextStyle(fontSize: 14, fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
    ),
  );
}
