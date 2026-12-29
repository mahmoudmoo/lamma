import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/panel_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';

/// The bidding (TARNEEB_RULES §3): a number of tricks and a trump suit together, then Bid — or
/// Pass, which is final for the round. Every choice is enabled strictly from the seat's legal
/// moves, so a bid that does not beat the highest one can't be picked.
class BidPanel extends StatefulWidget {
  const BidPanel({
    required this.legal,
    required this.minBid,
    required this.highestBid,
    required this.highestBidder,
    required this.pending,
    required this.onAction,
    super.key,
  });

  final List<MatchAction> legal;

  /// The lowest number the rules allow, for the hint before anyone bids.
  final int minBid;
  final Bid? highestBid;

  /// Who made [highestBid], by name (or as the player's partner).
  final String? highestBidder;

  /// The move sent and waiting for its answer, if any: every button waits with it.
  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  State<BidPanel> createState() => _BidPanelState();
}

class _BidPanelState extends State<BidPanel> {
  late int _tricks;
  Trump? _trump;

  /// §4.2 — no Sans; high to low, as in the call panel.
  static const List<Trump> _suits = [Trump.spades, Trump.hearts, Trump.diamonds, Trump.clubs];

  Iterable<BidAction> get _bids => widget.legal.whereType<BidAction>();

  int get _lowest => _bids.map((bid) => bid.tricks).fold(maxTarneebBid, math.min);
  int get _highest => _bids.map((bid) => bid.tricks).fold(_lowest, math.max);

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void didUpdateWidget(BidPanel old) {
    super.didUpdateWidget(old);
    // The same choices sent again (a reconnect) keep what the player was picking.
    if (!listEquals(old.legal, widget.legal)) _reset();
  }

  void _reset() {
    _tricks = _lowest;
    _pickTrump();
  }

  /// Keeps the chosen suit when it can still be bid at this number, else the lowest one.
  void _pickTrump() {
    final allowed = [
      for (final trump in Trump.values)
        if (_bids.contains(BidAction(_tricks, trump))) trump,
    ];
    _trump = allowed.contains(_trump) ? _trump : allowed.firstOrNull;
  }

  void _step(int by) => setState(() {
    _tricks += by;
    _pickTrump();
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final busy = widget.pending != null;
    final trump = _trump;
    final bid = trump == null ? null : BidAction(_tricks, trump);
    return PanelSheet(
      key: const Key('bid-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.tarneebBidTitle,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          _highestLine(l10n),
          const SizedBox(height: 14),
          if (_bids.isNotEmpty) ...[
            TrickStepper(
              value: _tricks,
              unit: l10n.tableTricks,
              onLess: busy || _tricks <= _lowest ? null : () => _step(-1),
              onMore: busy || _tricks >= _highest ? null : () => _step(1),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final (i, option) in _suits.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: TrumpChip(
                      trump: option,
                      selected: option == trump,
                      onTap:
                          busy || !_bids.contains(BidAction(_tricks, option))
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
              OutlinedButton(
                key: const Key('bid-pass'),
                style: panelOutlined(),
                onPressed:
                    busy || !widget.legal.contains(const PassAction())
                        ? null
                        : () => widget.onAction(const PassAction()),
                child: Text(l10n.tablePassed, style: panelButtonText),
              ),
              const SizedBox(width: 8),
              if (bid != null)
                Expanded(
                  child: FilledButton(
                    key: const Key('bid-submit'),
                    style: panelPrimary(),
                    onPressed: busy ? null : () => widget.onAction(bid),
                    child:
                        busy
                            ? Text(l10n.tablePending)
                            : Text.rich(
                              sentenceWith(
                                l10n.tarneebBidButton,
                                callSpan(l10n, Bid(bid.tricks, bid.trump), onDark: true),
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

  /// "Highest bid 7 ♥ · Sara"; a long name gives way, never the bid.
  Widget _highestLine(AppLocalizations l10n) {
    const style = TextStyle(fontSize: 14, color: LammaColors.muted);
    final highest = widget.highestBid;
    if (highest == null) {
      return Text(l10n.tableMinCall(widget.minBid), key: const Key('bid-highest'), style: style);
    }
    return Row(
      key: const Key('bid-highest'),
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${l10n.tarneebHighestBid} '),
              TextSpan(
                children: [callSpan(l10n, highest)],
                style: const TextStyle(fontWeight: FontWeight.w700, color: LammaColors.ink),
              ),
              const TextSpan(text: ' · '),
            ],
          ),
          style: style,
        ),
        Flexible(
          child: Text(
            widget.highestBidder ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
      ],
    );
  }
}
