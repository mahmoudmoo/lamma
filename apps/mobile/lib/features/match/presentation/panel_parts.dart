import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/match/domain/playing_card.dart';
import 'package:lamma/features/match/presentation/suit_icon.dart';

/// The light sheet at the bottom of the felt that holds a move's choices.
class PanelSheet extends StatelessWidget {
  const PanelSheet({required this.child, super.key});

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

/// What the panel asks for, and a short hint at the end of the line.
class PanelTitle extends StatelessWidget {
  const PanelTitle({required this.title, required this.hint, super.key});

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

/// The text of a panel's buttons.
const panelButtonText = TextStyle(fontSize: 15, fontWeight: FontWeight.w700);

/// A panel's second choices (Pass).
ButtonStyle panelOutlined() => OutlinedButton.styleFrom(
  minimumSize: const Size(0, 52),
  backgroundColor: LammaColors.surface,
  foregroundColor: LammaColors.ink,
  side: const BorderSide(color: Color(0xFFD8D1C2)),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
  padding: const EdgeInsets.symmetric(horizontal: 14),
);

/// The panel's main button.
ButtonStyle panelPrimary() => FilledButton.styleFrom(
  minimumSize: const Size(0, 52),
  backgroundColor: LammaColors.felt,
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadii.control)),
);

/// A number of tricks, with fewer and more.
class TrickStepper extends StatelessWidget {
  const TrickStepper({
    required this.value,
    required this.unit,
    this.onLess,
    this.onMore,
    super.key,
  });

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

/// One trump to pick; disabled when it can't be chosen at this number.
class TrumpChip extends StatelessWidget {
  const TrumpChip({required this.trump, required this.selected, this.onTap, super.key});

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
