import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/estimation_models.dart';
import 'package:lamma/features/match/presentation/estimation/estimation_texts.dart';
import 'package:lamma/features/match/presentation/score_views.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// The last round's result: each seat's number, tricks and points row by row, the player first.
Widget estimationRoundScore(TableState table, {required int secondsLeft}) {
  final view = estimationView(table);
  final record = view.history.last;
  final order = [
    view.seat,
    ...[for (final s in record.scores) s.seat].where((s) => s != view.seat),
  ];
  return Builder(
    builder:
        (context) => RoundScoreView(
          summary: roundSummary(context.l10n, table, record.roundNumber),
          cards: [for (final seat in order) _ScoreCard(table: table, score: record.scores[seat])],
          reveal: record.reveal,
          rules: view.houseRules,
          secondsLeft: secondsLeft,
        ),
  );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.table, required this.score});

  final TableState table;
  final SeatScore score;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final me = score.seat == table.view.seat;
    final contract = estimationView(table).round.contract;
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
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: pointsColor(score.total),
                ),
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

/// Every scored round and the totals, one column per seat; null before the first.
Table? estimationScoreTable(AppLocalizations l10n, TableState table) {
  final view = estimationView(table);
  if (view.history.isEmpty) return null;
  final seats = [
    view.seat,
    for (var s = 0; s < 4; s++)
      if (s != view.seat) s,
  ];
  String name(int seat) => seat == view.seat ? l10n.tableYou : seatName(l10n, table, seat);
  return Table(
    columnWidths: const {0: IntrinsicColumnWidth()},
    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
    children: [
      TableRow(
        children: [
          scoreCell(l10n.tableRoundColumn, bold: true),
          for (final seat in seats) scoreCell(name(seat), bold: true),
        ],
      ),
      for (final record in view.history)
        TableRow(
          children: [
            scoreCell('${record.roundNumber}'),
            for (final seat in seats) scoreCell(signedPoints(record.scores[seat].total), ltr: true),
          ],
        ),
      TableRow(
        decoration: scoreTotalsLine,
        children: [
          scoreCell(l10n.tableTotal, bold: true),
          for (final seat in seats)
            scoreCell(
              '${view.totals[seat]}',
              bold: true,
              ltr: true,
              key: ValueKey('scoreboard-total-$seat'),
            ),
        ],
      ),
    ],
  );
}
