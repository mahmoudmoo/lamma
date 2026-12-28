import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// The light sheet at the bottom of the felt that holds a move's choices.
class _PanelSheet extends StatelessWidget {
  const _PanelSheet({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      color: LammaColors.ground,
      borderRadius: BorderRadius.vertical(top: Radius.circular(LammaRadii.sheet)),
    ),
    padding: const EdgeInsetsDirectional.fromSTEB(20, 18, 20, 18),
    child: DefaultTextStyle.merge(style: const TextStyle(color: LammaColors.ink), child: child),
  );
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle({required this.title, required this.hint});

  final String title;
  final InlineSpan hint;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Expanded(
        child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
      ),
      Text.rich(hint, style: const TextStyle(fontSize: 13, color: LammaColors.muted)),
    ],
  );
}

const _buttonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);

ButtonStyle _outlined() => OutlinedButton.styleFrom(
  minimumSize: const Size(0, 52),
  backgroundColor: LammaColors.surface,
  foregroundColor: LammaColors.ink,
  side: const BorderSide(color: Color(0xFFD8D1C2)),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
  padding: const EdgeInsets.symmetric(horizontal: 14),
);

ButtonStyle _primary() => FilledButton.styleFrom(
  minimumSize: const Size(0, 52),
  backgroundColor: LammaColors.felt,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
);

/// The call phase (GAME_RULES §3): a number of tricks, a trump, then Call — or Pass, or Dash
/// Call. Every choice is enabled strictly from the seat's legal moves.
class CallPanel extends StatefulWidget {
  const CallPanel({
    required this.legal,
    required this.highestCall,
    required this.minCall,
    required this.pending,
    required this.onAction,
    super.key,
  });

  final List<MatchAction> legal;
  final Bid? highestCall;

  /// The lowest call allowed, for the hint before anyone called.
  final int minCall;

  /// The move sent and waiting for its answer, if any: every button waits with it.
  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  State<CallPanel> createState() => _CallPanelState();
}

class _CallPanelState extends State<CallPanel> {
  late int _tricks;
  Trump? _trump;

  Iterable<CallAction> get _calls => widget.legal.whereType<CallAction>();

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(CallPanel old) {
    super.didUpdateWidget(old);
    if (old.legal != widget.legal) _reset();
  }

  void _reset() {
    final calls = _calls.toList();
    _tricks = calls.isEmpty ? widget.minCall : calls.map((c) => c.tricks).reduce(_min);
    _pickTrump();
  }

  static int _min(int a, int b) => a < b ? a : b;
  static int _max(int a, int b) => a > b ? a : b;

  /// Keeps the chosen trump when it can still be called at this number, else the lowest one.
  void _pickTrump() {
    final allowed = [
      for (final trump in Trump.values)
        if (_calls.contains(CallAction(_tricks, trump))) trump,
    ];
    _trump = allowed.contains(_trump) ? _trump : (allowed.isEmpty ? null : allowed.first);
  }

  void _step(int by) => setState(() {
    _tricks += by;
    _pickTrump();
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final calls = _calls.toList();
    final busy = widget.pending != null;
    final low = calls.isEmpty ? _tricks : calls.map((c) => c.tricks).reduce(_min);
    final high = calls.isEmpty ? _tricks : calls.map((c) => c.tricks).reduce(_max);
    final highest = widget.highestCall;
    final trump = _trump;
    final call = trump == null ? null : CallAction(_tricks, trump);
    return _PanelSheet(
      key: const Key('call-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelTitle(
            title: l10n.tableCallTitle,
            hint:
                highest == null
                    ? TextSpan(text: l10n.tableMinCall(widget.minCall))
                    : calls.isEmpty
                    ? const TextSpan()
                    : sentenceWith(l10n.tableMustBeat, callSpan(l10n, highest)),
          ),
          const SizedBox(height: 14),
          // Nothing beats the highest call (13 Sans): say why only Pass is left, not just show it.
          if (calls.isEmpty && highest != null) ...[
            Text.rich(
              sentenceWith(l10n.tableNoHigherCall, callSpan(l10n, highest)),
              key: const Key('call-none-left'),
              style: const TextStyle(fontSize: 15, color: LammaColors.ink),
            ),
            const SizedBox(height: 14),
          ],
          if (calls.isNotEmpty) ...[
            _Stepper(
              value: _tricks,
              unit: l10n.tableTricks,
              onLess: busy || _tricks <= low ? null : () => _step(-1),
              onMore: busy || _tricks >= high ? null : () => _step(1),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final (i, option)
                    in const [
                      Trump.sans,
                      Trump.spades,
                      Trump.hearts,
                      Trump.diamonds,
                      Trump.clubs,
                    ].indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _TrumpChip(
                      trump: option,
                      selected: option == trump,
                      onTap:
                          busy || !calls.contains(CallAction(_tricks, option))
                              ? null
                              : () => setState(() => _trump = option),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              if (widget.legal.contains(const PassAction())) ...[
                OutlinedButton(
                  key: const Key('call-pass'),
                  style: _outlined(),
                  onPressed: busy ? null : () => widget.onAction(const PassAction()),
                  child: Text(l10n.tablePassed, style: _buttonText),
                ),
                const SizedBox(width: 8),
              ],
              if (widget.legal.contains(const DashCallAction())) ...[
                OutlinedButton(
                  key: const Key('call-dash'),
                  style: _outlined(),
                  onPressed: busy ? null : () => widget.onAction(const DashCallAction()),
                  child: Text(l10n.tableDashCall, style: _buttonText),
                ),
                const SizedBox(width: 8),
              ],
              if (calls.isNotEmpty)
                Expanded(
                  child: FilledButton(
                    key: const Key('call-submit'),
                    style: _primary(),
                    onPressed: busy || call == null ? null : () => widget.onAction(call),
                    child:
                        busy
                            ? Text(l10n.tablePending)
                            : call == null
                            ? Text(l10n.tableCallButton('$_tricks'))
                            : Text.rich(
                              sentenceWith(
                                l10n.tableCallButton,
                                callSpan(l10n, Bid(call.tricks, call.trump), onDark: true),
                              ),
                            ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.value, required this.unit, this.onLess, this.onMore});

  final int value;
  final String unit;
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget button(Key key, String label, IconData icon, VoidCallback? onTap) => Semantics(
      button: true,
      label: label,
      child: IconButton.filledTonal(
        key: key,
        onPressed: onTap,
        style: IconButton.styleFrom(
          fixedSize: const Size(48, 48),
          backgroundColor: const Color(0xFFEAE4D6),
          foregroundColor: LammaColors.ink,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: Icon(icon),
        tooltip: label,
      ),
    );
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: LammaColors.surface,
        border: Border.all(color: LammaColors.line),
        borderRadius: BorderRadius.circular(LammaRadii.control),
      ),
      child: Row(
        children: [
          button(const Key('call-fewer'), l10n.tableFewer, Icons.remove, onLess),
          Expanded(
            child: Column(
              children: [
                Text(
                  '$value',
                  key: const Key('call-count'),
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w700, height: 1.1),
                ),
                Text(unit, style: const TextStyle(fontSize: 12, color: LammaColors.muted)),
              ],
            ),
          ),
          button(const Key('call-more'), l10n.tableMore, Icons.add, onMore),
        ],
      ),
    );
  }
}

class _TrumpChip extends StatelessWidget {
  const _TrumpChip({required this.trump, required this.selected, this.onTap});

  final Trump trump;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final suit = trump.suit;
    final enabled = onTap != null;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      label: suit?.symbol ?? context.l10n.tableSans,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Material(
          color: selected ? const Color(0xFFE5F0EB) : LammaColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side:
                selected
                    ? const BorderSide(color: LammaColors.felt, width: 2)
                    : const BorderSide(color: Color(0xFFD8D1C2)),
          ),
          child: InkWell(
            key: Key('call-trump-${trump.wire}'),
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(
              height: 48,
              child: Center(
                child: ExcludeSemantics(
                  child:
                      suit == null
                          ? Text(
                            context.l10n.tableSans,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                          )
                          : SuitIcon(suit, size: 22),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The estimation phase (GAME_RULES §4): a number from 0 to the call. The same number as the call
/// is a With, 0 is a Dash; a number the risk rule forbids is disabled and says why.
class EstimatePanel extends StatefulWidget {
  const EstimatePanel({
    required this.legal,
    required this.callerName,
    required this.contract,
    required this.pending,
    required this.onAction,
    super.key,
  });

  final List<MatchAction> legal;
  final String callerName;
  final Bid contract;
  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  State<EstimatePanel> createState() => _EstimatePanelState();
}

class _EstimatePanelState extends State<EstimatePanel> {
  int? _chosen;

  @override
  void didUpdateWidget(EstimatePanel old) {
    super.didUpdateWidget(old);
    if (old.legal != widget.legal) _chosen = null;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = widget.pending != null;
    final call = widget.contract.tricks;
    final allowed = {for (final action in widget.legal.whereType<EstimateAction>()) action.tricks};
    final blocked = [
      for (var n = 0; n <= call; n++)
        if (!allowed.contains(n)) n,
    ];
    final chosen = _chosen;
    return _PanelSheet(
      key: const Key('estimate-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _PanelTitle(
            title: l10n.tableEstimateTitle,
            hint: sentenceWith(
              (slot) => l10n.tableEstimateHint(widget.callerName, slot),
              callSpan(l10n, widget.contract),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              for (var n = 0; n <= call; n++)
                _EstimateChip(
                  value: n,
                  label:
                      n == call
                          ? l10n.tableWith
                          : n == 0
                          ? l10n.tableDash
                          : null,
                  selected: chosen == n,
                  blockedWhy: allowed.contains(n) ? null : l10n.tableRiskRule,
                  onTap: busy || !allowed.contains(n) ? null : () => setState(() => _chosen = n),
                ),
            ],
          ),
          if (blocked.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              l10n.tableRiskRule,
              key: const Key('estimate-risk-note'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: LammaColors.muted),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            key: const Key('estimate-submit'),
            style: _primary(),
            onPressed:
                busy || chosen == null ? null : () => widget.onAction(EstimateAction(chosen)),
            child: Text(
              busy
                  ? l10n.tablePending
                  : chosen == null
                  ? l10n.tableEstimateTitle
                  : l10n.tableEstimateButton(chosen),
              style: _buttonText,
            ),
          ),
        ],
      ),
    );
  }
}

class _EstimateChip extends StatelessWidget {
  const _EstimateChip({
    required this.value,
    required this.selected,
    this.label,
    this.blockedWhy,
    this.onTap,
  });

  final int value;
  final String? label;
  final bool selected;

  /// Why this number can't be chosen (the risk rule), shown as a tooltip.
  final String? blockedWhy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final chip = Opacity(
      opacity: enabled || blockedWhy == null ? 1 : 0.4,
      child: Material(
        color: selected ? const Color(0xFFE5F0EB) : LammaColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side:
              selected
                  ? const BorderSide(color: LammaColors.felt, width: 2)
                  : const BorderSide(color: Color(0xFFD8D1C2)),
        ),
        child: InkWell(
          key: Key('estimate-$value'),
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 52,
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('$value', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                if (label != null)
                  Text(label!, style: const TextStyle(fontSize: 11, color: LammaColors.muted)),
              ],
            ),
          ),
        ),
      ),
    );
    final why = blockedWhy;
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      child:
          why == null
              ? chip
              : Tooltip(message: why, triggerMode: TooltipTriggerMode.tap, child: chip),
    );
  }
}
