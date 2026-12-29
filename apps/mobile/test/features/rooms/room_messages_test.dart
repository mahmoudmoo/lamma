import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/features/rooms/domain/rooms_models.dart';
import 'package:lamma/features/rooms/presentation/room_messages.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  test('every room error has its own message; anything else is generic', () {
    final messages = {
      for (final code in AppErrorCode.values) code: roomFailureText(l10n, AppFailure(code: code)),
    };
    expect(messages[AppErrorCode.roomStarted], l10n.roomErrorStarted);
    expect(messages[AppErrorCode.playersNotReady], l10n.roomErrorNotReady);
    expect(messages[AppErrorCode.notFriends], l10n.roomErrorNotFriends);
    expect(messages[AppErrorCode.notHost], l10n.roomErrorNotHost);
    expect(messages[AppErrorCode.roomFull], l10n.roomErrorFull);
    expect(messages[AppErrorCode.appUpdateRequired], l10n.errorAppUpdateRequired);
    expect(messages[AppErrorCode.unknown], l10n.errorGeneric);
    expect(roomFailureText(l10n, StateError('boom')), l10n.errorGeneric);
  });

  test('leaving yourself needs no message; being sent out does', () {
    expect(roomExitText(l10n, RoomExit.left), isNull);
    expect(roomExitText(l10n, RoomExit.replaced), l10n.lobbyReplaced);
    expect(botLabel(l10n, BotLevel.hard), l10n.lobbyBotHard);
  });
}
