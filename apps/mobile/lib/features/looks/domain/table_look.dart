import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/domain/blue_zellige.dart';
import 'package:lamma/features/looks/domain/classic_felt.dart';
import 'package:lamma/features/looks/domain/coffee_shop.dart';
import 'package:lamma/features/looks/domain/football_stadium.dart';
import 'package:lamma/features/looks/domain/khayameya.dart';
import 'package:lamma/features/looks/domain/neon.dart';
import 'package:lamma/features/looks/domain/nile_night.dart';
import 'package:lamma/features/looks/domain/ramadan_night.dart';
import 'package:lamma/features/looks/domain/royal_palace.dart';
import 'package:lamma/features/looks/domain/space.dart';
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

  /// A wooden table with a brass tray.
  static const coffeeShop = TableLook(
    id: 'coffee-shop',
    name: _coffeeShopName,
    background: paintCoffeeShop,
    table: Color(0xFF5A351A),
    cardBack: paintCoffeeShopCardBack,
    box: Color(0xFF2A1507),
    boxLight: Color(0xFF4A2A12),
    accent: Color(0xFFE8C07A),
    accentOnTable: Color(0xFFFFE6BC),
    softText: Color(0xFFF6E8D4),
    label: Color(0xFFE3C9A4),
    partner: Color(0xFF8FD0D6),
    outline: Color(0xFFE3C9A4),
    auto: Color(0xFFF6E8D4),
    onAuto: LammaColors.ink,
  );

  /// Lit lanterns in a blue night.
  static const ramadanNight = TableLook(
    id: 'ramadan-night',
    name: _ramadanNightName,
    background: paintRamadanNight,
    table: Color(0xFF1B2350),
    cardBack: paintRamadanNightCardBack,
    box: Color(0xFF0C1130),
    boxLight: Color(0xFF2A3570),
    accent: Color(0xFFF0B94D),
    accentOnTable: Color(0xFFFFE4A8),
    softText: Color(0xFFE3E7FA),
    label: Color(0xFFB9C4F2),
    partner: Color(0xFFD9B3E6),
    outline: Color(0xFFB9C4F2),
    auto: Color(0xFFE3E7FA),
    onAuto: LammaColors.ink,
  );

  /// The sewn cloth of Egyptian tents.
  static const khayameya = TableLook(
    id: 'khayameya',
    name: _khayameyaName,
    background: paintKhayameya,
    table: Color(0xFF7B2020),
    cardBack: paintKhayameyaCardBack,
    box: Color(0xFF3A0B0B),
    boxLight: Color(0xFF5C1919),
    accent: Color(0xFFFAC775),
    accentOnTable: Color(0xFFFFE7BF),
    softText: Color(0xFFFBE6DC),
    label: Color(0xFFF0C4B0),
    partner: Color(0xFFA9CBEA),
    outline: Color(0xFFF0C4B0),
    auto: Color(0xFFFBE6DC),
    onAuto: LammaColors.ink,
  );

  /// Purple damask, gold lines and a crown.
  static const royalPalace = TableLook(
    id: 'royal-palace',
    name: _royalPalaceName,
    background: paintRoyalPalace,
    table: Color(0xFF43164A),
    cardBack: paintRoyalPalaceCardBack,
    box: Color(0xFF1D0622),
    boxLight: Color(0xFF4B1D54),
    accent: Color(0xFFE8C15A),
    accentOnTable: Color(0xFFFFE9A8),
    softText: Color(0xFFF2E1F6),
    label: Color(0xFFD9B6E2),
    partner: Color(0xFFD9B6E2),
    outline: Color(0xFFD9B6E2),
    auto: Color(0xFFF2E1F6),
    onAuto: LammaColors.ink,
  );

  /// Glowing tubes over a grid at night.
  static const neon = TableLook(
    id: 'neon',
    name: _neonName,
    background: paintNeon,
    table: Color(0xFF0D0B1E),
    cardBack: paintNeonCardBack,
    box: Color(0xFF1D1740),
    boxLight: Color(0xFF2E2560),
    accent: Color(0xFF3CF2E0),
    accentOnTable: Color(0xFFB5FFF7),
    softText: Color(0xFFE4E0FA),
    label: Color(0xFFB9B0EE),
    partner: Color(0xFFFF9FD0),
    outline: Color(0xFFB9B0EE),
    auto: Color(0xFFE4E0FA),
    onAuto: LammaColors.ink,
  );

  /// The river, a felucca and the city at night.
  static const nileNight = TableLook(
    id: 'nile-night',
    name: _nileNightName,
    background: paintNileNight,
    table: Color(0xFF0E2F44),
    cardBack: paintNileNightCardBack,
    box: Color(0xFF071824),
    boxLight: Color(0xFF1B4860),
    accent: Color(0xFFF0D28A),
    accentOnTable: Color(0xFFFFEBB8),
    softText: Color(0xFFDDEDF5),
    label: Color(0xFFA8CBDD),
    partner: Color(0xFF9ADBD6),
    outline: Color(0xFFA8CBDD),
    auto: Color(0xFFDDEDF5),
    onAuto: LammaColors.ink,
  );

  /// A pitch under floodlights, without any real team or brand.
  static const footballStadium = TableLook(
    id: 'football-stadium',
    name: _footballStadiumName,
    background: paintFootballStadium,
    table: Color(0xFF1B5627),
    cardBack: paintFootballStadiumCardBack,
    box: Color(0xFF0A2B11),
    boxLight: Color(0xFF1B5226),
    accent: Color(0xFFFFD84A),
    accentOnTable: Color(0xFFFFF0A8),
    softText: Color(0xFFE6F5E6),
    label: Color(0xFFBFE3C4),
    partner: Color(0xFFBFE3C4),
    outline: Color(0xFFE6F5E6),
    auto: Color(0xFFE6F5E6),
    onAuto: LammaColors.ink,
  );

  /// Stars, nebulas and a ringed planet.
  static const space = TableLook(
    id: 'space',
    name: _spaceName,
    background: paintSpace,
    table: Color(0xFF120E2B),
    cardBack: paintSpaceCardBack,
    box: Color(0xFF251C52),
    boxLight: Color(0xFF3A2D78),
    accent: Color(0xFFF0B94D),
    accentOnTable: Color(0xFFFFE4A8),
    softText: Color(0xFFE6E2FA),
    label: Color(0xFFBDB3EC),
    partner: Color(0xFFA5D3F0),
    outline: Color(0xFFBDB3EC),
    auto: Color(0xFFE6E2FA),
    onAuto: LammaColors.ink,
  );

  /// Moroccan tiles in blue and green.
  static const blueZellige = TableLook(
    id: 'blue-zellige',
    name: _blueZelligeName,
    background: paintBlueZellige,
    table: Color(0xFF0F4164),
    cardBack: paintBlueZelligeCardBack,
    box: Color(0xFF07243A),
    boxLight: Color(0xFF17507A),
    accent: Color(0xFFF2D08A),
    accentOnTable: Color(0xFFFFEABB),
    softText: Color(0xFFDFEFF8),
    label: Color(0xFFA9D2E6),
    partner: Color(0xFF8FDDD6),
    outline: Color(0xFFA9D2E6),
    auto: Color(0xFFDFEFF8),
    onAuto: LammaColors.ink,
  );

  /// Every look a player can pick, in the picker's order; the first is the default.
  static const List<TableLook> choices = [
    classicFelt,
    coffeeShop,
    ramadanNight,
    khayameya,
    royalPalace,
    neon,
    nileNight,
    footballStadium,
    space,
    blueZellige,
  ];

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
String _coffeeShopName(AppLocalizations l10n) => l10n.lookCoffeeShop;
String _ramadanNightName(AppLocalizations l10n) => l10n.lookRamadanNight;
String _khayameyaName(AppLocalizations l10n) => l10n.lookKhayameya;
String _royalPalaceName(AppLocalizations l10n) => l10n.lookRoyalPalace;
String _neonName(AppLocalizations l10n) => l10n.lookNeon;
String _nileNightName(AppLocalizations l10n) => l10n.lookNileNight;
String _footballStadiumName(AppLocalizations l10n) => l10n.lookFootballStadium;
String _spaceName(AppLocalizations l10n) => l10n.lookSpace;
String _blueZelligeName(AppLocalizations l10n) => l10n.lookBlueZellige;
