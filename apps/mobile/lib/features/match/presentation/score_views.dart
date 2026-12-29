import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/deal_check_card.dart';
import 'package:lamma/features/rules/domain/room_rules.dart';
import 'package:lamma/features/rules/presentation/rules_sheet.dart';

/// The round's result (`m-round-score`): what the round was, a card per seat or team, the deal
/// check, and when the next round starts.
class RoundScoreView extends StatelessWidget {
  const RoundScoreView({
    required this.summary,
    required this.cards,
    required this.reveal,
    required this.rules,
    required this.secondsLeft,
    super.key,
  });

  /// The round in one line, above the title.
  final InlineSpan summary;

  /// Each seat's or team's score, as its game shows it.
  final List<Widget> cards;
  final DeckReveal reveal;
  final GameRules rules;
  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ColoredBox(
      key: const Key('round-score'),
      color: LammaColors.ground,
      child: SafeArea(
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: LammaColors.ink),
          child: ListView(
            padding: const EdgeInsetsDirectional.fromSTEB(20, 20, 20, 24),
            children: [
              Text.rich(summary, style: const TextStyle(fontSize: 13, color: LammaColors.muted)),
              const SizedBox(height: 4),
              Text(
                l10n.tableRoundResult,
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              for (final card in cards) ...[card, const SizedBox(height: 10)],
              const SizedBox(height: 4),
              DealCheckCard(reveal: reveal, gameType: rules.gameType),
              Align(alignment: AlignmentDirectional.centerStart, child: RulesLink(rules: rules)),
              const SizedBox(height: 8),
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

/// The score sheet: every scored round and the totals, in a [table] its game builds; null before
/// the first round is scored.
Future<void> showScoreSheet(BuildContext context, {required Table? table}) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final l10n = context.l10n;
        return SafeArea(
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
                if (table == null)
                  Text(
                    l10n.tableScoreboardEmpty,
                    key: const Key('scoreboard-empty'),
                    style: const TextStyle(color: LammaColors.muted),
                  )
                else
                  Flexible(child: SingleChildScrollView(child: table)),
              ],
            ),
          ),
        );
      },
    );

/// The line above the totals of a score sheet.
const scoreTotalsLine = BoxDecoration(border: Border(top: BorderSide(color: LammaColors.line)));

/// One cell of a score sheet.
Widget scoreCell(String text, {bool bold = false, bool ltr = false, Key? key}) => Padding(
  padding: _cellPadding,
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

/// A [scoreCell] with a drawn suit in it.
Widget scoreSpanCell(InlineSpan text) => Padding(
  padding: _cellPadding,
  child: Text.rich(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    textAlign: TextAlign.center,
    style: const TextStyle(fontSize: 13),
  ),
);

const _cellPadding = EdgeInsets.symmetric(vertical: 8, horizontal: 4);
