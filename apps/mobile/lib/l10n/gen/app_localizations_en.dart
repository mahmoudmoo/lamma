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
      'Estimation with your friends — voice, chat and stickers,\nand the cards are dealt fairly';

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
  String screenRoom(String id) {
    return 'Room $id';
  }

  @override
  String screenMatch(String id) {
    return 'Match $id';
  }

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
  String get homeHeroTitle => 'Let\'s play Estimation';

  @override
  String get homeHeroBody => 'Open a room and invite your friends — empty seats get a bot.';

  @override
  String get homeNewRoom => 'New room';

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
}
