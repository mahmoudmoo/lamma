import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/friends/presentation/friends_widgets.dart';
import 'package:lamma/features/looks/presentation/table_look_scope.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/deal_check_card.dart';
import 'package:lamma/features/match/presentation/live/live_scores.dart';
import 'package:lamma/features/match/presentation/table_games.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/features/rules/presentation/rules_sheet.dart';

/// The strip over the table: a gold tab that follows the finger down and brings every round of the
/// match, the totals, the last deal's check and the rules. A tap on the tab does the same. It
/// closes by drag, tap, a tap outside it, Escape or [ScoreStripState.close] (Back).
class ScoreStrip extends StatefulWidget {
  const ScoreStrip({required this.table, super.key});

  final TableState table;

  /// A drag this long opens or closes it; a shorter one falls back.
  static const pull = 50.0;
  static const settle = Duration(milliseconds: 250);

  @override
  State<ScoreStrip> createState() => ScoreStripState();
}

class ScoreStripState extends State<ScoreStrip> with SingleTickerProviderStateMixin {
  late final AnimationController _shown = AnimationController(
    vsync: this,
    duration: ScoreStrip.settle,
  )..addStatusListener(_onStatus);
  final GlobalKey _sheet = GlobalKey();
  final _tab = FocusNode(debugLabel: 'score strip');

  /// Where it rests, or is on its way to.
  bool _open = false;

  /// Any of the sheet can be seen, or a finger is about to pull it out.
  bool _visible = false;

  @override
  void dispose() {
    _shown.dispose();
    _tab.dispose();
    super.dispose();
  }

  /// Closes it; false when there was nothing to close.
  bool close() {
    if (!_open) return false;
    _moveTo(open: false);
    return true;
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !_open && _visible) {
      setState(() => _visible = false);
    }
  }

  void _moveTo({required bool open}) {
    setState(() {
      _open = open;
      _visible = true;
    });
    // So Escape reaches it, and Tab goes on into the sheet.
    if (open) _tab.requestFocus();
    final target = open ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context) || _shown.value == target) {
      _shown.value = target;
      // Setting a value it already has reports nothing.
      if (!open) setState(() => _visible = false);
    } else {
      unawaited(
        open
            ? _shown.animateTo(target, curve: Curves.easeOut)
            : _shown.animateBack(target, curve: Curves.easeOut),
      );
    }
  }

  /// The tab got its focus from a finger or the mouse, so it needs no focus ring.
  bool _touched = false;

  double get _height => _sheet.currentContext?.size?.height ?? 300;

  void _dragStart(DragStartDetails _) {
    _touched = true;
    _shown.stop();
    setState(() => _visible = true);
  }

  void _dragUpdate(DragUpdateDetails details) =>
      _shown.value += details.primaryDelta! / math.max(_height, 1);

  void _dragEnd(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    final pulled = _shown.value * _height;
    final open =
        speed.abs() > 300
            ? speed > 0
            : _open
            ? _height - pulled < ScoreStrip.pull
            : pulled > ScoreStrip.pull;
    _moveTo(open: open);
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).top;
    return LayoutBuilder(
      builder: (context, constraints) {
        final height = constraints.maxHeight;
        // Tall enough to be of use on a small screen, never over the player's hand on a phone.
        final most = math.max<double>(height * 0.62, math.min(height - 56, 400));
        return Stack(
          children: [
            if (_visible)
              Positioned.fill(
                child: GestureDetector(
                  key: const Key('score-strip-outside'),
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTap: () => _moveTo(open: false),
                  child: FadeTransition(
                    opacity: _shown,
                    child: const ColoredBox(color: Color(0x66000000)),
                  ),
                ),
              ),
            Align(
              alignment: Alignment.topCenter,
              child: CallbackShortcuts(
                bindings: {const SingleActivator(LogicalKeyboardKey.escape): close},
                child: GestureDetector(
                  onVerticalDragStart: _dragStart,
                  onVerticalDragUpdate: _dragUpdate,
                  onVerticalDragEnd: _dragEnd,
                  onVerticalDragCancel: () {
                    if (_shown.value != (_open ? 1 : 0)) _moveTo(open: _open);
                  },
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: AnimatedBuilder(
                      animation: _shown,
                      builder:
                          (context, sheet) => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Closed, the tab hangs under the phone's status bar; open, the sheet
                              // is behind it.
                              SizedBox(height: inset * (1 - _shown.value)),
                              if (sheet != null)
                                ClipRect(
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    heightFactor: _shown.value,
                                    child: sheet,
                                  ),
                                ),
                              _tabButton(context),
                            ],
                          ),
                      child:
                          _visible
                              ? ConstrainedBox(
                                key: _sheet,
                                constraints: BoxConstraints(maxHeight: most),
                                child: _Sheet(table: widget.table, inset: inset),
                              )
                              : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _tabButton(BuildContext context) => Semantics(
    container: true,
    button: true,
    expanded: _open,
    label: context.l10n.scoreStrip,
    child: InkWell(
      key: const Key('score-strip-tab'),
      focusNode: _tab,
      onTapDown: (_) => _touched = true,
      onFocusChange: (focused) {
        if (!focused) _touched = false;
      },
      onTap: () => _moveTo(open: !_open),
      splashFactory: NoSplash.splashFactory,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      // The tab is shorter than a finger: the rest of its 48 px is empty table.
      child: SizedBox(
        width: 124,
        height: 48,
        child: Align(
          alignment: Alignment.topCenter,
          child: ListenableBuilder(
            listenable: _tab,
            builder: (context, child) {
              final focused =
                  _tab.hasFocus &&
                  !_touched &&
                  FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
              return Container(
                key: const Key('score-strip-tab-face'),
                constraints: const BoxConstraints(minHeight: 30),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: TableLookScope.of(context).accent,
                  borderRadius: const BorderRadius.vertical(bottom: Radius.circular(14)),
                  border: Border.all(color: focused ? Colors.white : Colors.transparent, width: 2),
                ),
                child: child,
              );
            },
            child: ExcludeSemantics(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    _open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: LammaColors.ink,
                  ),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      context.l10n.scoreStrip,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: LammaColors.ink,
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
  );
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.table, required this.inset});

  final TableState table;

  /// What the phone covers at the top.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    final view = table.view;
    final live = tableGameOf(view.gameType).live;
    final grid = live.grid(l10n, table);
    final deal = live.lastDeal(table);
    return Material(
      key: const Key('score-strip'),
      color: look.box,
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, inset + 10, 12, 8),
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontSize: 13, color: Colors.white),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (grid == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    l10n.tableScoreboardEmpty,
                    key: const Key('score-strip-empty'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: look.softText),
                  ),
                )
              else
                ..._rounds(context, grid),
              const SizedBox(height: 8),
              if (deal != null) ...[
                Text(l10n.tarneebLastRound, style: TextStyle(fontSize: 12, color: look.label)),
                const SizedBox(height: 4),
                DealCheckCard(reveal: deal, gameType: view.gameType),
              ],
              Row(
                children: [
                  RulesLink(rules: view.houseRules, onDark: true),
                  // The strip may be over the table's own line, never over the fact itself.
                  if (view.status == MatchStatus.inRound && view.myTurn)
                    Expanded(
                      child: KeyedSubtree(
                        key: const Key('score-strip-turn'),
                        child: TurnLine(table: table),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _rounds(BuildContext context, ScoreGrid grid) {
    final l10n = context.l10n;
    final look = TableLookScope.of(context);
    final line = Border(bottom: BorderSide(color: look.label.withValues(alpha: 0.35)));
    const bold = TextStyle(fontWeight: FontWeight.w700);
    final scoreColumns = grid.headings.skip(grid.headings.length - grid.rounds.first.points.length);
    Widget row(List<Widget> cells, {BoxBorder? border}) => DecoratedBox(
      decoration: BoxDecoration(border: border),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(
          children: [
            for (final (i, cell) in cells.indexed)
              Expanded(
                flex: i == 0 ? 10 : grid.flex[i - 1],
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: cell),
              ),
          ],
        ),
      ),
    );
    Widget words(String text, TextStyle style) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: style,
    );
    // Smaller rather than cut.
    Widget number(String text, TextStyle style, {Key? key}) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(text, key: key, textDirection: TextDirection.ltr, style: style),
    );
    Widget spoken(String label, Widget child) =>
        Semantics(container: true, label: label, excludeSemantics: true, child: child);
    return [
      ExcludeSemantics(
        child: row([
          words(l10n.tableRoundColumn, bold),
          for (final heading in grid.headings) words(heading, bold),
        ], border: line),
      ),
      Flexible(
        child: SingleChildScrollView(
          key: const Key('score-strip-rounds'),
          // The latest rounds first in sight; the older ones are a scroll away.
          reverse: true,
          child: Column(
            children: [
              for (final round in grid.rounds)
                spoken(
                  [
                    l10n.historyRoundTitle(round.number),
                    if (round.bidLabel != null) round.bidLabel!,
                    for (final (i, name) in scoreColumns.indexed)
                      '$name ${ltrIsolate(signedPoints(round.points[i]))}',
                  ].join(', '),
                  KeyedSubtree(
                    key: ValueKey('strip-round-${round.number}'),
                    child: row([
                      words('${round.number}', const TextStyle()),
                      if (round.bid case final bid?)
                        Text.rich(
                          bid,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      for (final points in round.points)
                        number(
                          signedPoints(points),
                          TextStyle(
                            color:
                                points < 0 ? suitColorFor(Suit.hearts, onDark: true) : Colors.white,
                          ),
                        ),
                    ], border: line),
                  ),
                ),
            ],
          ),
        ),
      ),
      spoken(
        [
          l10n.tableTotal,
          for (final (i, heading) in grid.headings.indexed)
            '$heading ${ltrIsolate(grid.totals[i])}',
        ].join(', '),
        row([
          words(l10n.tableTotal, bold),
          for (final (i, total) in grid.totals.indexed)
            number(
              total,
              bold.copyWith(fontSize: 15, color: look.accent),
              key: ValueKey('strip-total-$i'),
            ),
        ]),
      ),
    ];
  }
}
