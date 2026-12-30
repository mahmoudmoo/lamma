import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/panel_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// GAME_RULES §3.3 — the question that opens a round, before any call: Dash Call (promise to
/// take no trick at all) or not. Each player answers on their own turn.
class DashCallPanel extends StatelessWidget {
  const DashCallPanel({
    required this.legal,
    required this.pending,
    required this.onAction,
    super.key,
  });

  final List<MatchAction> legal;

  /// The move sent and waiting for its answer, if any: both buttons wait with it.
  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = pending != null;
    return PanelSheet(
      key: const Key('dash-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle(title: l10n.tableDashQuestion, hint: const TextSpan()),
          const SizedBox(height: 6),
          Text(
            l10n.tableDashQuestionHint,
            key: const Key('dash-hint'),
            style: const TextStyle(fontSize: 14, color: LammaColors.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('dash-no'),
                  style: panelOutlined(),
                  onPressed: busy ? null : () => onAction(const NoDashCallAction()),
                  child: Text(l10n.tableNoDashCall, style: panelButtonText),
                ),
              ),
              if (legal.contains(const DashCallAction())) ...[
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    key: const Key('dash-yes'),
                    style: panelPrimary(),
                    onPressed: busy ? null : () => onAction(const DashCallAction()),
                    child: Text(
                      busy ? l10n.tablePending : l10n.tableDashCall,
                      style: panelButtonText,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The call phase (GAME_RULES §3): a number of tricks, a trump, then Call — or Pass. Every choice
/// is enabled strictly from the seat's legal moves.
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
    return PanelSheet(
      key: const Key('call-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle(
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
            TrickStepper(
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
                    child: TrumpChip(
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
                  style: panelOutlined(),
                  onPressed: busy ? null : () => widget.onAction(const PassAction()),
                  child: Text(l10n.tablePassed, style: panelButtonText),
                ),
                const SizedBox(width: 8),
              ],
              if (calls.isNotEmpty)
                Expanded(
                  child: FilledButton(
                    key: const Key('call-submit'),
                    style: panelPrimary(),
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
    return PanelSheet(
      key: const Key('estimate-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle(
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
            style: panelPrimary(),
            onPressed:
                busy || chosen == null ? null : () => widget.onAction(EstimateAction(chosen)),
            child: Text(
              busy
                  ? l10n.tablePending
                  : chosen == null
                  ? l10n.tableEstimateTitle
                  : l10n.tableEstimateButton(chosen),
              style: panelButtonText,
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
