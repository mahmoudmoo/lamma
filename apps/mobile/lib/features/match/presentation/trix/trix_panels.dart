import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/domain/trix_models.dart';
import 'package:lamma/features/match/presentation/panel_parts.dart';
import 'package:lamma/features/match/presentation/playing_card_view.dart';
import 'package:lamma/features/match/presentation/trix/trix_texts.dart';

/// TRIX_RULES §3.3 — the king picks one of the games of the kingdom not played yet.
class ContractPanel extends StatelessWidget {
  const ContractPanel({
    required this.legal,
    required this.kingdom,
    required this.complex,
    required this.played,
    required this.pending,
    required this.onAction,
    super.key,
  });

  final List<MatchAction> legal;
  final int kingdom;
  final bool complex;
  final List<TrixContract> played;
  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final open = {for (final action in legal.whereType<ChooseContractAction>()) action.contract};
    return PanelSheet(
      key: const Key('trix-contract-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle(
            title: l10n.trixChooseTitle,
            hint: TextSpan(text: l10n.trixChooseHint(kingdom)),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final game in kingdomGames(complex: complex))
                SizedBox(
                  width: complex ? 166 : 108,
                  child: _GameButton(
                    game: game,
                    enabled: open.contains(game) && pending == null,
                    played: played.contains(game),
                    chosen: pending == ChooseContractAction(game),
                    onTap: () => onAction(ChooseContractAction(game)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GameButton extends StatelessWidget {
  const _GameButton({
    required this.game,
    required this.enabled,
    required this.played,
    required this.chosen,
    required this.onTap,
  });

  final TrixContract game;
  final bool enabled;
  final bool played;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final ink = enabled || chosen ? LammaColors.ink : LammaColors.muted;
    return OutlinedButton(
      key: ValueKey('trix-game-${game.wire}'),
      onPressed: enabled ? onTap : null,
      style: panelOutlined().copyWith(
        minimumSize: const WidgetStatePropertyAll(Size(0, 64)),
        backgroundColor: WidgetStatePropertyAll(
          chosen ? LammaColors.gold : (enabled ? LammaColors.surface : const Color(0xFFEDE8DC)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            trixContractName(l10n, game),
            textAlign: TextAlign.center,
            style: panelButtonText.copyWith(color: ink, fontSize: 14),
          ),
          Text(
            played ? l10n.trixPlayedGame : trixContractHint(l10n, game),
            textAlign: TextAlign.center,
            maxLines: 2,
            style: TextStyle(fontSize: 11, color: ink.withValues(alpha: 0.75)),
          ),
        ],
      ),
    );
  }
}

/// TRIX_RULES §6 — the player may double the K♥ or queens they hold, or none.
class DoublePanel extends StatefulWidget {
  const DoublePanel({
    required this.legal,
    required this.contract,
    required this.pending,
    required this.onAction,
    super.key,
  });

  final List<MatchAction> legal;
  final TrixContract contract;
  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  State<DoublePanel> createState() => _DoublePanelState();
}

class _DoublePanelState extends State<DoublePanel> {
  final Set<PlayingCard> _chosen = {};

  /// Every card that some legal answer doubles.
  List<PlayingCard> get _doublable =>
      {for (final action in widget.legal.whereType<DoubleAction>()) ...action.cards}.toList()
        ..sort();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cards = _doublable;
    final busy = widget.pending != null;
    return PanelSheet(
      key: const Key('trix-double-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTitle(
            title: '${trixContractName(l10n, widget.contract)} · ${l10n.trixDoubleTitle}',
            hint: TextSpan(text: l10n.trixDoubleHint),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            children: [
              for (final card in cards)
                GestureDetector(
                  key: ValueKey('trix-double-card-${card.id}'),
                  onTap:
                      busy
                          ? null
                          : () => setState(() {
                            if (!_chosen.remove(card)) _chosen.add(card);
                          }),
                  child: PlayingCardView(card: card, width: 58, selected: _chosen.contains(card)),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: const Key('trix-no-double'),
                  style: panelOutlined(),
                  onPressed: busy ? null : () => widget.onAction(const DoubleAction([])),
                  child: Text(l10n.trixNoDouble, style: panelButtonText),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const Key('trix-double'),
                  style: panelPrimary(),
                  onPressed:
                      busy || _chosen.isEmpty
                          ? null
                          : () => widget.onAction(DoubleAction(_chosen.toList()..sort())),
                  child: Text(l10n.trixDoubleButton, style: panelButtonText),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// TRIX_RULES §8.2 — with no card that fits the layout, the player passes.
class LayoutPassPanel extends StatelessWidget {
  const LayoutPassPanel({required this.pending, required this.onAction, super.key});

  final MatchAction? pending;
  final ValueChanged<MatchAction> onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PanelSheet(
      key: const Key('trix-pass-panel'),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.trixPassTitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('trix-pass'),
            style: panelPrimary(),
            onPressed: pending == null ? () => onAction(const PassAction()) : null,
            child: Text(l10n.trixPass, style: panelButtonText),
          ),
        ],
      ),
    );
  }
}
