import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/match/application/table_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/tarneeb_models.dart';
import 'package:lamma/features/match/presentation/table_parts.dart';
import 'package:lamma/features/match/presentation/table_texts.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

/// The table's view of a Tarneeb match.
TarneebMatchView tarneebView(TableState table) => table.view as TarneebMatchView;

/// "Your team" or "Other team", as [mySeat] sees [team].
String teamLabel(AppLocalizations l10n, int team, {required int mySeat}) =>
    team == teamOfSeat(mySeat) ? l10n.lobbyYourTeam : l10n.lobbyOtherTeam;

/// The player's own seat first, then their partner; the other team in seat order.
List<int> teamSeats(int team, {required int mySeat}) =>
    team == teamOfSeat(mySeat) ? [mySeat, partnerOf(mySeat)] : seatsOfTeam(team);

/// "You and Sara", "Bot 1 and Omar".
String teamNames(
  AppLocalizations l10n,
  List<MatchPlayer> players,
  int team, {
  required int mySeat,
}) => joinNames(l10n, [
  for (final seat in teamSeats(team, mySeat: mySeat))
    seat == mySeat ? l10n.tableYou : playerName(l10n, players, seat),
]);

/// "Sara bid 8 ♠ and made it": a scored round in one sentence.
InlineSpan outcomeSpan(
  AppLocalizations l10n,
  List<MatchPlayer> players,
  TarneebOutcome outcome, {
  required int mySeat,
  bool onDark = false,
}) {
  final buyer = outcome.buyer;
  final name = playerName(l10n, players, buyer);
  return sentenceWith(
    (bid) => switch ((buyer == mySeat, outcome.made)) {
      (true, true) => l10n.tarneebYouMade(bid),
      (true, false) => l10n.tarneebYouMissed(bid),
      (false, true) => l10n.tarneebMade(name, bid),
      (false, false) => l10n.tarneebMissed(name, bid),
    },
    callSpan(l10n, outcome.contract, iconSize: 14, onDark: onDark),
  );
}

/// Why [team] got its points (TARNEEB_RULES §6).
String scoreReason(AppLocalizations l10n, TarneebOutcome outcome, int team) {
  if (team == outcome.buyingTeam) {
    if (outcome.kaboot) return outcome.made ? l10n.tarneebKabootMade : l10n.tarneebKabootMissed;
    return outcome.made ? l10n.tarneebReasonMade : l10n.tarneebReasonMissed;
  }
  return outcome.made ? l10n.tarneebReasonNone : l10n.tarneebReasonDefended;
}

/// A team's two pictures, one over the edge of the other.
class TeamAvatars extends StatelessWidget {
  const TeamAvatars({
    required this.players,
    required this.team,
    required this.mySeat,
    this.size = 38,
    super.key,
  });

  final List<MatchPlayer> players;
  final int team;
  final int mySeat;
  final double size;

  @override
  Widget build(BuildContext context) {
    final seats = teamSeats(team, mySeat: mySeat);
    Widget picture(int seat) => PlayerAvatar(
      player: players.firstWhere((p) => p.seat == seat, orElse: () => MatchPlayer(seat: seat)),
      name: playerName(AppLocalizations.of(context), players, seat),
      size: size,
    );
    return SizedBox(
      width: size * 1.7,
      height: size,
      child: Stack(
        children: [
          PositionedDirectional(start: 0, child: picture(seats.first)),
          PositionedDirectional(start: size * 0.7, child: picture(seats.last)),
        ],
      ),
    );
  }
}

/// A team on a light card: who they are, a line about them, and their points at the end.
class TeamRow extends StatelessWidget {
  const TeamRow({
    required this.players,
    required this.team,
    required this.mySeat,
    required this.value,
    this.valueColor,
    this.detail,
    super.key,
  });

  final List<MatchPlayer> players;
  final int team;
  final int mySeat;
  final String value;
  final Color? valueColor;

  /// Under the names, such as the tricks they took.
  final Widget? detail;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        TeamAvatars(players: players, team: team, mySeat: mySeat),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                teamLabel(l10n, team, mySeat: mySeat),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              Text(
                teamNames(l10n, players, team, mySeat: mySeat),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13, color: LammaColors.muted),
              ),
              if (detail != null) detail!,
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          value,
          textDirection: TextDirection.ltr,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: valueColor),
        ),
      ],
    );
  }
}
