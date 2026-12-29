import 'package:lamma/core/games.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';

/// The message for a failed room action or load. Branches on the code, never on the message.
String roomFailureText(AppLocalizations l10n, Object? error) {
  final code = error is AppFailure ? error.code : AppErrorCode.unknown;
  return switch (code) {
    AppErrorCode.network => l10n.errorNetwork,
    AppErrorCode.notFound => l10n.roomErrorNotFound,
    AppErrorCode.roomFull => l10n.roomErrorFull,
    AppErrorCode.roomStarted => l10n.roomErrorStarted,
    AppErrorCode.alreadyInRoom => l10n.roomErrorAlreadyIn,
    AppErrorCode.seatTaken => l10n.roomErrorSeatTaken,
    AppErrorCode.playersNotReady => l10n.roomErrorNotReady,
    AppErrorCode.notFriends => l10n.roomErrorNotFriends,
    AppErrorCode.notHost => l10n.roomErrorNotHost,
    AppErrorCode.appUpdateRequired => l10n.errorAppUpdateRequired,
    AppErrorCode.rateLimited => l10n.authErrorRateLimited,
    _ => l10n.errorGeneric,
  };
}

/// Who invited the player, and to which game when the app offers more than one ([naming]).
String inviteText(AppLocalizations l10n, RoomInvite invite, {required bool naming}) =>
    naming
        ? l10n.homeInviteFromGame(invite.from.displayName, gameName(l10n, invite.gameType))
        : l10n.homeInviteFrom(invite.from.displayName);

/// The message for a match, live or finished, that did not open.
String matchLoadFailureText(AppLocalizations l10n, Object? error) =>
    error is AppFailure && error.code == AppErrorCode.appUpdateRequired
        ? l10n.errorAppUpdateRequired
        : l10n.tableLoadFailed;

/// The message shown on Home after the player is out of a room, or null when they left themselves.
String? roomExitText(AppLocalizations l10n, RoomExit exit) => switch (exit) {
  RoomExit.left => null,
  RoomExit.kicked => l10n.lobbyKicked,
  RoomExit.closed => l10n.lobbyClosed,
  RoomExit.replaced => l10n.lobbyReplaced,
};

String botLabel(AppLocalizations l10n, BotLevel level) => switch (level) {
  BotLevel.easy => l10n.lobbyBotEasy,
  BotLevel.normal => l10n.lobbyBotNormal,
  BotLevel.hard => l10n.lobbyBotHard,
};
