import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/deal_check.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// "Round 3 of 18 · Trump ♠ · Over +1": the round being scored, as the score sheet's first line.
InlineSpan roundSummary(AppLocalizations l10n, TableState table, int roundNumber) {
  final round = table.view.round;
  final contract = round.contract;
  final balance = balanceText(l10n, round);
  return TextSpan(
    children: [
      TextSpan(text: l10n.tableRound(roundNumber, table.view.rules.rounds)),
      if (contract != null) ...[
        const TextSpan(text: ' · '),
        sentenceWith(l10n.tableTrump, trumpSpan(l10n, contract.trump, iconSize: 13)),
      ],
      if (balance != null) TextSpan(text: ' · $balance'),
    ],
  );
}

/// "Over +1", "Under −2" or "Exactly 13", once estimation is over.
String? balanceText(AppLocalizations l10n, RoundView round) {
  final total = round.totalEstimate;
  if (total == null || round.balance == null) return null;
  return switch (round.balance!) {
    Balance.over => l10n.tableOver(total - 13),
    Balance.under => l10n.tableUnder(13 - total),
    Balance.exact => l10n.tableExact,
  };
}

/// The round's result (`m-round-score`): each seat's number, tricks and points row by row, the
/// deal check, and when the next round starts.
class RoundScoreView extends StatelessWidget {
  const RoundScoreView({
    required this.table,
    required this.record,
    required this.secondsLeft,
    super.key,
  });

  final TableState table;
  final RoundRecord record;
  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final me = table.view.seat;
    final order = [
      me,
      ...[for (final s in record.scores) s.seat].where((s) => s != me),
    ];
    return ColoredBox(
      key: const Key('round-score'),
      color: LammaColors.ground,
      child: SafeArea(
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: LammaColors.ink),
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 24),
            children: [
              Text.rich(
                roundSummary(l10n, table, record.roundNumber),
                style: const TextStyle(fontSize: 13, color: LammaColors.muted),
              ),
              const SizedBox(height: 4),
              Text(
                l10n.tableRoundResult,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              for (final seat in order) ...[
                _ScoreCard(table: table, score: record.scores[seat], caller: record.caller),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 4),
              DealCheckCard(reveal: record.reveal),
              const SizedBox(height: 16),
              Container(
                key: const Key('round-score-next'),
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: LammaColors.felt,
                  borderRadius: BorderRadius.circular(LammaRadii.control),
                ),
                child: Text(
                  l10n.tableNextRound(secondsLeft),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.table, required this.score, required this.caller});

  final TableState table;
  final SeatScore score;
  final int caller;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final me = score.seat == table.view.seat;
    final contract = table.view.round.contract;
    final line = switch (score.role) {
      'dashCall' => TextSpan(text: l10n.tableBadgeDashCall(score.tricks)),
      'dash' => TextSpan(text: l10n.tableBadgeDash(score.tricks)),
      'with' => TextSpan(text: l10n.tableBadgeWith(score.estimate, score.tricks)),
      'caller' when contract != null => sentenceWith(
        (slot) => l10n.tableBadgeCaller(slot, score.tricks),
        callSpan(l10n, contract, iconSize: 13),
      ),
      _ => TextSpan(text: l10n.tableBadgeSaid(score.estimate, score.tricks)),
    };
    final color = score.total >= 0 ? LammaColors.success : const Color(0xFFA12A22);
    return Container(
      key: ValueKey('round-score-row-${score.seat}'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: LammaColors.surface,
        border: Border.all(color: LammaColors.line),
        borderRadius: BorderRadius.circular(LammaRadii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SeatAvatar(table: table, seat: score.seat, size: 38, ring: false),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me ? l10n.tableYou : seatName(l10n, table, score.seat),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    Text.rich(line, style: const TextStyle(fontSize: 13, color: LammaColors.muted)),
                  ],
                ),
              ),
              Text(
                signedPoints(score.total),
                textDirection: TextDirection.ltr,
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
          if (score.rows.isNotEmpty) ...[
            const Divider(height: 17, color: Color(0xFFEEE8DC)),
            Text(
              [for (final row in score.rows) scoreRowText(l10n, score, row)].join(' · '),
              style: const TextStyle(fontSize: 12, height: 1.6, color: Color(0xFF4E5652)),
            ),
          ],
        ],
      ),
    );
  }
}

/// GAME_RULES §2.4 — recomputes the revealed deal's code and says whether it matches the one sent
/// before the call; Details shows both.
class DealCheckCard extends StatelessWidget {
  const DealCheckCard({required this.reveal, super.key});

  final DeckReveal reveal;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ok = verifyDeal(reveal);
    final tint = ok ? LammaColors.felt : const Color(0xFFA12A22);
    return Container(
      key: Key(ok ? 'deal-verified' : 'deal-failed'),
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: ok ? const Color(0xFFE5F0EB) : const Color(0xFFF8E3E1),
        border: Border.all(color: ok ? const Color(0xFFB9D6CA) : const Color(0xFFE6B4AF)),
        borderRadius: BorderRadius.circular(LammaRadii.card),
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.verified_user_outlined : Icons.gpp_bad_outlined, color: tint, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ok ? l10n.tableDealVerified : l10n.tableDealFailed,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tint),
                ),
                if (ok)
                  Text(
                    l10n.tableDealVerifiedBody,
                    style: const TextStyle(fontSize: 12, height: 1.5, color: Color(0xFF3F4743)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            key: const Key('deal-details'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              foregroundColor: tint,
              side: BorderSide(color: tint),
            ),
            onPressed:
                () => showDialog<void>(
                  context: context,
                  builder:
                      (context) => AlertDialog(
                        title: Text(ok ? l10n.tableDealVerified : l10n.tableDealFailed),
                        content: SelectableText.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${l10n.tableDealCode}\n',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: '${reveal.commitment}\n\n'),
                              TextSpan(
                                text: '${l10n.tableDealSalt}\n',
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              TextSpan(text: reveal.salt),
                            ],
                          ),
                          key: const Key('deal-details-text'),
                          style: const TextStyle(fontSize: 12, fontFamily: 'Inter'),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(),
                            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
                          ),
                        ],
                      ),
                ),
            child: Text(
              l10n.tableDealDetails,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Every scored round and the totals, one column per seat.
Future<void> showScoreboard(BuildContext context, TableState table) {
  final l10n = context.l10n;
  final view = table.view;
  final seats = [
    view.seat,
    for (var s = 0; s < 4; s++)
      if (s != view.seat) s,
  ];
  String name(int seat) => seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder:
        (context) => SafeArea(
          child: Padding(
            key: const Key('scoreboard'),
            padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.tableScoreboard,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                if (view.history.isEmpty)
                  Text(
                    l10n.tableScoreboardEmpty,
                    key: const Key('scoreboard-empty'),
                    style: const TextStyle(color: LammaColors.muted),
                  )
                else
                  Flexible(
                    child: SingleChildScrollView(
                      child: Table(
                        columnWidths: const {0: IntrinsicColumnWidth()},
                        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                        children: [
                          TableRow(
                            children: [
                              _cell(l10n.tableRoundColumn, bold: true),
                              for (final seat in seats) _cell(name(seat), bold: true),
                            ],
                          ),
                          for (final record in view.history)
                            TableRow(
                              children: [
                                _cell('${record.roundNumber}'),
                                for (final seat in seats)
                                  _cell(signedPoints(record.scores[seat].total), ltr: true),
                              ],
                            ),
                          TableRow(
                            decoration: const BoxDecoration(
                              border: Border(top: BorderSide(color: LammaColors.line)),
                            ),
                            children: [
                              _cell(l10n.tableTotal, bold: true),
                              for (final seat in seats)
                                _cell(
                                  '${view.totals[seat]}',
                                  bold: true,
                                  ltr: true,
                                  key: ValueKey('scoreboard-total-$seat'),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
  );
}

Widget _cell(String text, {bool bold = false, bool ltr = false, Key? key}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
  child: Text(
    text,
    key: key,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    textDirection: ltr ? TextDirection.ltr : null,
    style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w700 : FontWeight.w400),
  ),
);

/// The match is over: final places and totals, and the way home.
class MatchOverView extends StatelessWidget {
  const MatchOverView({required this.table, required this.onHome, super.key});

  final TableState table;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final view = table.view;
    final ranking = view.ranking ?? [for (var s = 0; s < 4; s++) Standing(s, view.totals[s], 0)];
    return ColoredBox(
      key: const Key('match-over'),
      color: LammaColors.ground,
      child: SafeArea(
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: LammaColors.ink),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.tableMatchOver,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 16),
                for (final standing in ranking) ...[
                  Container(
                    key: ValueKey('standing-${standing.seat}'),
                    padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
                    decoration: BoxDecoration(
                      color: LammaColors.surface,
                      border: Border.all(color: LammaColors.line),
                      borderRadius: BorderRadius.circular(LammaRadii.card),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${standing.place}',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                        ),
                        SeatAvatar(table: table, seat: standing.seat, size: 38, ring: false),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            standing.seat == view.seat
                                ? l10n.tableYou
                                : seatName(l10n, table, standing.seat),
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                        ),
                        Text(
                          '${standing.total}',
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                const Spacer(),
                FilledButton(
                  key: const Key('match-back-home'),
                  onPressed: onHome,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  child: Text(l10n.lobbyBackHome),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
