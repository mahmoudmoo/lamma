// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Lamma';

  @override
  String get brandWordmark => 'Lamma';

  @override
  String get appTagline =>
      'Estimation and Tarneeb with your friends — voice, chat and stickers,\nand the cards are dealt fairly';

  @override
  String get loadingLabel => 'Loading';

  @override
  String get switchLanguage => 'العربية';

  @override
  String get switchLanguageHint => 'Switch the app language to Arabic';

  @override
  String get comingSoon => 'This screen is coming soon.';

  @override
  String get screenSignIn => 'Sign in';

  @override
  String get screenOnboarding => 'Pick a username';

  @override
  String get screenHome => 'Home';

  @override
  String get screenFriends => 'Friends';

  @override
  String get screenProfile => 'Profile';

  @override
  String get authContinueWithGoogle => 'Continue with Google';

  @override
  String get authOr => 'or';

  @override
  String get authEmailLabel => 'Email';

  @override
  String get authEmailHint => 'name@example.com';

  @override
  String get authPasswordLabel => 'Password';

  @override
  String get authPasswordHint => 'At least 8 characters';

  @override
  String get authShowPassword => 'Show password';

  @override
  String get authHidePassword => 'Hide password';

  @override
  String get authSignInAction => 'Sign in';

  @override
  String get authSignUpAction => 'Create account';

  @override
  String get authNoAccount => 'Don\'t have an account? ';

  @override
  String get authCreateAccountLink => 'Create one';

  @override
  String get authHaveAccount => 'Already have an account? ';

  @override
  String get authSignInLink => 'Sign in';

  @override
  String get authEmailInvalid => 'Enter a valid email address';

  @override
  String get authPasswordTooShort => 'Use at least 8 characters';

  @override
  String get authPasswordTooLong => 'Use at most 72 characters';

  @override
  String get authErrorInvalidCredentials => 'Wrong email or password';

  @override
  String get authErrorEmailTaken => 'There is already an account with this email';

  @override
  String get authErrorRateLimited => 'Too many attempts. Try again in a minute.';

  @override
  String get errorNetwork => 'Can\'t reach the server. Check your connection and try again.';

  @override
  String get errorAppUpdateRequired =>
      'This version of Lamma doesn\'t have that game yet. Update the app and try again.';

  @override
  String get errorGeneric => 'Something went wrong. Please try again.';

  @override
  String get onboardingStep => 'Step 2 of 3';

  @override
  String get onboardingTitle => 'Choose your name on Lamma';

  @override
  String get onboardingSubtitle =>
      'Your friends will search for this name to add you and invite you to rooms.';

  @override
  String get usernameLabel => 'Username';

  @override
  String get usernameChecking => 'Checking…';

  @override
  String get usernameAvailable => 'Name is available';

  @override
  String get usernameTaken => 'Someone already has this name';

  @override
  String get usernameReserved => 'This name is reserved';

  @override
  String get usernameInvalid => 'Use 3–20 letters, digits, _ or .';

  @override
  String get usernameCheckFailed => 'Couldn\'t check the name. Try again.';

  @override
  String get usernameCooldown =>
      'You changed your username recently. You can change it again later.';

  @override
  String get usernameSuggestions => 'Suggestions:';

  @override
  String get displayNameLabel => 'Name shown at the table';

  @override
  String get displayNameRequired => 'Enter a name';

  @override
  String get usernameRules =>
      '3–20 characters: lowercase English letters, digits, _ and . — you can change it once every 30 days.';

  @override
  String get onboardingContinue => 'Continue';

  @override
  String get profileSignOut => 'Sign out';

  @override
  String get navHome => 'Home';

  @override
  String get navFriends => 'Friends';

  @override
  String get navProfile => 'Me';

  @override
  String get homeGreeting => 'Hi';

  @override
  String get homePickGame => 'What will you play?';

  @override
  String get homePlay => 'Play';

  @override
  String homePlayGame(String game, String hint) {
    return 'Play $game. $hint';
  }

  @override
  String get homeEstimationHint => 'Every player for themselves';

  @override
  String get homeTarneebHint => 'You and your partner';

  @override
  String get homeEstimationCoin => '5?';

  @override
  String get homeJoinWithCode => 'Join with code';

  @override
  String get homeInvites => 'Invites';

  @override
  String get homeNoInvites =>
      'No invites right now. When a friend invites you to a room, it shows up here.';

  @override
  String get homeFriendsOnline => 'Friends online';

  @override
  String get homeSeeAll => 'All';

  @override
  String get homeNoFriendsOnline => 'None of your friends is online right now.';

  @override
  String get homeAddFriend => 'Add';

  @override
  String get homeBusyLegend => 'Yellow dot = playing now';

  @override
  String get friendsTabFriends => 'Friends';

  @override
  String get friendsTabRequests => 'Requests';

  @override
  String get friendsTabSearch => 'Search';

  @override
  String get presenceOnline => 'Online';

  @override
  String get presenceInRoom => 'In a room';

  @override
  String get presenceInMatch => 'In a match';

  @override
  String get presenceOffline => 'Offline';

  @override
  String get friendsEmpty => 'No friends yet. Search for your friends by username to add them.';

  @override
  String get friendsFindAction => 'Find friends';

  @override
  String get friendsRemove => 'Remove friend';

  @override
  String get friendsRemoveConfirm => 'Remove';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionRetry => 'Try again';

  @override
  String get friendsRemoveBody =>
      'You will stop seeing each other online. You can add each other again later.';

  @override
  String get requestsIncoming => 'Requests for you';

  @override
  String get requestsOutgoing => 'Sent';

  @override
  String get requestsEmpty => 'No friend requests right now.';

  @override
  String get requestAccept => 'Accept';

  @override
  String get requestCancel => 'Cancel request';

  @override
  String get searchLabel => 'Search by username';

  @override
  String get searchHint => 'Type at least 2 letters of a username.';

  @override
  String get searchInvalid => 'Usernames only have English letters, digits, _ and .';

  @override
  String get relationAdd => 'Add';

  @override
  String get relationRequested => 'Requested';

  @override
  String get relationFriends => 'Friends';

  @override
  String get friendsErrorRateLimited => 'Too many searches. Wait a moment and try again.';

  @override
  String friendsRemoveTitle(String name) {
    return 'Remove $name?';
  }

  @override
  String friendsMoreFor(String name) {
    return 'Options for $name';
  }

  @override
  String requestDecline(String name) {
    return 'Decline $name\'s request';
  }

  @override
  String friendsRequestSent(String name) {
    return 'Request sent to $name';
  }

  @override
  String friendsNowFriends(String name) {
    return 'You and $name are friends now';
  }

  @override
  String searchResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
      zero: 'No one has a username starting with that',
    );
    return '$_temp0';
  }

  @override
  String requestsBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count friend requests',
      one: '1 friend request',
    );
    return '$_temp0';
  }

  @override
  String get actionSave => 'Save';

  @override
  String profileUsername(String username) {
    return '@$username';
  }

  @override
  String get authGoogleNotConfigured =>
      'Google sign-in isn\'t set up in this build yet. Use your email for now.';

  @override
  String get authErrorGoogleFailed => 'Google sign-in didn\'t work. Please try again.';

  @override
  String get authErrorGoogleEmailUnverified =>
      'Your Google account email isn\'t verified yet. Verify it with Google, then try again.';

  @override
  String get authErrorGoogleDisabled =>
      'Google sign-in isn\'t available right now. Use your email and password.';

  @override
  String get authErrorGoogleConflict =>
      'This email is already linked to a different Google account. Sign in with that one, or with your password.';

  @override
  String get authErrorGoogleMisconfigured =>
      'Google didn\'t accept sign-in from this version of the app. Use your email and password for now.';

  @override
  String get authErrorGoogleInterrupted => 'Google sign-in was interrupted. Please try again.';

  @override
  String get profileChangePhoto => 'Change photo';

  @override
  String get profilePhotoCamera => 'Take a photo';

  @override
  String get profilePhotoGallery => 'Choose from your photos';

  @override
  String get profilePhotoRemove => 'Remove photo';

  @override
  String get profilePhotoPreviewTitle => 'Your new photo';

  @override
  String get profilePhotoPreviewNote => 'Your friends see the square in the middle.';

  @override
  String get profilePhotoUse => 'Use this photo';

  @override
  String profilePhotoUploading(int percent) {
    return 'Uploading $percent%';
  }

  @override
  String get profilePhotoTooLarge => 'This photo is bigger than 2 MB. Pick a smaller one.';

  @override
  String get profilePhotoUnsupported =>
      'This file isn\'t a photo we can use. Pick a JPEG, PNG, WebP or GIF.';

  @override
  String get profilePhotoRateLimited => 'You changed your photo many times. Try again in a minute.';

  @override
  String get profilePhotoUpdated => 'Photo updated';

  @override
  String get profilePhotoRemoved => 'Photo removed';

  @override
  String get profileEditName => 'Edit name';

  @override
  String get profileNameSaved => 'Name saved';

  @override
  String get profileUsernameRow => 'Username';

  @override
  String get profileUsernameChange => 'Change';

  @override
  String get profileUsernameTitle => 'Change your username';

  @override
  String get profileUsernameNote => 'You can change it once every 30 days.';

  @override
  String get profileUsernameSaved => 'Username changed';

  @override
  String get profileLanguage => 'Language';

  @override
  String get profileLanguageValue => 'العربية · English';

  @override
  String lobbyTitle(String name) {
    return '$name\'s room';
  }

  @override
  String lobbySeated(int count) {
    return '$count of 4 seated';
  }

  @override
  String get lobbyCode => 'Code';

  @override
  String get lobbyCopyCode => 'Copy code';

  @override
  String get lobbyCodeCopied => 'Code copied';

  @override
  String get lobbyReady => 'Ready';

  @override
  String get lobbyNotReady => 'Not ready yet';

  @override
  String get lobbyHost => 'Host';

  @override
  String get lobbyYou => 'You';

  @override
  String get lobbyBotEasy => 'Easy bot';

  @override
  String get lobbyBotNormal => 'Bot';

  @override
  String get lobbyBotHard => 'Hard bot';

  @override
  String get lobbyEmptySeat => 'Empty seat';

  @override
  String get lobbyAddBot => 'Add a bot';

  @override
  String get lobbyAddEasyBot => 'Add an easy bot';

  @override
  String get lobbySitHere => 'Sit here';

  @override
  String get lobbyRemoveBot => 'Remove bot';

  @override
  String lobbyKick(String name) {
    return 'Remove $name from the room';
  }

  @override
  String get lobbyInviteFriends => 'Invite friends';

  @override
  String get lobbyVoiceNote =>
      'Voice chat opens by itself when the game starts. You can mute your mic or the call any time.';

  @override
  String lobbyWaitingFor(String names) {
    return 'Waiting for $names to be ready';
  }

  @override
  String get lobbyEmptyGetBots => 'Empty seats get a bot';

  @override
  String get lobbyAllReady => 'Everyone is ready';

  @override
  String lobbyWaitingForHost(String name) {
    return 'Waiting for $name to start';
  }

  @override
  String get lobbyPressReady => 'Press Ready when you\'re set';

  @override
  String get lobbyStart => 'Start game';

  @override
  String get lobbyImReady => 'I\'m ready';

  @override
  String get lobbyCancelReady => 'Not ready';

  @override
  String get lobbyLeave => 'Leave room';

  @override
  String get lobbyLeaveTitle => 'Leave this room?';

  @override
  String get lobbyLeaveBody => 'Your seat opens up for someone else.';

  @override
  String get lobbyLeaveHostBody =>
      'You\'re the host. Another player becomes host, and the room closes if nobody is left.';

  @override
  String get lobbyLeaveConfirm => 'Leave';

  @override
  String get lobbyKicked => 'The host removed you from the room.';

  @override
  String get lobbyClosed => 'The room closed.';

  @override
  String get lobbyReplaced => 'A bot took your seat because you weren\'t ready in time.';

  @override
  String get lobbyNowHost => 'You\'re the host now.';

  @override
  String get lobbyReconnecting => 'Reconnecting…';

  @override
  String get lobbyLoadFailed => 'Couldn\'t open this room.';

  @override
  String get lobbyBackHome => 'Back home';

  @override
  String get lobbyMatchStarting => 'The game is starting…';

  @override
  String get inviteSheetEmpty => 'Add friends first, then invite them here.';

  @override
  String inviteSheetSend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Invite $count friends',
      one: 'Invite 1 friend',
    );
    return '$_temp0';
  }

  @override
  String get inviteSheetInRoom => 'In this room';

  @override
  String get inviteSheetLimit => 'You can invite up to 10 at once.';

  @override
  String invitesSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count invites sent',
      one: 'Invite sent',
    );
    return '$_temp0';
  }

  @override
  String get homeInviteAccept => 'Join';

  @override
  String get homeInviteDecline => 'Decline';

  @override
  String get inviteLater => 'Later';

  @override
  String get joinCodeTitle => 'Join with a code';

  @override
  String get joinCodeHint => '6 letters and numbers';

  @override
  String get joinCodeInvalid => 'A room code is 6 letters and numbers.';

  @override
  String get roomErrorNotFound => 'No room with that code.';

  @override
  String get roomErrorFull => 'That room is full.';

  @override
  String get roomErrorStarted => 'That game already started.';

  @override
  String get roomErrorAlreadyIn => 'You\'re already in another room.';

  @override
  String get roomLeaveOther => 'Leave it and continue';

  @override
  String get roomErrorInGame => 'You\'re still in a game that\'s going on.';

  @override
  String get roomBackToGame => 'Back to my game';

  @override
  String get homeBackGame => 'Your game is still going';

  @override
  String homeBackRoom(String code) {
    return 'You\'re still in room $code';
  }

  @override
  String get homeBackAction => 'Back to it';

  @override
  String get roomErrorSeatTaken => 'Someone just took that seat.';

  @override
  String get roomErrorNotReady => 'Everyone has to be ready first.';

  @override
  String get roomErrorNotFriends => 'You can only invite friends.';

  @override
  String get roomErrorNotHost => 'Only the host can do that.';

  @override
  String get roomErrorInviteGone => 'This invite is no longer open.';

  @override
  String tableRound(int current, int total) {
    return 'Round $current of $total';
  }

  @override
  String tableRoundShort(int current, int total) {
    return 'Round $current/$total';
  }

  @override
  String get tableCalling => 'Still calling';

  @override
  String tableTrump(String suit) {
    return 'Trump $suit';
  }

  @override
  String get tableSans => 'Sans';

  @override
  String tableOver(String count) {
    return 'Over $count';
  }

  @override
  String tableUnder(String count) {
    return 'Under $count';
  }

  @override
  String get tableExact => 'Exactly 13';

  @override
  String get tableLeave => 'Leave match';

  @override
  String get tablePassed => 'Pass';

  @override
  String get tableDashCall => 'Dash Call';

  @override
  String get tableDashQuestion => 'Dash Call?';

  @override
  String get tableDashQuestionHint => 'Promise to take no tricks this round';

  @override
  String get tableNoDashCall => 'No';

  @override
  String tableBadgeCaller(String call, int won) {
    return 'Call $call · took $won';
  }

  @override
  String tableBadgeWith(int count, int won) {
    return 'With $count · took $won';
  }

  @override
  String tableBadgeSaid(int count, int won) {
    return 'Said $count · took $won';
  }

  @override
  String tableBadgeDash(int won) {
    return 'Dash · $won';
  }

  @override
  String tableBadgeDashCall(int won) {
    return 'Dash Call · $won';
  }

  @override
  String get tableBadgeWaiting => '…';

  @override
  String get tableAuto => 'auto';

  @override
  String tableBotName(int number) {
    return 'Bot $number';
  }

  @override
  String get tablePlayer => 'Player';

  @override
  String get tableYou => 'You';

  @override
  String get tableHighestCall => 'Highest call so far';

  @override
  String get tableNoCallYet => 'No call yet';

  @override
  String tableYourTurn(String time) {
    return 'Your turn · $time left';
  }

  @override
  String tableYourTurnFollow(String suit, String time) {
    return 'Your turn — play $suit · $time';
  }

  @override
  String tableTheirTurn(String name, String time) {
    return '$name\'s turn · $time';
  }

  @override
  String get tableCallTitle => 'Make your call';

  @override
  String tableMustBeat(String call) {
    return 'Must beat $call';
  }

  @override
  String tableNoHigherCall(String call) {
    return 'Nobody can call above $call, so there is no call left for you this round.';
  }

  @override
  String tableMinCall(int count) {
    return 'At least $count';
  }

  @override
  String get tableTricks => 'tricks';

  @override
  String get tableFewer => 'Fewer';

  @override
  String get tableMore => 'More';

  @override
  String tableCallButton(String call) {
    return 'Call $call';
  }

  @override
  String get tableEstimateTitle => 'Your estimate';

  @override
  String tableEstimateHint(String name, String call) {
    return '$name called $call';
  }

  @override
  String get tableWith => 'With';

  @override
  String get tableDash => 'Dash';

  @override
  String get tableRiskRule => 'The last estimate can\'t make the total exactly 13.';

  @override
  String get tableMoveRefused => 'That move didn\'t go through. Try again.';

  @override
  String get tableRedeal => 'Everyone passed. New deal coming.';

  @override
  String get tableRoundResult => 'Round result';

  @override
  String get tableDealVerified => 'The deal checks out';

  @override
  String get tableDealVerifiedBody =>
      'The card order was locked with a code before the call. It\'s revealed now and it matches.';

  @override
  String get tableDealFailed => 'This deal didn\'t match its code';

  @override
  String get tableDealDetails => 'Details';

  @override
  String get tableDealCode => 'Code shown before the call';

  @override
  String get tableDealSalt => 'Secret revealed after the round';

  @override
  String tableNextRound(int seconds) {
    return 'Next round in $seconds';
  }

  @override
  String get tableScoreboardEmpty => 'No round is scored yet.';

  @override
  String get tableTotal => 'Total';

  @override
  String get tableRoundColumn => 'Round';

  @override
  String get tableLeaveTitle => 'Leave the match?';

  @override
  String get tableLeaveBody => 'A bot plays your seat until the end.';

  @override
  String get tableLeaveConfirm => 'Leave';

  @override
  String get tableLoadFailed => 'Couldn\'t open this match.';

  @override
  String tableEstimateButton(int count) {
    return 'Say $count';
  }

  @override
  String get tablePending => 'Sending…';

  @override
  String lobbyRematch(String time) {
    return 'Rematch · $time left to press Ready';
  }

  @override
  String resultsOver(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count rounds',
      one: '1 round',
    );
    return 'Match over · $_temp0';
  }

  @override
  String get resultsYouWon => 'You won!';

  @override
  String resultsWon(String names) {
    return '$names won!';
  }

  @override
  String resultsTie(String names) {
    return 'Tie for first: $names';
  }

  @override
  String resultsAnd(String first, String second) {
    return '$first and $second';
  }

  @override
  String resultsNameTotal(String name, String total) {
    return '$name · $total';
  }

  @override
  String get resultsBestRound => 'Your best round';

  @override
  String resultsBestRoundValue(int number, String points) {
    return 'Round $number · $points';
  }

  @override
  String get resultsMadeIt => 'Made your number';

  @override
  String resultsMadeItValue(int made, int total) {
    return '$made of $total';
  }

  @override
  String get resultsRematch => 'Rematch with the same group';

  @override
  String get resultsBackToRoom => 'Back to the room';

  @override
  String get resultsHome => 'Home';

  @override
  String get profileHistory => 'Match history';

  @override
  String get historyTitle => 'Match history';

  @override
  String get historyEmpty => 'No finished matches yet';

  @override
  String get historyEmptyBody => 'Your matches show up here once they end.';

  @override
  String get historyLoadFailed => 'Couldn\'t load your matches.';

  @override
  String get historyLoadMore => 'Show more';

  @override
  String historyPlace(int place) {
    return 'Place $place';
  }

  @override
  String get historyMatchTitle => 'Match details';

  @override
  String get historyStandings => 'Final standings';

  @override
  String get historyUnfinished => 'This match didn\'t reach its end.';

  @override
  String get historyRounds => 'Round by round';

  @override
  String historyRoundTitle(int number) {
    return 'Round $number';
  }

  @override
  String get historyAllPassed => 'Everyone passed';

  @override
  String get historySaid => 'Said';

  @override
  String get historyTook => 'Took';

  @override
  String get historyPoints => 'Points';

  @override
  String get historyCheckDeal => 'Check the deal';

  @override
  String get historyNotRevealed => 'This deal wasn\'t revealed.';

  @override
  String get chatOpen => 'Chat';

  @override
  String chatUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new messages',
      one: '1 new message',
    );
    return '$_temp0';
  }

  @override
  String get chatTitle => 'Table chat';

  @override
  String get chatEmpty => 'No messages yet. Say hi!';

  @override
  String get chatOlder => 'Show older messages';

  @override
  String get chatHint => 'Write a message…';

  @override
  String get chatSend => 'Send';

  @override
  String get chatQuickHurry => 'Hurry up!';

  @override
  String get chatQuickGoodGame => 'Good game';

  @override
  String get chatQuickSorry => 'My bad';

  @override
  String get chatQuickNice => 'Nice!';

  @override
  String get chatRateLimited => 'You\'re sending fast. Wait a few seconds.';

  @override
  String get chatLoadFailed => 'Couldn\'t load the chat.';

  @override
  String chatMuted(String name) {
    return '$name\'s chat is hidden. Long-press again to show it.';
  }

  @override
  String chatUnmuted(String name) {
    return '$name\'s chat shows again.';
  }

  @override
  String get voiceAskTitle => 'Talk with the table?';

  @override
  String get voiceAskBody =>
      'Lamma uses your microphone for the table\'s voice call. You can mute your mic or the call any time.';

  @override
  String get voiceAskJoin => 'Join voice';

  @override
  String get voiceAskLater => 'Not now';

  @override
  String get voiceMuteMic => 'Mute my microphone';

  @override
  String get voiceUnmuteMic => 'Turn my microphone on';

  @override
  String get voiceMuteCall => 'Mute the call';

  @override
  String get voiceUnmuteCall => 'Hear the call again';

  @override
  String get voiceJoinCall => 'Join the voice call';

  @override
  String get voiceDenied => 'Your microphone is blocked, so voice is off. Chat still works.';

  @override
  String get voiceFailed => 'Voice isn\'t available right now. Chat still works.';

  @override
  String get voiceNotSetUp => 'Voice chat isn\'t set up on the server yet. Text chat still works.';

  @override
  String get voiceReconnecting => 'Reconnecting voice…';

  @override
  String voiceSpeaking(String name) {
    return '$name is speaking';
  }

  @override
  String voiceMicOff(String name) {
    return '$name\'s microphone is off';
  }

  @override
  String voiceNotInCall(String name) {
    return '$name isn\'t in the voice call';
  }

  @override
  String get voiceNotificationTitle => 'Lamma voice call';

  @override
  String get voiceNotificationText => 'You\'re in the table\'s voice call.';

  @override
  String get stickersOpen => 'Stickers';

  @override
  String get stickersTabPack => 'Lamma pack';

  @override
  String get stickersTabMine => 'My stickers';

  @override
  String get stickersTabFriends => 'Friends\'';

  @override
  String get stickersMineEmpty =>
      'You have no stickers of your own yet. Add a picture from your phone.';

  @override
  String get stickersFriendsEmpty => 'Stickers your friends add show here.';

  @override
  String get stickersAdd => 'Make a sticker from a photo';

  @override
  String get stickersRateLimited => 'Too many stickers at once. Wait a few seconds.';

  @override
  String stickersQuota(int count) {
    return 'You already have $count stickers, the most you can keep. Delete one to add another.';
  }

  @override
  String get stickersTooLarge => 'That picture is over 2 MB. Pick a smaller one.';

  @override
  String get stickersUnsupported => 'Use a PNG, WebP or GIF picture.';

  @override
  String get stickersLoadFailed => 'Couldn\'t load the stickers. Try again.';

  @override
  String get stickersRetry => 'Try again';

  @override
  String get stickersDelete => 'Delete';

  @override
  String get stickersDeleteConfirm => 'Delete this sticker from your stickers?';

  @override
  String get stickersSave => 'Save to my stickers';

  @override
  String get stickersSaved => 'Saved to your stickers.';

  @override
  String get stickerRemoved => 'Sticker removed';

  @override
  String get stickersCropTitle => 'Fit your sticker in the square';

  @override
  String get stickersCropHint => 'Pinch and drag to choose what shows.';

  @override
  String get stickersCropUse => 'Use this';

  @override
  String get stickerCustom => 'Sticker';

  @override
  String get stickerSahbakBaak => 'Your partner sold you out';

  @override
  String get stickerElTarneebFein => 'Where\'s the trump?';

  @override
  String get stickerDashYaMoallem => 'Dash, boss';

  @override
  String get stickerEhElLeabDah => 'What kind of play is this?';

  @override
  String get stickerWith => 'With!';

  @override
  String get stickerOverWalaUnder => 'Over or under?';

  @override
  String get stickerMestanniEh => 'What are you waiting for?';

  @override
  String get stickerKhallikGamed => 'Stay strong';

  @override
  String get stickerYallaBesoraa => 'Hurry up';

  @override
  String get stickerLaabaHelwa => 'Nice play';

  @override
  String get stickerMaalesh => 'Never mind';

  @override
  String get stickerKasbaneen => 'We\'re winning';

  @override
  String get stickerHazzWehesh => 'Bad luck';

  @override
  String get stickerAkhadtaha => 'Got it!';

  @override
  String get stickerSabrakAlayya => 'Give me a moment';

  @override
  String get stickerElKotsheena => 'The cards';

  @override
  String stickerSentBy(String name) {
    return '$name sent a sticker';
  }

  @override
  String get rulesTitle => 'Game rules';

  @override
  String get rulesStandard => 'Standard rules';

  @override
  String get rulesHouse => 'House rules';

  @override
  String rulesSummaryRounds(int count) {
    return '$count rounds';
  }

  @override
  String rulesSummaryMinCall(int count) {
    return 'min call $count';
  }

  @override
  String get rulesSummaryDashOn => 'Dash Call ✓';

  @override
  String get rulesSummaryDashOff => 'Dash Call ✗';

  @override
  String get rulesSectionMatch => 'Match';

  @override
  String get rulesSectionCall => 'Call';

  @override
  String get rulesSectionEstimation => 'Estimation';

  @override
  String get rulesSectionScoring => 'Scoring';

  @override
  String get rulesRounds => 'Rounds';

  @override
  String get rulesTurnTimer => 'Time per turn';

  @override
  String rulesSeconds(int count) {
    return '$count s';
  }

  @override
  String get rulesMinCall => 'Lowest call';

  @override
  String get rulesDashCall => 'Dash Call allowed';

  @override
  String get rulesMaxDash => 'Most Dash Calls in a round';

  @override
  String get rulesAllPass => 'When everyone passes';

  @override
  String get rulesAllPassRedeal => 'Deal again';

  @override
  String get rulesAllPassDealer => 'Dealer must call';

  @override
  String get rulesRiskRule => 'Risk rule: estimates can\'t add up to 13';

  @override
  String get rulesExactBase => 'Made it exactly';

  @override
  String get rulesCallerBonus => 'Caller bonus';

  @override
  String get rulesWithBonus => 'With bonus';

  @override
  String get rulesDashMadeUnder => 'Dash made, under';

  @override
  String get rulesDashMadeOver => 'Dash made, over';

  @override
  String get rulesDashMissedUnder => 'Dash missed, under';

  @override
  String get rulesDashMissedOver => 'Dash missed, over';

  @override
  String get rulesDashCallPoints => 'Dash Call';

  @override
  String get rulesOnlyWinner => 'Only one made it';

  @override
  String get rulesOnlyLoser => 'Only one missed';

  @override
  String get rulesBigCallFrom => 'Big call from (tricks)';

  @override
  String get rulesBigCallTimes => 'Big call multiplier';

  @override
  String rulesIncrease(String label) {
    return 'More: $label';
  }

  @override
  String rulesDecrease(String label) {
    return 'Less: $label';
  }

  @override
  String get rulesReset => 'Reset to standard rules';

  @override
  String get rulesSaveDefault => 'Save as my default';

  @override
  String get rulesSave => 'Save rules';

  @override
  String get rulesSaved => 'Rules saved.';

  @override
  String get rulesHostOnly => 'Only the host changes the rules.';

  @override
  String get rulesClearsReady => 'Saving asks everyone to get ready again.';

  @override
  String get rulesLoadFailed => 'Couldn\'t load the rules. Try again.';

  @override
  String get rulesRetry => 'Try again';

  @override
  String get rulesLink => 'Rules';

  @override
  String get rulesUnknown => 'The rules of this match can\'t be shown.';

  @override
  String get profileHouseRules => 'My group\'s rules';

  @override
  String get profileHouseRulesHint => 'New rooms you open start with these.';

  @override
  String get installTitle => 'Get Lamma on your Android phone';

  @override
  String get installDownload => 'Download the APK';

  @override
  String get installAndroidOnly =>
      'For Android 6 and newer. On an iPhone or a computer, play in the browser.';

  @override
  String get installScan =>
      'On a computer? Scan this with your phone\'s camera to download it there.';

  @override
  String get installStepsTitle => 'How to install it';

  @override
  String installStepNumber(int number) {
    return '$number';
  }

  @override
  String get installStep1 =>
      'Open lamma.apk from your notifications or the Downloads folder once it has downloaded.';

  @override
  String get installStep2 =>
      'If Android stops you, tap Settings and allow your browser to install unknown apps, then go back.';

  @override
  String get installStep3 => 'Tap Install, then open Lamma and sign in.';

  @override
  String get installStep4 =>
      'To update, download the new file and install it the same way. Your account and friends stay.';

  @override
  String get installPermissions =>
      'Lamma asks for the microphone only for the voice call, and keeps a notification while a call is on.';

  @override
  String get installPlayWeb => 'Play in the browser instead';

  @override
  String installOpenFailed(String url) {
    return 'Couldn\'t open the download. Copy this link into your browser: $url';
  }

  @override
  String get gameEstimation => 'Estimation';

  @override
  String get gameTarneeb => 'Tarneeb';

  @override
  String get gameEstimationHint => 'Everyone for themselves: say your tricks and make them.';

  @override
  String get gameTarneebHint => 'Two teams: partners sit facing each other.';

  @override
  String homeInviteFromGame(String name, String game) {
    return '$name invited you to play $game';
  }

  @override
  String get lobbyYourTeam => 'Your team';

  @override
  String get lobbyOtherTeam => 'Other team';

  @override
  String get lobbyTeamsHint =>
      'Partners face each other. Move to another empty seat to change partner.';

  @override
  String rulesSummaryTarget(int count) {
    return 'to $count';
  }

  @override
  String rulesSummaryMinBid(int count) {
    return 'min bid $count';
  }

  @override
  String get rulesTargetScore => 'Winning score';

  @override
  String get rulesSectionBidding => 'Bidding';

  @override
  String get rulesMinBid => 'Lowest bid';

  @override
  String get rulesKabootMade => 'Bid 13 and made it: add';

  @override
  String get rulesKabootMissed => 'Bid 13 and missed: take off';

  @override
  String get rulesSectionFixed => 'Always';

  @override
  String get rulesTarneebRedeal => 'All four pass: the cards are dealt again';

  @override
  String get rulesTarneebNoSans => 'No Sans: every bid names a trump suit';

  @override
  String get rulesTarneebFirstLead => 'The buyer leads the first trick with any card';

  @override
  String get tarneebPartner => 'Partner';

  @override
  String get tarneebBidding => 'Bidding';

  @override
  String get tarneebHighestBid => 'Highest bid';

  @override
  String get tarneebNoBidYet => 'No bid yet';

  @override
  String get tarneebBidTitle => 'Your bid';

  @override
  String tarneebBidButton(String bid) {
    return 'Bid $bid';
  }

  @override
  String tarneebBuyer(String bid) {
    return 'Buyer $bid';
  }

  @override
  String tarneebTook(int won) {
    return 'Took $won';
  }

  @override
  String tarneebTookOf(int won, int bid) {
    return 'Bid $bid · took $won';
  }

  @override
  String tarneebYouMade(String bid) {
    return 'You bid $bid and made it';
  }

  @override
  String tarneebYouMissed(String bid) {
    return 'You bid $bid and missed';
  }

  @override
  String tarneebMade(String name, String bid) {
    return '$name bid $bid and made it';
  }

  @override
  String tarneebMissed(String name, String bid) {
    return '$name bid $bid and missed';
  }

  @override
  String get tarneebDealVerifiedBody =>
      'The card order was locked with a code before the bidding. It\'s revealed now and it matches.';

  @override
  String get tarneebDealCode => 'Code shown before the bidding';

  @override
  String get tarneebBidColumn => 'Bid';

  @override
  String get tarneebYourTeamWon => 'Your team won!';

  @override
  String get tarneebOtherTeamWon => 'The other team won';

  @override
  String get tarneebLastRound => 'Last round';

  @override
  String get tarneebBestRound => 'Your team\'s best round';

  @override
  String get tarneebBidsMade => 'Bids your team made';

  @override
  String get tarneebNeverBought => 'None bought';

  @override
  String get tarneebRematch => 'Rematch with the same partners';

  @override
  String get historyWon => 'Won';

  @override
  String get historyLost => 'Lost';

  @override
  String get lookTitle => 'Table look';

  @override
  String get lookOnlyYou => 'Only you see it. Your friends keep their own table.';

  @override
  String walletRating(String rating) {
    return 'Rating: $rating';
  }

  @override
  String walletCoins(int coins) {
    return 'Coins: $coins';
  }

  @override
  String lookYourCoins(int coins) {
    return 'Your coins: $coins. Win games to earn more.';
  }

  @override
  String lookPrice(int price) {
    return '$price coins';
  }

  @override
  String lookBuyTitle(String name) {
    return 'Buy $name?';
  }

  @override
  String lookBuyBody(int price, int coins) {
    return 'It costs $price coins, and you have $coins.';
  }

  @override
  String get lookBuy => 'Buy';

  @override
  String lookNeedCoins(int missing) {
    return 'You need $missing more coins. Finishing a game as King earns 10, as Sub-King 2.';
  }

  @override
  String get errorNotEnoughCoins => 'You don\'t have enough coins for that.';

  @override
  String get placeKing => 'King';

  @override
  String get placeSubKing => 'Sub King';

  @override
  String get placeSubKoz => 'Sub Koz';

  @override
  String get placeKoz => 'Koz';

  @override
  String resultsReward(String place, String rating, String coins) {
    return 'You finished $place: $rating rating, $coins coins';
  }

  @override
  String get lookClassicFelt => 'Classic felt';

  @override
  String get lookCoffeeShop => 'Coffee shop';

  @override
  String get lookRamadanNight => 'Ramadan night';

  @override
  String get lookKhayameya => 'Khayameya';

  @override
  String get lookRoyalPalace => 'Royal palace';

  @override
  String get lookNeon => 'Neon';

  @override
  String get lookNileNight => 'Nile night';

  @override
  String get lookFootballStadium => 'Football stadium';

  @override
  String get lookSpace => 'Space';

  @override
  String get lookBlueZellige => 'Blue zellige';

  @override
  String historyWithAgainst(String partner, String others) {
    return 'With $partner, against $others';
  }

  @override
  String get scoreStrip => 'Scores';

  @override
  String seatScore(String points) {
    return 'Score $points';
  }

  @override
  String seatPoints(String points) {
    return '$points this round';
  }

  @override
  String get seatMade => 'Made it';

  @override
  String get seatMissed => 'Missed';

  @override
  String seatCaller(String call) {
    return 'Call $call';
  }

  @override
  String seatWith(int count) {
    return 'With $count';
  }

  @override
  String seatSaid(int count) {
    return 'Said $count';
  }

  @override
  String roundOver(int number) {
    return 'Round $number is over';
  }

  @override
  String estimationYouMade(String call) {
    return 'You called $call and made it';
  }

  @override
  String estimationYouMissed(String call) {
    return 'You called $call and missed';
  }

  @override
  String estimationMade(String name, String call) {
    return '$name called $call and made it';
  }

  @override
  String estimationMissed(String name, String call) {
    return '$name called $call and missed';
  }

  @override
  String get seatCountBid => 'Bid';

  @override
  String get seatCountWon => 'Won';

  @override
  String get seatCountCall => 'Call';

  @override
  String get seatCountBuyer => 'Bought';

  @override
  String seatCountLabel(String name, String bid, int won) {
    return '$name: bid $bid, won $won';
  }

  @override
  String seatCountWonLabel(String name, int won) {
    return '$name: won $won';
  }

  @override
  String get gameTrix => 'Trix';

  @override
  String get gameTrixHint => 'Four kingdoms: every player is king once.';

  @override
  String get homeTrixHint => 'The king, the queens and the layout';

  @override
  String get trixKing => 'King of Hearts';

  @override
  String get trixQueens => 'Queens';

  @override
  String get trixDiamonds => 'Diamonds';

  @override
  String get trixTricks => 'Tricks';

  @override
  String get trixTrix => 'Trix';

  @override
  String get trixComplex => 'Complex';

  @override
  String get trixKingHint => '−75 for the K♥';

  @override
  String get trixQueensHint => '−25 a queen';

  @override
  String get trixDiamondsHint => '−10 a diamond';

  @override
  String get trixTricksHint => '−15 a trick';

  @override
  String get trixTrixHint => '+200 to +50, first out first';

  @override
  String get trixComplexHint => 'All four at once';

  @override
  String get trixChooseTitle => 'Choose the game';

  @override
  String trixChooseHint(int kingdom) {
    return 'Kingdom $kingdom of 4';
  }

  @override
  String get trixPlayedGame => 'Played';

  @override
  String get trixDoubleTitle => 'Double?';

  @override
  String get trixDoubleHint => 'Whoever takes it loses double';

  @override
  String get trixDoubleButton => 'Double';

  @override
  String get trixNoDouble => 'No double';

  @override
  String get trixPassTitle => 'No card fits';

  @override
  String get trixPass => 'Pass';

  @override
  String get trixKingTag => 'King';

  @override
  String trixChoosing(String name) {
    return '$name is choosing';
  }

  @override
  String trixKingdomOf(String name) {
    return '$name\'s kingdom';
  }

  @override
  String get trixYourKingdom => 'Your kingdom';

  @override
  String get trixDoubled => 'Doubled';

  @override
  String get trixDoubling => 'Doubling';

  @override
  String trixOut(int place) {
    return 'Out $place';
  }

  @override
  String trixRoundOf(int round, int total) {
    return 'Round $round of $total';
  }

  @override
  String get trixGameColumn => 'Game';

  @override
  String trixOutcome(String game, String points) {
    return '$game: you $points';
  }

  @override
  String get rulesTrixComplex => 'Trix Complex';

  @override
  String get rulesTrixComplexOn => 'Each kingdom is Complex, then Trix: 8 rounds';

  @override
  String get rulesTrixComplexOff => 'Five games in each kingdom: 20 rounds';

  @override
  String get rulesTrixDoubling => 'Doubling the K♥ and the queens';

  @override
  String get rulesSummaryComplex => 'Complex · 8 rounds';

  @override
  String get rulesSummarySolo => 'Solo · 20 rounds';

  @override
  String get rulesSummaryDoubling => 'doubling';
}
