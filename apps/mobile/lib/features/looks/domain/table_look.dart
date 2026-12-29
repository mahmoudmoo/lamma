import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/domain/classic_felt.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

/// Paints a whole table of [size]. [safe] is what the phone covers at the edges (status bar, notch),
/// so a frame or an ornament can stay clear of it.
typedef TablePainter = void Function(Canvas canvas, Size size, EdgeInsets safe);

/// Paints a card back of [size], edges included.
typedef CardBackPainter = void Function(Canvas canvas, Size size);

/// How one player's card table looks: its background, its colours and its card back. Card faces are
/// the same in every look.
///
/// Every look is dark: names, turns and scores on it are white. `table_look_contrast_test.dart`
/// measures all of [choices], so a look cannot be added with text that is hard to read.
@immutable
class TableLook {
  const TableLook({
    required this.id,
    required this.name,
    required this.table,
    required this.cardBack,
    required this.box,
    required this.boxLight,
    required this.accent,
    required this.accentOnTable,
    required this.softText,
    required this.label,
    required this.partner,
    required this.outline,
    required this.auto,
    required this.onAuto,
    this.background,
  });

  /// The table every player had before looks, used while the milestone's flag is off.
  static const original = TableLook(
    id: 'original',
    name: _classicFeltName,
    table: LammaColors.felt,
    cardBack: paintClassicFeltCardBack,
    box: LammaColors.feltDark,
    boxLight: LammaColors.feltLight,
    accent: LammaColors.gold,
    accentOnTable: LammaColors.gold,
    softText: Color(0xFFCFE3DA),
    label: LammaColors.partner,
    partner: LammaColors.partner,
    outline: Color(0xFF5E9C86),
    auto: Color(0xFF5E9C86),
    onAuto: Colors.white,
  );

  /// Green cloth with a thin gold frame: the default.
  static const classicFelt = TableLook(
    id: 'classic-felt',
    name: _classicFeltName,
    background: paintClassicFelt,
    table: LammaColors.felt,
    cardBack: paintClassicFeltCardBack,
    // Darker than the cloth's dark edges, where the header's buttons and the scores are.
    box: Color(0xFF04261B),
    boxLight: LammaColors.feltLight,
    accent: LammaColors.gold,
    accentOnTable: Color(0xFFFFD58A),
    softText: Color(0xFFE4F0EA),
    label: LammaColors.partner,
    partner: LammaColors.partner,
    outline: LammaColors.partner,
    auto: Color(0xFFCFE3DA),
    onAuto: LammaColors.ink,
  );

  /// Every look a player can pick, in the picker's order; the first is the default.
  static const List<TableLook> choices = [classicFelt];

  /// The look saved as [id]. One this build does not know (an older app after a newer one, or a
  /// look that was dropped) falls back to the default.
  static TableLook byId(String? id) =>
      choices.firstWhere((look) => look.id == id, orElse: () => choices.first);

  /// What the device remembers. Never change it once released: players would lose their choice.
  final String id;

  final String Function(AppLocalizations l10n) name;

  /// Null draws plain [table].
  final TablePainter? background;
  final CardBackPainter cardBack;

  /// The table's main colour, under [background] while it is being drawn.
  final Color table;

  /// Chips, score boxes, round buttons and the ring of a seat that is waiting.
  final Color box;

  /// A raised [box], such as the lower steps of the podium.
  final Color boxLight;

  /// The seat to move, the highest call and the winner; ink is written on it. Also text on [box].
  final Color accent;

  /// [accent] for text straight on the table.
  final Color accentOnTable;

  /// Quiet text on the table, on [box] and on [boxLight].
  final Color softText;

  /// The small heading inside a [box].
  final Color label;

  /// The player's partner and team; ink is written on it. Also text on [box].
  final Color partner;

  /// Thin outlines on the table: the empty place for the player's card.
  final Color outline;

  /// The badge of a seat a bot is covering.
  final Color auto;
  final Color onAuto;
}

String _classicFeltName(AppLocalizations l10n) => l10n.lookClassicFelt;
