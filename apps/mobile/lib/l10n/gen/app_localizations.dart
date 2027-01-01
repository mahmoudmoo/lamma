import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ar.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'gen/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ar'), Locale('en')];

  /// App name shown in the task switcher and browser tab.
  ///
  /// In en, this message translates to:
  /// **'Lamma'**
  String get appTitle;

  /// The logo wordmark on the splash screen.
  ///
  /// In en, this message translates to:
  /// **'Lamma'**
  String get brandWordmark;

  /// One-line pitch under the logo (prototype m-signin).
  ///
  /// In en, this message translates to:
  /// **'Estimation and Tarneeb with your friends — voice, chat and stickers,\nand the cards are dealt fairly'**
  String get appTagline;

  /// Screen-reader label while the app starts.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loadingLabel;

  /// Language switch button: the name of the OTHER language, written in that language.
  ///
  /// In en, this message translates to:
  /// **'العربية'**
  String get switchLanguage;

  /// Screen-reader hint of the language switch.
  ///
  /// In en, this message translates to:
  /// **'Switch the app language to Arabic'**
  String get switchLanguageHint;

  /// Body of a screen that is not built yet.
  ///
  /// In en, this message translates to:
  /// **'This screen is coming soon.'**
  String get comingSoon;

  /// Title of the sign-in screen.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get screenSignIn;

  /// Title of the onboarding screen.
  ///
  /// In en, this message translates to:
  /// **'Pick a username'**
  String get screenOnboarding;

  /// Title of the home screen.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get screenHome;

  /// Title of the friends screen.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get screenFriends;

  /// Title of the profile screen.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get screenProfile;

  /// Google button on the sign-in screen (Android; on the web Google draws its own button).
  ///
  /// In en, this message translates to:
  /// **'Continue with Google'**
  String get authContinueWithGoogle;

  /// Divider between the Google button and the email form.
  ///
  /// In en, this message translates to:
  /// **'or'**
  String get authOr;

  /// Label of the email field.
  ///
  /// In en, this message translates to:
  /// **'Email'**
  String get authEmailLabel;

  /// Placeholder of the email field.
  ///
  /// In en, this message translates to:
  /// **'name@example.com'**
  String get authEmailHint;

  /// Label of the password field.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get authPasswordLabel;

  /// Placeholder of the password field.
  ///
  /// In en, this message translates to:
  /// **'At least 8 characters'**
  String get authPasswordHint;

  /// Screen-reader label of the show-password toggle.
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get authShowPassword;

  /// Screen-reader label of the hide-password toggle.
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get authHidePassword;

  /// Submit button in sign-in mode.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignInAction;

  /// Submit button in sign-up mode.
  ///
  /// In en, this message translates to:
  /// **'Create account'**
  String get authSignUpAction;

  /// Text before the link that switches to sign-up.
  ///
  /// In en, this message translates to:
  /// **'Don\'t have an account? '**
  String get authNoAccount;

  /// Link that switches the form to sign-up.
  ///
  /// In en, this message translates to:
  /// **'Create one'**
  String get authCreateAccountLink;

  /// Text before the link that switches to sign-in.
  ///
  /// In en, this message translates to:
  /// **'Already have an account? '**
  String get authHaveAccount;

  /// Link that switches the form to sign-in.
  ///
  /// In en, this message translates to:
  /// **'Sign in'**
  String get authSignInLink;

  /// Validation error of the email field.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid email address'**
  String get authEmailInvalid;

  /// Validation error: password shorter than 8.
  ///
  /// In en, this message translates to:
  /// **'Use at least 8 characters'**
  String get authPasswordTooShort;

  /// Validation error: password longer than 72.
  ///
  /// In en, this message translates to:
  /// **'Use at most 72 characters'**
  String get authPasswordTooLong;

  /// Server error on sign-in.
  ///
  /// In en, this message translates to:
  /// **'Wrong email or password'**
  String get authErrorInvalidCredentials;

  /// Server error on sign-up.
  ///
  /// In en, this message translates to:
  /// **'There is already an account with this email'**
  String get authErrorEmailTaken;

  /// Server error: rate limited.
  ///
  /// In en, this message translates to:
  /// **'Too many attempts. Try again in a minute.'**
  String get authErrorRateLimited;

  /// Generic network failure message.
  ///
  /// In en, this message translates to:
  /// **'Can\'t reach the server. Check your connection and try again.'**
  String get errorNetwork;

  /// The room or match plays a game this version of the app can't show.
  ///
  /// In en, this message translates to:
  /// **'This version of Lamma doesn\'t have that game yet. Update the app and try again.'**
  String get errorAppUpdateRequired;

  /// Generic failure message.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong. Please try again.'**
  String get errorGeneric;

  /// Progress label on the onboarding screen.
  ///
  /// In en, this message translates to:
  /// **'Step 2 of 3'**
  String get onboardingStep;

  /// Headline of the onboarding screen.
  ///
  /// In en, this message translates to:
  /// **'Choose your name on Lamma'**
  String get onboardingTitle;

  /// Explains why the username matters.
  ///
  /// In en, this message translates to:
  /// **'Your friends will search for this name to add you and invite you to rooms.'**
  String get onboardingSubtitle;

  /// Label of the username field.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get usernameLabel;

  /// Shown while the availability check runs.
  ///
  /// In en, this message translates to:
  /// **'Checking…'**
  String get usernameChecking;

  /// Availability result: free.
  ///
  /// In en, this message translates to:
  /// **'Name is available'**
  String get usernameAvailable;

  /// Availability result: taken.
  ///
  /// In en, this message translates to:
  /// **'Someone already has this name'**
  String get usernameTaken;

  /// Availability result: reserved.
  ///
  /// In en, this message translates to:
  /// **'This name is reserved'**
  String get usernameReserved;

  /// Availability result: not a valid username.
  ///
  /// In en, this message translates to:
  /// **'Use 3–20 letters, digits, _ or .'**
  String get usernameInvalid;

  /// The availability check failed (network).
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check the name. Try again.'**
  String get usernameCheckFailed;

  /// Server error: username change cooldown.
  ///
  /// In en, this message translates to:
  /// **'You changed your username recently. You can change it again later.'**
  String get usernameCooldown;

  /// Label before the suggested usernames.
  ///
  /// In en, this message translates to:
  /// **'Suggestions:'**
  String get usernameSuggestions;

  /// Label of the display-name field.
  ///
  /// In en, this message translates to:
  /// **'Name shown at the table'**
  String get displayNameLabel;

  /// Validation error: empty display name.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get displayNameRequired;

  /// Rules note under the onboarding form.
  ///
  /// In en, this message translates to:
  /// **'3–20 characters: lowercase English letters, digits, _ and . — you can change it once every 30 days.'**
  String get usernameRules;

  /// Submit button of the onboarding screen.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get onboardingContinue;

  /// Sign-out button on the profile screen.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get profileSignOut;

  /// Bottom navigation: home tab.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get navHome;

  /// Bottom navigation: friends tab.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get navFriends;

  /// Bottom navigation: profile tab.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get navProfile;

  /// Greeting above the player's name on Home.
  ///
  /// In en, this message translates to:
  /// **'Hi'**
  String get homeGreeting;

  /// Title above the game cards on the new Home.
  ///
  /// In en, this message translates to:
  /// **'What will you play?'**
  String get homePickGame;

  /// Gold button on a game card: opens a room of that game.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get homePlay;

  /// What a screen reader says for a whole game card.
  ///
  /// In en, this message translates to:
  /// **'Play {game}. {hint}'**
  String homePlayGame(String game, String hint);

  /// Short line on the Estimation card.
  ///
  /// In en, this message translates to:
  /// **'Every player for themselves'**
  String get homeEstimationHint;

  /// Short line on the Tarneeb card.
  ///
  /// In en, this message translates to:
  /// **'You and your partner'**
  String get homeTarneebHint;

  /// On the gold coin of the Estimation drawing: an estimate of five tricks.
  ///
  /// In en, this message translates to:
  /// **'5?'**
  String get homeEstimationCoin;

  /// Button that joins a room by code (enabled by LAM-60).
  ///
  /// In en, this message translates to:
  /// **'Join with code'**
  String get homeJoinWithCode;

  /// Heading of the room invites section on Home.
  ///
  /// In en, this message translates to:
  /// **'Invites'**
  String get homeInvites;

  /// Empty invites inbox on Home.
  ///
  /// In en, this message translates to:
  /// **'No invites right now. When a friend invites you to a room, it shows up here.'**
  String get homeNoInvites;

  /// Heading of the online friends strip on Home.
  ///
  /// In en, this message translates to:
  /// **'Friends online'**
  String get homeFriendsOnline;

  /// Link from Home to the full friends list.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get homeSeeAll;

  /// Shown when no friend is online.
  ///
  /// In en, this message translates to:
  /// **'None of your friends is online right now.'**
  String get homeNoFriendsOnline;

  /// Label under the add-friend circle on Home.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get homeAddFriend;

  /// Legend under the online friends strip.
  ///
  /// In en, this message translates to:
  /// **'Yellow dot = playing now'**
  String get homeBusyLegend;

  /// Friends screen tab: the friends list.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get friendsTabFriends;

  /// Friends screen tab: pending requests.
  ///
  /// In en, this message translates to:
  /// **'Requests'**
  String get friendsTabRequests;

  /// Friends screen tab: username search.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get friendsTabSearch;

  /// Friend status: connected.
  ///
  /// In en, this message translates to:
  /// **'Online'**
  String get presenceOnline;

  /// Friend status: waiting in a lobby.
  ///
  /// In en, this message translates to:
  /// **'In a room'**
  String get presenceInRoom;

  /// Friend status: playing.
  ///
  /// In en, this message translates to:
  /// **'In a match'**
  String get presenceInMatch;

  /// Friend status: not connected.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get presenceOffline;

  /// Empty friends list.
  ///
  /// In en, this message translates to:
  /// **'No friends yet. Search for your friends by username to add them.'**
  String get friendsEmpty;

  /// Button from the empty friends list to the search tab.
  ///
  /// In en, this message translates to:
  /// **'Find friends'**
  String get friendsFindAction;

  /// Menu item that removes a friend.
  ///
  /// In en, this message translates to:
  /// **'Remove friend'**
  String get friendsRemove;

  /// Confirm button of the remove-friend dialog.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get friendsRemoveConfirm;

  /// Cancel button of a dialog.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// Retry button after a failed load.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get actionRetry;

  /// Body of the remove-friend dialog.
  ///
  /// In en, this message translates to:
  /// **'You will stop seeing each other online. You can add each other again later.'**
  String get friendsRemoveBody;

  /// Heading of incoming friend requests.
  ///
  /// In en, this message translates to:
  /// **'Requests for you'**
  String get requestsIncoming;

  /// Heading of outgoing friend requests.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get requestsOutgoing;

  /// Empty requests tab.
  ///
  /// In en, this message translates to:
  /// **'No friend requests right now.'**
  String get requestsEmpty;

  /// Accept a friend request.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get requestAccept;

  /// Withdraw a sent friend request.
  ///
  /// In en, this message translates to:
  /// **'Cancel request'**
  String get requestCancel;

  /// Label of the username search field.
  ///
  /// In en, this message translates to:
  /// **'Search by username'**
  String get searchLabel;

  /// Shown before enough is typed to search.
  ///
  /// In en, this message translates to:
  /// **'Type at least 2 letters of a username.'**
  String get searchHint;

  /// Shown when the search text cannot be a username.
  ///
  /// In en, this message translates to:
  /// **'Usernames only have English letters, digits, _ and .'**
  String get searchInvalid;

  /// Search result button: send a friend request.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get relationAdd;

  /// Search result label: request already sent.
  ///
  /// In en, this message translates to:
  /// **'Requested'**
  String get relationRequested;

  /// Search result label: already friends.
  ///
  /// In en, this message translates to:
  /// **'Friends'**
  String get relationFriends;

  /// Search failed: rate limited.
  ///
  /// In en, this message translates to:
  /// **'Too many searches. Wait a moment and try again.'**
  String get friendsErrorRateLimited;

  /// Title of the remove-friend dialog.
  ///
  /// In en, this message translates to:
  /// **'Remove {name}?'**
  String friendsRemoveTitle(String name);

  /// Screen-reader label of a friend's menu button.
  ///
  /// In en, this message translates to:
  /// **'Options for {name}'**
  String friendsMoreFor(String name);

  /// Screen-reader label of the decline button.
  ///
  /// In en, this message translates to:
  /// **'Decline {name}\'s request'**
  String requestDecline(String name);

  /// Snack bar after sending a request.
  ///
  /// In en, this message translates to:
  /// **'Request sent to {name}'**
  String friendsRequestSent(String name);

  /// Snack bar after a request is accepted.
  ///
  /// In en, this message translates to:
  /// **'You and {name} are friends now'**
  String friendsNowFriends(String name);

  /// Number of search results.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No one has a username starting with that} =1{1 result} other{{count} results}}'**
  String searchResults(int count);

  /// Screen-reader text of the requests badge.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 friend request} other{{count} friend requests}}'**
  String requestsBadge(int count);

  /// Confirms a dialog that saves an edit.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// The player's username under their name on the profile screen.
  ///
  /// In en, this message translates to:
  /// **'@{username}'**
  String profileUsername(String username);

  /// Under the disabled Google button when the build has no GOOGLE_WEB_CLIENT_ID.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in isn\'t set up in this build yet. Use your email for now.'**
  String get authGoogleNotConfigured;

  /// Google sign-in failed on the device or the API rejected the token.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in didn\'t work. Please try again.'**
  String get authErrorGoogleFailed;

  /// The API refused a Google account whose email Google has not verified.
  ///
  /// In en, this message translates to:
  /// **'Your Google account email isn\'t verified yet. Verify it with Google, then try again.'**
  String get authErrorGoogleEmailUnverified;

  /// The API has Google sign-in turned off (no client ids).
  ///
  /// In en, this message translates to:
  /// **'Google sign-in isn\'t available right now. Use your email and password.'**
  String get authErrorGoogleDisabled;

  /// The email's account is linked to another Google account.
  ///
  /// In en, this message translates to:
  /// **'This email is already linked to a different Google account. Sign in with that one, or with your password.'**
  String get authErrorGoogleConflict;

  /// Google refused the app itself (OAuth client, signing key or consent screen mismatch); retrying won't help.
  ///
  /// In en, this message translates to:
  /// **'Google didn\'t accept sign-in from this version of the app. Use your email and password for now.'**
  String get authErrorGoogleMisconfigured;

  /// Google's sign-in flow was interrupted before it finished.
  ///
  /// In en, this message translates to:
  /// **'Google sign-in was interrupted. Please try again.'**
  String get authErrorGoogleInterrupted;

  /// Label of the camera button on the profile picture.
  ///
  /// In en, this message translates to:
  /// **'Change photo'**
  String get profileChangePhoto;

  /// Choice in the photo sheet: open the camera.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get profilePhotoCamera;

  /// Choice in the photo sheet: open the gallery.
  ///
  /// In en, this message translates to:
  /// **'Choose from your photos'**
  String get profilePhotoGallery;

  /// Choice in the photo sheet: go back to the initial.
  ///
  /// In en, this message translates to:
  /// **'Remove photo'**
  String get profilePhotoRemove;

  /// Title of the dialog that previews a picked photo.
  ///
  /// In en, this message translates to:
  /// **'Your new photo'**
  String get profilePhotoPreviewTitle;

  /// Note under the preview: the server keeps the centre square.
  ///
  /// In en, this message translates to:
  /// **'Your friends see the square in the middle.'**
  String get profilePhotoPreviewNote;

  /// Confirms the photo preview and uploads it.
  ///
  /// In en, this message translates to:
  /// **'Use this photo'**
  String get profilePhotoUse;

  /// Progress while the photo uploads.
  ///
  /// In en, this message translates to:
  /// **'Uploading {percent}%'**
  String profilePhotoUploading(int percent);

  /// Upload refused: file too large.
  ///
  /// In en, this message translates to:
  /// **'This photo is bigger than 2 MB. Pick a smaller one.'**
  String get profilePhotoTooLarge;

  /// Upload refused: not an image.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t a photo we can use. Pick a JPEG, PNG, WebP or GIF.'**
  String get profilePhotoUnsupported;

  /// Upload refused: rate limit.
  ///
  /// In en, this message translates to:
  /// **'You changed your photo many times. Try again in a minute.'**
  String get profilePhotoRateLimited;

  /// Snack bar after a successful upload.
  ///
  /// In en, this message translates to:
  /// **'Photo updated'**
  String get profilePhotoUpdated;

  /// Snack bar after removing the photo.
  ///
  /// In en, this message translates to:
  /// **'Photo removed'**
  String get profilePhotoRemoved;

  /// Profile row that edits the display name.
  ///
  /// In en, this message translates to:
  /// **'Edit name'**
  String get profileEditName;

  /// Snack bar after saving the display name.
  ///
  /// In en, this message translates to:
  /// **'Name saved'**
  String get profileNameSaved;

  /// Profile row that changes the username.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get profileUsernameRow;

  /// Trailing action of the username row.
  ///
  /// In en, this message translates to:
  /// **'Change'**
  String get profileUsernameChange;

  /// Title of the username change sheet.
  ///
  /// In en, this message translates to:
  /// **'Change your username'**
  String get profileUsernameTitle;

  /// Rule under the username field.
  ///
  /// In en, this message translates to:
  /// **'You can change it once every 30 days.'**
  String get profileUsernameNote;

  /// Snack bar after changing the username.
  ///
  /// In en, this message translates to:
  /// **'Username changed'**
  String get profileUsernameSaved;

  /// Profile row that switches the language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get profileLanguage;

  /// Trailing text of the language row: both languages by their own name.
  ///
  /// In en, this message translates to:
  /// **'العربية · English'**
  String get profileLanguageValue;

  /// Lobby title: the host's display name.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s room'**
  String lobbyTitle(String name);

  /// How many seats a player or a bot holds.
  ///
  /// In en, this message translates to:
  /// **'{count} of 4 seated'**
  String lobbySeated(int count);

  /// Label before the room code.
  ///
  /// In en, this message translates to:
  /// **'Code'**
  String get lobbyCode;

  /// Tooltip of the copy button next to the room code.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get lobbyCopyCode;

  /// Snack bar after copying the room code.
  ///
  /// In en, this message translates to:
  /// **'Code copied'**
  String get lobbyCodeCopied;

  /// Under a player who is ready.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get lobbyReady;

  /// Under a player who is not ready.
  ///
  /// In en, this message translates to:
  /// **'Not ready yet'**
  String get lobbyNotReady;

  /// Under the host's seat.
  ///
  /// In en, this message translates to:
  /// **'Host'**
  String get lobbyHost;

  /// Marks the signed-in player's seat.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get lobbyYou;

  /// A seat held by an easy bot.
  ///
  /// In en, this message translates to:
  /// **'Easy bot'**
  String get lobbyBotEasy;

  /// A seat held by a normal bot.
  ///
  /// In en, this message translates to:
  /// **'Bot'**
  String get lobbyBotNormal;

  /// A seat held by a hard bot.
  ///
  /// In en, this message translates to:
  /// **'Hard bot'**
  String get lobbyBotHard;

  /// An empty seat (screen reader).
  ///
  /// In en, this message translates to:
  /// **'Empty seat'**
  String get lobbyEmptySeat;

  /// Host action on an empty seat.
  ///
  /// In en, this message translates to:
  /// **'Add a bot'**
  String get lobbyAddBot;

  /// Host action on an empty seat.
  ///
  /// In en, this message translates to:
  /// **'Add an easy bot'**
  String get lobbyAddEasyBot;

  /// Move to this empty seat.
  ///
  /// In en, this message translates to:
  /// **'Sit here'**
  String get lobbySitHere;

  /// Host action on a bot's seat.
  ///
  /// In en, this message translates to:
  /// **'Remove bot'**
  String get lobbyRemoveBot;

  /// Host action on a player's seat.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from the room'**
  String lobbyKick(String name);

  /// Button that opens the invite sheet.
  ///
  /// In en, this message translates to:
  /// **'Invite friends'**
  String get lobbyInviteFriends;

  /// Note about voice chat under the seats.
  ///
  /// In en, this message translates to:
  /// **'Voice chat opens by itself when the game starts. You can mute your mic or the call any time.'**
  String get lobbyVoiceNote;

  /// Status line for the host: who is not ready.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {names} to be ready'**
  String lobbyWaitingFor(String names);

  /// Status line: empty seats are filled with bots on start.
  ///
  /// In en, this message translates to:
  /// **'Empty seats get a bot'**
  String get lobbyEmptyGetBots;

  /// Status line when the host can start.
  ///
  /// In en, this message translates to:
  /// **'Everyone is ready'**
  String get lobbyAllReady;

  /// Status line for a guest who is ready.
  ///
  /// In en, this message translates to:
  /// **'Waiting for {name} to start'**
  String lobbyWaitingForHost(String name);

  /// Status line for a guest who is not ready.
  ///
  /// In en, this message translates to:
  /// **'Press Ready when you\'re set'**
  String get lobbyPressReady;

  /// Host button that starts the match.
  ///
  /// In en, this message translates to:
  /// **'Start game'**
  String get lobbyStart;

  /// Guest button to become ready.
  ///
  /// In en, this message translates to:
  /// **'I\'m ready'**
  String get lobbyImReady;

  /// Guest button to stop being ready.
  ///
  /// In en, this message translates to:
  /// **'Not ready'**
  String get lobbyCancelReady;

  /// Tooltip of the leave button.
  ///
  /// In en, this message translates to:
  /// **'Leave room'**
  String get lobbyLeave;

  /// Confirm dialog title.
  ///
  /// In en, this message translates to:
  /// **'Leave this room?'**
  String get lobbyLeaveTitle;

  /// Confirm dialog body for a guest.
  ///
  /// In en, this message translates to:
  /// **'Your seat opens up for someone else.'**
  String get lobbyLeaveBody;

  /// Confirm dialog body for the host.
  ///
  /// In en, this message translates to:
  /// **'You\'re the host. Another player becomes host, and the room closes if nobody is left.'**
  String get lobbyLeaveHostBody;

  /// Confirm button of the leave dialog.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get lobbyLeaveConfirm;

  /// Shown after being kicked.
  ///
  /// In en, this message translates to:
  /// **'The host removed you from the room.'**
  String get lobbyKicked;

  /// Shown when the room closed.
  ///
  /// In en, this message translates to:
  /// **'The room closed.'**
  String get lobbyClosed;

  /// Shown after missing a rematch.
  ///
  /// In en, this message translates to:
  /// **'A bot took your seat because you weren\'t ready in time.'**
  String get lobbyReplaced;

  /// Shown when the host role passes to the player.
  ///
  /// In en, this message translates to:
  /// **'You\'re the host now.'**
  String get lobbyNowHost;

  /// Banner while the room socket reconnects.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get lobbyReconnecting;

  /// Error when the lobby can't load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this room.'**
  String get lobbyLoadFailed;

  /// Button back to Home.
  ///
  /// In en, this message translates to:
  /// **'Back home'**
  String get lobbyBackHome;

  /// Shown while opening the match.
  ///
  /// In en, this message translates to:
  /// **'The game is starting…'**
  String get lobbyMatchStarting;

  /// Invite sheet with no friends.
  ///
  /// In en, this message translates to:
  /// **'Add friends first, then invite them here.'**
  String get inviteSheetEmpty;

  /// Send button of the invite sheet.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Invite 1 friend} other{Invite {count} friends}}'**
  String inviteSheetSend(int count);

  /// A friend who already sits in the room.
  ///
  /// In en, this message translates to:
  /// **'In this room'**
  String get inviteSheetInRoom;

  /// Shown when the selection limit is reached.
  ///
  /// In en, this message translates to:
  /// **'You can invite up to 10 at once.'**
  String get inviteSheetLimit;

  /// Snack after inviting.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Invite sent} other{{count} invites sent}}'**
  String invitesSent(int count);

  /// Accept an invitation.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get homeInviteAccept;

  /// Decline an invitation.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get homeInviteDecline;

  /// Dismiss the invitation banner.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get inviteLater;

  /// Join-with-code dialog title.
  ///
  /// In en, this message translates to:
  /// **'Join with a code'**
  String get joinCodeTitle;

  /// Hint of the room code field.
  ///
  /// In en, this message translates to:
  /// **'6 letters and numbers'**
  String get joinCodeHint;

  /// Code field error.
  ///
  /// In en, this message translates to:
  /// **'A room code is 6 letters and numbers.'**
  String get joinCodeInvalid;

  /// Join failed: unknown code.
  ///
  /// In en, this message translates to:
  /// **'No room with that code.'**
  String get roomErrorNotFound;

  /// Join failed: room full.
  ///
  /// In en, this message translates to:
  /// **'That room is full.'**
  String get roomErrorFull;

  /// Join failed: room playing.
  ///
  /// In en, this message translates to:
  /// **'That game already started.'**
  String get roomErrorStarted;

  /// Create or join failed: player is in another room.
  ///
  /// In en, this message translates to:
  /// **'You\'re already in another room.'**
  String get roomErrorAlreadyIn;

  /// Action: leave the other room and retry.
  ///
  /// In en, this message translates to:
  /// **'Leave it and continue'**
  String get roomLeaveOther;

  /// Create or join failed: the player sits in a match still being played (Dec 31).
  ///
  /// In en, this message translates to:
  /// **'You\'re still in a game that\'s going on.'**
  String get roomErrorInGame;

  /// Button: go back to the match or lobby the player is still in.
  ///
  /// In en, this message translates to:
  /// **'Back to my game'**
  String get roomBackToGame;

  /// Home card: the player sits in a match still being played.
  ///
  /// In en, this message translates to:
  /// **'Your game is still going'**
  String get homeBackGame;

  /// Home card: the player sits in a lobby.
  ///
  /// In en, this message translates to:
  /// **'You\'re still in room {code}'**
  String homeBackRoom(String code);

  /// Home card button: go back to the game or room.
  ///
  /// In en, this message translates to:
  /// **'Back to it'**
  String get homeBackAction;

  /// Sit or add bot failed.
  ///
  /// In en, this message translates to:
  /// **'Someone just took that seat.'**
  String get roomErrorSeatTaken;

  /// Start failed.
  ///
  /// In en, this message translates to:
  /// **'Everyone has to be ready first.'**
  String get roomErrorNotReady;

  /// Invite failed.
  ///
  /// In en, this message translates to:
  /// **'You can only invite friends.'**
  String get roomErrorNotFriends;

  /// Host-only action failed.
  ///
  /// In en, this message translates to:
  /// **'Only the host can do that.'**
  String get roomErrorNotHost;

  /// Accepting an invitation that expired.
  ///
  /// In en, this message translates to:
  /// **'This invite is no longer open.'**
  String get roomErrorInviteGone;

  /// Header chip: round number and match length.
  ///
  /// In en, this message translates to:
  /// **'Round {current} of {total}'**
  String tableRound(int current, int total);

  /// Header chip once the trump is set (less room).
  ///
  /// In en, this message translates to:
  /// **'Round {current}/{total}'**
  String tableRoundShort(int current, int total);

  /// Header chip during the call phase.
  ///
  /// In en, this message translates to:
  /// **'Still calling'**
  String get tableCalling;

  /// Header chip: the round trump (a suit sign or Sans).
  ///
  /// In en, this message translates to:
  /// **'Trump {suit}'**
  String tableTrump(String suit);

  /// No trump (GAME_RULES §1).
  ///
  /// In en, this message translates to:
  /// **'Sans'**
  String get tableSans;

  /// Header chip: estimates total more than 13 by count, which has its sign (+1).
  ///
  /// In en, this message translates to:
  /// **'Over {count}'**
  String tableOver(String count);

  /// Header chip: estimates total less than 13 by count, which has its sign (−1).
  ///
  /// In en, this message translates to:
  /// **'Under {count}'**
  String tableUnder(String count);

  /// Header chip: estimates total exactly 13.
  ///
  /// In en, this message translates to:
  /// **'Exactly 13'**
  String get tableExact;

  /// Label of the leave button (icon only).
  ///
  /// In en, this message translates to:
  /// **'Leave match'**
  String get tableLeave;

  /// Seat badge and button: passed in the call phase.
  ///
  /// In en, this message translates to:
  /// **'Pass'**
  String get tablePassed;

  /// Seat badge and button: promised 0 tricks for the round.
  ///
  /// In en, this message translates to:
  /// **'Dash Call'**
  String get tableDashCall;

  /// Dash Call panel title: the question asked before any call (GAME_RULES §3.3).
  ///
  /// In en, this message translates to:
  /// **'Dash Call?'**
  String get tableDashQuestion;

  /// Dash Call panel hint: what a Dash Call promises.
  ///
  /// In en, this message translates to:
  /// **'Promise to take no tricks this round'**
  String get tableDashQuestionHint;

  /// Dash Call panel: the answer that declines a Dash Call.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get tableNoDashCall;

  /// Seat badge of the Caller once playing.
  ///
  /// In en, this message translates to:
  /// **'Call {call} · took {won}'**
  String tableBadgeCaller(String call, int won);

  /// Seat badge: estimated the same as the Caller.
  ///
  /// In en, this message translates to:
  /// **'With {count} · took {won}'**
  String tableBadgeWith(int count, int won);

  /// Seat badge: their estimate and tricks taken.
  ///
  /// In en, this message translates to:
  /// **'Said {count} · took {won}'**
  String tableBadgeSaid(int count, int won);

  /// Seat badge: estimated 0.
  ///
  /// In en, this message translates to:
  /// **'Dash · {won}'**
  String tableBadgeDash(int won);

  /// Seat badge: Dash Called.
  ///
  /// In en, this message translates to:
  /// **'Dash Call · {won}'**
  String tableBadgeDashCall(int won);

  /// Seat badge: has not estimated yet.
  ///
  /// In en, this message translates to:
  /// **'…'**
  String get tableBadgeWaiting;

  /// Seat badge: a bot plays for this player while they are away.
  ///
  /// In en, this message translates to:
  /// **'auto'**
  String get tableAuto;

  /// Name of a bot seat, numbered around the table.
  ///
  /// In en, this message translates to:
  /// **'Bot {number}'**
  String tableBotName(int number);

  /// Name of a seat whose account is gone.
  ///
  /// In en, this message translates to:
  /// **'Player'**
  String get tablePlayer;

  /// The player themself.
  ///
  /// In en, this message translates to:
  /// **'You'**
  String get tableYou;

  /// Centre box in the call phase.
  ///
  /// In en, this message translates to:
  /// **'Highest call so far'**
  String get tableHighestCall;

  /// Centre box before anyone called.
  ///
  /// In en, this message translates to:
  /// **'No call yet'**
  String get tableNoCallYet;

  /// Under the hand: it is the player's move.
  ///
  /// In en, this message translates to:
  /// **'Your turn · {time} left'**
  String tableYourTurn(String time);

  /// Under the hand: must follow the led suit.
  ///
  /// In en, this message translates to:
  /// **'Your turn — play {suit} · {time}'**
  String tableYourTurnFollow(String suit, String time);

  /// Under the hand: whose move it is.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s turn · {time}'**
  String tableTheirTurn(String name, String time);

  /// Title of the call panel.
  ///
  /// In en, this message translates to:
  /// **'Make your call'**
  String get tableCallTitle;

  /// Call panel hint: the highest call so far.
  ///
  /// In en, this message translates to:
  /// **'Must beat {call}'**
  String tableMustBeat(String call);

  /// Call panel, when no call can beat the highest one (a 13 Sans): why only Pass (or Dash Call) is left.
  ///
  /// In en, this message translates to:
  /// **'Nobody can call above {call}, so there is no call left for you this round.'**
  String tableNoHigherCall(String call);

  /// Call panel hint before any call.
  ///
  /// In en, this message translates to:
  /// **'At least {count}'**
  String tableMinCall(int count);

  /// Unit under the number of tricks.
  ///
  /// In en, this message translates to:
  /// **'tricks'**
  String get tableTricks;

  /// Stepper button (icon only).
  ///
  /// In en, this message translates to:
  /// **'Fewer'**
  String get tableFewer;

  /// Stepper button (icon only).
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get tableMore;

  /// Main button of the call panel.
  ///
  /// In en, this message translates to:
  /// **'Call {call}'**
  String tableCallButton(String call);

  /// Title of the estimation panel.
  ///
  /// In en, this message translates to:
  /// **'Your estimate'**
  String get tableEstimateTitle;

  /// Estimation panel hint: the contract.
  ///
  /// In en, this message translates to:
  /// **'{name} called {call}'**
  String tableEstimateHint(String name, String call);

  /// Label under the estimate equal to the call.
  ///
  /// In en, this message translates to:
  /// **'With'**
  String get tableWith;

  /// Label under the estimate 0.
  ///
  /// In en, this message translates to:
  /// **'Dash'**
  String get tableDash;

  /// Why one estimate is disabled (risk rule).
  ///
  /// In en, this message translates to:
  /// **'The last estimate can\'t make the total exactly 13.'**
  String get tableRiskRule;

  /// A move the server refused or did not answer.
  ///
  /// In en, this message translates to:
  /// **'That move didn\'t go through. Try again.'**
  String get tableMoveRefused;

  /// Shown when all four passed.
  ///
  /// In en, this message translates to:
  /// **'Everyone passed. New deal coming.'**
  String get tableRedeal;

  /// Title of the round score sheet.
  ///
  /// In en, this message translates to:
  /// **'Round result'**
  String get tableRoundResult;

  /// Deal check passed.
  ///
  /// In en, this message translates to:
  /// **'The deal checks out'**
  String get tableDealVerified;

  /// Explains the deal check.
  ///
  /// In en, this message translates to:
  /// **'The card order was locked with a code before the call. It\'s revealed now and it matches.'**
  String get tableDealVerifiedBody;

  /// Deal check failed.
  ///
  /// In en, this message translates to:
  /// **'This deal didn\'t match its code'**
  String get tableDealFailed;

  /// Button: show the deal check details.
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get tableDealDetails;

  /// Details: label of the commitment.
  ///
  /// In en, this message translates to:
  /// **'Code shown before the call'**
  String get tableDealCode;

  /// Details: label of the salt.
  ///
  /// In en, this message translates to:
  /// **'Secret revealed after the round'**
  String get tableDealSalt;

  /// Round score sheet footer.
  ///
  /// In en, this message translates to:
  /// **'Next round in {seconds}'**
  String tableNextRound(int seconds);

  /// Score sheet before the first round ends.
  ///
  /// In en, this message translates to:
  /// **'No round is scored yet.'**
  String get tableScoreboardEmpty;

  /// Score sheet: totals row.
  ///
  /// In en, this message translates to:
  /// **'Total'**
  String get tableTotal;

  /// Score sheet: round column.
  ///
  /// In en, this message translates to:
  /// **'Round'**
  String get tableRoundColumn;

  /// Leave confirmation title.
  ///
  /// In en, this message translates to:
  /// **'Leave the match?'**
  String get tableLeaveTitle;

  /// Leave confirmation body.
  ///
  /// In en, this message translates to:
  /// **'A bot plays your seat until the end.'**
  String get tableLeaveBody;

  /// Leave confirmation button.
  ///
  /// In en, this message translates to:
  /// **'Leave'**
  String get tableLeaveConfirm;

  /// The match could not be loaded.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open this match.'**
  String get tableLoadFailed;

  /// Main button of the estimation panel.
  ///
  /// In en, this message translates to:
  /// **'Say {count}'**
  String tableEstimateButton(int count);

  /// Shown while a move waits for its answer.
  ///
  /// In en, this message translates to:
  /// **'Sending…'**
  String get tablePending;

  /// Banner while the host's rematch waits for players to be ready.
  ///
  /// In en, this message translates to:
  /// **'Rematch · {time} left to press Ready'**
  String lobbyRematch(String time);

  /// Line above the winner on the results screen.
  ///
  /// In en, this message translates to:
  /// **'Match over · {count, plural, =1{1 round} other{{count} rounds}}'**
  String resultsOver(int count);

  /// Results title when the player alone came first.
  ///
  /// In en, this message translates to:
  /// **'You won!'**
  String get resultsYouWon;

  /// Results title: who came first.
  ///
  /// In en, this message translates to:
  /// **'{names} won!'**
  String resultsWon(String names);

  /// Results title when several players share first place.
  ///
  /// In en, this message translates to:
  /// **'Tie for first: {names}'**
  String resultsTie(String names);

  /// Joins the last two names in a list.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String resultsAnd(String first, String second);

  /// Name and final total under a podium avatar.
  ///
  /// In en, this message translates to:
  /// **'{name} · {total}'**
  String resultsNameTotal(String name, String total);

  /// Stat card label.
  ///
  /// In en, this message translates to:
  /// **'Your best round'**
  String get resultsBestRound;

  /// Stat card value: the round and its points.
  ///
  /// In en, this message translates to:
  /// **'Round {number} · {points}'**
  String resultsBestRoundValue(int number, String points);

  /// Stat card label: rounds where the player took what they said.
  ///
  /// In en, this message translates to:
  /// **'Made your number'**
  String get resultsMadeIt;

  /// Stat card value.
  ///
  /// In en, this message translates to:
  /// **'{made} of {total}'**
  String resultsMadeItValue(int made, int total);

  /// Host's button: play again with the same table.
  ///
  /// In en, this message translates to:
  /// **'Rematch with the same group'**
  String get resultsRematch;

  /// Guest's button: go back to the room's lobby.
  ///
  /// In en, this message translates to:
  /// **'Back to the room'**
  String get resultsBackToRoom;

  /// Button to go home.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get resultsHome;

  /// Profile row that opens the match history.
  ///
  /// In en, this message translates to:
  /// **'Match history'**
  String get profileHistory;

  /// Match history screen title.
  ///
  /// In en, this message translates to:
  /// **'Match history'**
  String get historyTitle;

  /// Empty history title.
  ///
  /// In en, this message translates to:
  /// **'No finished matches yet'**
  String get historyEmpty;

  /// Empty history body.
  ///
  /// In en, this message translates to:
  /// **'Your matches show up here once they end.'**
  String get historyEmptyBody;

  /// History failed to load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load your matches.'**
  String get historyLoadFailed;

  /// Button that loads the next page of matches.
  ///
  /// In en, this message translates to:
  /// **'Show more'**
  String get historyLoadMore;

  /// The player's place in a past match.
  ///
  /// In en, this message translates to:
  /// **'Place {place}'**
  String historyPlace(int place);

  /// Match detail screen title.
  ///
  /// In en, this message translates to:
  /// **'Match details'**
  String get historyMatchTitle;

  /// Section title on the match detail.
  ///
  /// In en, this message translates to:
  /// **'Final standings'**
  String get historyStandings;

  /// Shown for an abandoned or live match.
  ///
  /// In en, this message translates to:
  /// **'This match didn\'t reach its end.'**
  String get historyUnfinished;

  /// Section title on the match detail.
  ///
  /// In en, this message translates to:
  /// **'Round by round'**
  String get historyRounds;

  /// A round's title on the match detail.
  ///
  /// In en, this message translates to:
  /// **'Round {number}'**
  String historyRoundTitle(int number);

  /// A round where nobody called.
  ///
  /// In en, this message translates to:
  /// **'Everyone passed'**
  String get historyAllPassed;

  /// Column: the seat's number for the round.
  ///
  /// In en, this message translates to:
  /// **'Said'**
  String get historySaid;

  /// Column: tricks the seat took.
  ///
  /// In en, this message translates to:
  /// **'Took'**
  String get historyTook;

  /// Column: points the seat got in the round.
  ///
  /// In en, this message translates to:
  /// **'Points'**
  String get historyPoints;

  /// Button that checks a round's deal against its code.
  ///
  /// In en, this message translates to:
  /// **'Check the deal'**
  String get historyCheckDeal;

  /// A round with no revealed deal to check.
  ///
  /// In en, this message translates to:
  /// **'This deal wasn\'t revealed.'**
  String get historyNotRevealed;

  /// Button that opens the chat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get chatOpen;

  /// Spoken label of the chat button's badge.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new message} other{{count} new messages}}'**
  String chatUnread(int count);

  /// Chat sheet title.
  ///
  /// In en, this message translates to:
  /// **'Table chat'**
  String get chatTitle;

  /// Chat with no messages.
  ///
  /// In en, this message translates to:
  /// **'No messages yet. Say hi!'**
  String get chatEmpty;

  /// Loads the previous page of the chat.
  ///
  /// In en, this message translates to:
  /// **'Show older messages'**
  String get chatOlder;

  /// Chat input placeholder.
  ///
  /// In en, this message translates to:
  /// **'Write a message…'**
  String get chatHint;

  /// Send button of the chat.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get chatSend;

  /// Quick phrase.
  ///
  /// In en, this message translates to:
  /// **'Hurry up!'**
  String get chatQuickHurry;

  /// Quick phrase.
  ///
  /// In en, this message translates to:
  /// **'Good game'**
  String get chatQuickGoodGame;

  /// Quick phrase.
  ///
  /// In en, this message translates to:
  /// **'My bad'**
  String get chatQuickSorry;

  /// Quick phrase.
  ///
  /// In en, this message translates to:
  /// **'Nice!'**
  String get chatQuickNice;

  /// Too many messages in a short time.
  ///
  /// In en, this message translates to:
  /// **'You\'re sending fast. Wait a few seconds.'**
  String get chatRateLimited;

  /// Chat failed to load.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the chat.'**
  String get chatLoadFailed;

  /// After muting a player's chat.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s chat is hidden. Long-press again to show it.'**
  String chatMuted(String name);

  /// After unmuting a player's chat.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s chat shows again.'**
  String chatUnmuted(String name);

  /// Card that asks to join the voice call.
  ///
  /// In en, this message translates to:
  /// **'Talk with the table?'**
  String get voiceAskTitle;

  /// Why the app asks for the microphone, shown before the system asks.
  ///
  /// In en, this message translates to:
  /// **'Lamma uses your microphone for the table\'s voice call. You can mute your mic or the call any time.'**
  String get voiceAskBody;

  /// Button that joins the voice call.
  ///
  /// In en, this message translates to:
  /// **'Join voice'**
  String get voiceAskJoin;

  /// Button that skips the voice call for this match.
  ///
  /// In en, this message translates to:
  /// **'Not now'**
  String get voiceAskLater;

  /// Mic button while the mic is on.
  ///
  /// In en, this message translates to:
  /// **'Mute my microphone'**
  String get voiceMuteMic;

  /// Mic button while the mic is off.
  ///
  /// In en, this message translates to:
  /// **'Turn my microphone on'**
  String get voiceUnmuteMic;

  /// Speaker button while the call is heard.
  ///
  /// In en, this message translates to:
  /// **'Mute the call'**
  String get voiceMuteCall;

  /// Speaker button while the call is muted.
  ///
  /// In en, this message translates to:
  /// **'Hear the call again'**
  String get voiceUnmuteCall;

  /// Button that joins the call after skipping it.
  ///
  /// In en, this message translates to:
  /// **'Join the voice call'**
  String get voiceJoinCall;

  /// Banner when the microphone permission is denied.
  ///
  /// In en, this message translates to:
  /// **'Your microphone is blocked, so voice is off. Chat still works.'**
  String get voiceDenied;

  /// Banner when the call can't be reached.
  ///
  /// In en, this message translates to:
  /// **'Voice isn\'t available right now. Chat still works.'**
  String get voiceFailed;

  /// Banner over the table when the server has no voice service (LiveKit) configured.
  ///
  /// In en, this message translates to:
  /// **'Voice chat isn\'t set up on the server yet. Text chat still works.'**
  String get voiceNotSetUp;

  /// Banner while the call reconnects.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting voice…'**
  String get voiceReconnecting;

  /// Spoken label of a seat whose player is talking.
  ///
  /// In en, this message translates to:
  /// **'{name} is speaking'**
  String voiceSpeaking(String name);

  /// Spoken label of a seat whose mic is muted.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s microphone is off'**
  String voiceMicOff(String name);

  /// Spoken label of a seat whose player is not in the call.
  ///
  /// In en, this message translates to:
  /// **'{name} isn\'t in the voice call'**
  String voiceNotInCall(String name);

  /// Title of the ongoing-call notification on Android.
  ///
  /// In en, this message translates to:
  /// **'Lamma voice call'**
  String get voiceNotificationTitle;

  /// Text of the ongoing-call notification on Android.
  ///
  /// In en, this message translates to:
  /// **'You\'re in the table\'s voice call.'**
  String get voiceNotificationText;

  /// Opens the sticker sheet at the table or in the chat.
  ///
  /// In en, this message translates to:
  /// **'Stickers'**
  String get stickersOpen;

  /// Tab: the built-in sticker pack.
  ///
  /// In en, this message translates to:
  /// **'Lamma pack'**
  String get stickersTabPack;

  /// Tab: the player's own stickers.
  ///
  /// In en, this message translates to:
  /// **'My stickers'**
  String get stickersTabMine;

  /// Tab: the player's friends' stickers.
  ///
  /// In en, this message translates to:
  /// **'Friends\''**
  String get stickersTabFriends;

  /// Empty My stickers tab.
  ///
  /// In en, this message translates to:
  /// **'You have no stickers of your own yet. Add a picture from your phone.'**
  String get stickersMineEmpty;

  /// Empty Friends' tab.
  ///
  /// In en, this message translates to:
  /// **'Stickers your friends add show here.'**
  String get stickersFriendsEmpty;

  /// Tile that picks a picture to make a sticker.
  ///
  /// In en, this message translates to:
  /// **'Make a sticker from a photo'**
  String get stickersAdd;

  /// Sending stickers too fast (5 in 10 s).
  ///
  /// In en, this message translates to:
  /// **'Too many stickers at once. Wait a few seconds.'**
  String get stickersRateLimited;

  /// Sticker quota reached.
  ///
  /// In en, this message translates to:
  /// **'You already have {count} stickers, the most you can keep. Delete one to add another.'**
  String stickersQuota(int count);

  /// Upload over 2 MB.
  ///
  /// In en, this message translates to:
  /// **'That picture is over 2 MB. Pick a smaller one.'**
  String get stickersTooLarge;

  /// Upload is not a usable picture.
  ///
  /// In en, this message translates to:
  /// **'Use a PNG, WebP or GIF picture.'**
  String get stickersUnsupported;

  /// Sticker list failed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the stickers. Try again.'**
  String get stickersLoadFailed;

  /// Retry loading stickers.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get stickersRetry;

  /// Confirms deleting a sticker.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get stickersDelete;

  /// Delete dialog.
  ///
  /// In en, this message translates to:
  /// **'Delete this sticker from your stickers?'**
  String get stickersDeleteConfirm;

  /// Long-press action on a sticker in the chat.
  ///
  /// In en, this message translates to:
  /// **'Save to my stickers'**
  String get stickersSave;

  /// After saving a sticker.
  ///
  /// In en, this message translates to:
  /// **'Saved to your stickers.'**
  String get stickersSaved;

  /// A chat message whose sticker was deleted by its owner.
  ///
  /// In en, this message translates to:
  /// **'Sticker removed'**
  String get stickerRemoved;

  /// Crop screen title.
  ///
  /// In en, this message translates to:
  /// **'Fit your sticker in the square'**
  String get stickersCropTitle;

  /// Crop screen hint.
  ///
  /// In en, this message translates to:
  /// **'Pinch and drag to choose what shows.'**
  String get stickersCropHint;

  /// Crop screen confirm.
  ///
  /// In en, this message translates to:
  /// **'Use this'**
  String get stickersCropUse;

  /// Label of a sticker the players added.
  ///
  /// In en, this message translates to:
  /// **'Sticker'**
  String get stickerCustom;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Your partner sold you out'**
  String get stickerSahbakBaak;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Where\'s the trump?'**
  String get stickerElTarneebFein;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Dash, boss'**
  String get stickerDashYaMoallem;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'What kind of play is this?'**
  String get stickerEhElLeabDah;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'With!'**
  String get stickerWith;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Over or under?'**
  String get stickerOverWalaUnder;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'What are you waiting for?'**
  String get stickerMestanniEh;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Stay strong'**
  String get stickerKhallikGamed;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Hurry up'**
  String get stickerYallaBesoraa;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Nice play'**
  String get stickerLaabaHelwa;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Never mind'**
  String get stickerMaalesh;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'We\'re winning'**
  String get stickerKasbaneen;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Bad luck'**
  String get stickerHazzWehesh;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Got it!'**
  String get stickerAkhadtaha;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'Give me a moment'**
  String get stickerSabrakAlayya;

  /// Built-in sticker.
  ///
  /// In en, this message translates to:
  /// **'The cards'**
  String get stickerElKotsheena;

  /// Caption under a sticker popping over a seat.
  ///
  /// In en, this message translates to:
  /// **'{name} sent a sticker'**
  String stickerSentBy(String name);

  /// Title of the house rules sheet.
  ///
  /// In en, this message translates to:
  /// **'Game rules'**
  String get rulesTitle;

  /// Badge: the rules are the standard ones.
  ///
  /// In en, this message translates to:
  /// **'Standard rules'**
  String get rulesStandard;

  /// Badge: the rules were changed.
  ///
  /// In en, this message translates to:
  /// **'House rules'**
  String get rulesHouse;

  /// Rules summary: rounds.
  ///
  /// In en, this message translates to:
  /// **'{count} rounds'**
  String rulesSummaryRounds(int count);

  /// Rules summary: lowest call.
  ///
  /// In en, this message translates to:
  /// **'min call {count}'**
  String rulesSummaryMinCall(int count);

  /// Rules summary: Dash Call allowed.
  ///
  /// In en, this message translates to:
  /// **'Dash Call ✓'**
  String get rulesSummaryDashOn;

  /// Rules summary: Dash Call not allowed.
  ///
  /// In en, this message translates to:
  /// **'Dash Call ✗'**
  String get rulesSummaryDashOff;

  /// Rules section.
  ///
  /// In en, this message translates to:
  /// **'Match'**
  String get rulesSectionMatch;

  /// Rules section.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get rulesSectionCall;

  /// Rules section.
  ///
  /// In en, this message translates to:
  /// **'Estimation'**
  String get rulesSectionEstimation;

  /// Rules section.
  ///
  /// In en, this message translates to:
  /// **'Scoring'**
  String get rulesSectionScoring;

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'Rounds'**
  String get rulesRounds;

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'Time per turn'**
  String get rulesTurnTimer;

  /// Seconds, short.
  ///
  /// In en, this message translates to:
  /// **'{count} s'**
  String rulesSeconds(int count);

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'Lowest call'**
  String get rulesMinCall;

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'Dash Call allowed'**
  String get rulesDashCall;

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'Most Dash Calls in a round'**
  String get rulesMaxDash;

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'When everyone passes'**
  String get rulesAllPass;

  /// All-pass option.
  ///
  /// In en, this message translates to:
  /// **'Deal again'**
  String get rulesAllPassRedeal;

  /// All-pass option.
  ///
  /// In en, this message translates to:
  /// **'Dealer must call'**
  String get rulesAllPassDealer;

  /// Rule label.
  ///
  /// In en, this message translates to:
  /// **'Risk rule: estimates can\'t add up to 13'**
  String get rulesRiskRule;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Made it exactly'**
  String get rulesExactBase;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Caller bonus'**
  String get rulesCallerBonus;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'With bonus'**
  String get rulesWithBonus;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Dash made, under'**
  String get rulesDashMadeUnder;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Dash made, over'**
  String get rulesDashMadeOver;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Dash missed, under'**
  String get rulesDashMissedUnder;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Dash missed, over'**
  String get rulesDashMissedOver;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Dash Call'**
  String get rulesDashCallPoints;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Only one made it'**
  String get rulesOnlyWinner;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Only one missed'**
  String get rulesOnlyLoser;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Big call from (tricks)'**
  String get rulesBigCallFrom;

  /// Scoring label.
  ///
  /// In en, this message translates to:
  /// **'Big call multiplier'**
  String get rulesBigCallTimes;

  /// Stepper button tooltip.
  ///
  /// In en, this message translates to:
  /// **'More: {label}'**
  String rulesIncrease(String label);

  /// Stepper button tooltip.
  ///
  /// In en, this message translates to:
  /// **'Less: {label}'**
  String rulesDecrease(String label);

  /// Button.
  ///
  /// In en, this message translates to:
  /// **'Reset to standard rules'**
  String get rulesReset;

  /// Switch in the room's rules sheet.
  ///
  /// In en, this message translates to:
  /// **'Save as my default'**
  String get rulesSaveDefault;

  /// Button.
  ///
  /// In en, this message translates to:
  /// **'Save rules'**
  String get rulesSave;

  /// After saving.
  ///
  /// In en, this message translates to:
  /// **'Rules saved.'**
  String get rulesSaved;

  /// Read-only note for guests.
  ///
  /// In en, this message translates to:
  /// **'Only the host changes the rules.'**
  String get rulesHostOnly;

  /// Note for the host.
  ///
  /// In en, this message translates to:
  /// **'Saving asks everyone to get ready again.'**
  String get rulesClearsReady;

  /// Error.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t load the rules. Try again.'**
  String get rulesLoadFailed;

  /// Retry button.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get rulesRetry;

  /// Link that shows the rules a match was played by.
  ///
  /// In en, this message translates to:
  /// **'Rules'**
  String get rulesLink;

  /// Match rules unavailable.
  ///
  /// In en, this message translates to:
  /// **'The rules of this match can\'t be shown.'**
  String get rulesUnknown;

  /// Profile row.
  ///
  /// In en, this message translates to:
  /// **'My group\'s rules'**
  String get profileHouseRules;

  /// Profile row subtitle.
  ///
  /// In en, this message translates to:
  /// **'New rooms you open start with these.'**
  String get profileHouseRulesHint;

  /// The install page's heading (/install).
  ///
  /// In en, this message translates to:
  /// **'Get Lamma on your Android phone'**
  String get installTitle;

  /// Button that downloads the Android app file.
  ///
  /// In en, this message translates to:
  /// **'Download the APK'**
  String get installDownload;

  /// Under the download button.
  ///
  /// In en, this message translates to:
  /// **'For Android 6 and newer. On an iPhone or a computer, play in the browser.'**
  String get installAndroidOnly;

  /// Under the QR code of the download link.
  ///
  /// In en, this message translates to:
  /// **'On a computer? Scan this with your phone\'s camera to download it there.'**
  String get installScan;

  /// Heading above the install steps.
  ///
  /// In en, this message translates to:
  /// **'How to install it'**
  String get installStepsTitle;

  /// The number in a step's circle.
  ///
  /// In en, this message translates to:
  /// **'{number}'**
  String installStepNumber(int number);

  /// Install step 1.
  ///
  /// In en, this message translates to:
  /// **'Open lamma.apk from your notifications or the Downloads folder once it has downloaded.'**
  String get installStep1;

  /// Install step 2: allowing installs from outside the Play Store.
  ///
  /// In en, this message translates to:
  /// **'If Android stops you, tap Settings and allow your browser to install unknown apps, then go back.'**
  String get installStep2;

  /// Install step 3.
  ///
  /// In en, this message translates to:
  /// **'Tap Install, then open Lamma and sign in.'**
  String get installStep3;

  /// Install step 4: updating.
  ///
  /// In en, this message translates to:
  /// **'To update, download the new file and install it the same way. Your account and friends stay.'**
  String get installStep4;

  /// What the app asks permission for.
  ///
  /// In en, this message translates to:
  /// **'Lamma asks for the microphone only for the voice call, and keeps a notification while a call is on.'**
  String get installPermissions;

  /// Button to the web app's sign-in.
  ///
  /// In en, this message translates to:
  /// **'Play in the browser instead'**
  String get installPlayWeb;

  /// Snack bar when the browser can't be opened.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the download. Copy this link into your browser: {url}'**
  String installOpenFailed(String url);

  /// Name of the Estimation game.
  ///
  /// In en, this message translates to:
  /// **'Estimation'**
  String get gameEstimation;

  /// Name of the Tarneeb game.
  ///
  /// In en, this message translates to:
  /// **'Tarneeb'**
  String get gameTarneeb;

  /// One line about Estimation.
  ///
  /// In en, this message translates to:
  /// **'Everyone for themselves: say your tricks and make them.'**
  String get gameEstimationHint;

  /// One line about Tarneeb.
  ///
  /// In en, this message translates to:
  /// **'Two teams: partners sit facing each other.'**
  String get gameTarneebHint;

  /// An invitation that names the game.
  ///
  /// In en, this message translates to:
  /// **'{name} invited you to play {game}'**
  String homeInviteFromGame(String name, String game);

  /// Seat label: you or your partner.
  ///
  /// In en, this message translates to:
  /// **'Your team'**
  String get lobbyYourTeam;

  /// Seat label: an opponent.
  ///
  /// In en, this message translates to:
  /// **'Other team'**
  String get lobbyOtherTeam;

  /// How teams are chosen in the Tarneeb lobby.
  ///
  /// In en, this message translates to:
  /// **'Partners face each other. Move to another empty seat to change partner.'**
  String get lobbyTeamsHint;

  /// Rules summary: the score that ends a Tarneeb match.
  ///
  /// In en, this message translates to:
  /// **'to {count}'**
  String rulesSummaryTarget(int count);

  /// Rules summary: the lowest Tarneeb bid.
  ///
  /// In en, this message translates to:
  /// **'min bid {count}'**
  String rulesSummaryMinBid(int count);

  /// Tarneeb rule: the target score.
  ///
  /// In en, this message translates to:
  /// **'Winning score'**
  String get rulesTargetScore;

  /// Tarneeb rules section.
  ///
  /// In en, this message translates to:
  /// **'Bidding'**
  String get rulesSectionBidding;

  /// Tarneeb rule.
  ///
  /// In en, this message translates to:
  /// **'Lowest bid'**
  String get rulesMinBid;

  /// Tarneeb scoring rule.
  ///
  /// In en, this message translates to:
  /// **'Bid 13 and made it: add'**
  String get rulesKabootMade;

  /// Tarneeb scoring rule.
  ///
  /// In en, this message translates to:
  /// **'Bid 13 and missed: take off'**
  String get rulesKabootMissed;

  /// Tarneeb rules nobody can change.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get rulesSectionFixed;

  /// Fixed Tarneeb rule.
  ///
  /// In en, this message translates to:
  /// **'All four pass: the cards are dealt again'**
  String get rulesTarneebRedeal;

  /// Fixed Tarneeb rule.
  ///
  /// In en, this message translates to:
  /// **'No Sans: every bid names a trump suit'**
  String get rulesTarneebNoSans;

  /// Fixed Tarneeb rule.
  ///
  /// In en, this message translates to:
  /// **'The buyer leads the first trick with any card'**
  String get rulesTarneebFirstLead;

  /// On the seat opposite the player, and instead of the partner's name in the bidding.
  ///
  /// In en, this message translates to:
  /// **'Partner'**
  String get tarneebPartner;

  /// Middle of the team strip before play starts.
  ///
  /// In en, this message translates to:
  /// **'Bidding'**
  String get tarneebBidding;

  /// Label of the highest bid so far.
  ///
  /// In en, this message translates to:
  /// **'Highest bid'**
  String get tarneebHighestBid;

  /// Nobody has bid in this round.
  ///
  /// In en, this message translates to:
  /// **'No bid yet'**
  String get tarneebNoBidYet;

  /// Title of the bid panel.
  ///
  /// In en, this message translates to:
  /// **'Your bid'**
  String get tarneebBidTitle;

  /// Sends the bid, such as 8 ♠.
  ///
  /// In en, this message translates to:
  /// **'Bid {bid}'**
  String tarneebBidButton(String bid);

  /// The player's own line during play, when they are the highest bidder.
  ///
  /// In en, this message translates to:
  /// **'Buyer {bid}'**
  String tarneebBuyer(String bid);

  /// Tricks a team has taken.
  ///
  /// In en, this message translates to:
  /// **'Took {won}'**
  String tarneebTook(int won);

  /// Tricks the buying team has taken, against its bid.
  ///
  /// In en, this message translates to:
  /// **'Bid {bid} · took {won}'**
  String tarneebTookOf(int won, int bid);

  /// A scored round the player's bid won.
  ///
  /// In en, this message translates to:
  /// **'You bid {bid} and made it'**
  String tarneebYouMade(String bid);

  /// A scored round the player's bid lost.
  ///
  /// In en, this message translates to:
  /// **'You bid {bid} and missed'**
  String tarneebYouMissed(String bid);

  /// A scored round someone made.
  ///
  /// In en, this message translates to:
  /// **'{name} bid {bid} and made it'**
  String tarneebMade(String name, String bid);

  /// A scored round someone missed.
  ///
  /// In en, this message translates to:
  /// **'{name} bid {bid} and missed'**
  String tarneebMissed(String name, String bid);

  /// Under "The deal checks out" in Tarneeb.
  ///
  /// In en, this message translates to:
  /// **'The card order was locked with a code before the bidding. It\'s revealed now and it matches.'**
  String get tarneebDealVerifiedBody;

  /// Heading of the commitment in Tarneeb.
  ///
  /// In en, this message translates to:
  /// **'Code shown before the bidding'**
  String get tarneebDealCode;

  /// Column of the score sheet.
  ///
  /// In en, this message translates to:
  /// **'Bid'**
  String get tarneebBidColumn;

  /// Results title.
  ///
  /// In en, this message translates to:
  /// **'Your team won!'**
  String get tarneebYourTeamWon;

  /// Results title.
  ///
  /// In en, this message translates to:
  /// **'The other team won'**
  String get tarneebOtherTeamWon;

  /// Before how the last round went, on the results.
  ///
  /// In en, this message translates to:
  /// **'Last round'**
  String get tarneebLastRound;

  /// Results statistic.
  ///
  /// In en, this message translates to:
  /// **'Your team\'s best round'**
  String get tarneebBestRound;

  /// Results statistic.
  ///
  /// In en, this message translates to:
  /// **'Bids your team made'**
  String get tarneebBidsMade;

  /// Results statistic: the team never won the bidding.
  ///
  /// In en, this message translates to:
  /// **'None bought'**
  String get tarneebNeverBought;

  /// The host asks for another match; the teams stay.
  ///
  /// In en, this message translates to:
  /// **'Rematch with the same partners'**
  String get tarneebRematch;

  /// History row of a team game.
  ///
  /// In en, this message translates to:
  /// **'Won'**
  String get historyWon;

  /// History row of a team game.
  ///
  /// In en, this message translates to:
  /// **'Lost'**
  String get historyLost;

  /// Title of the page that picks how the player's own card table looks, its row in the profile, and the label of its button on the table (icon only).
  ///
  /// In en, this message translates to:
  /// **'Table look'**
  String get lookTitle;

  /// Under the title of the table look page.
  ///
  /// In en, this message translates to:
  /// **'Only you see it. Your friends keep their own table.'**
  String get lookOnlyYou;

  /// Screen reader label of the rating chip on Home (Dec 31).
  ///
  /// In en, this message translates to:
  /// **'Rating: {rating}'**
  String walletRating(String rating);

  /// Screen reader label of the coins chip on Home (Dec 31).
  ///
  /// In en, this message translates to:
  /// **'Coins: {coins}'**
  String walletCoins(int coins);

  /// Top of the table look shop (Dec 31).
  ///
  /// In en, this message translates to:
  /// **'Your coins: {coins}. Win games to earn more.'**
  String lookYourCoins(int coins);

  /// Price of a table look in the shop.
  ///
  /// In en, this message translates to:
  /// **'{price} coins'**
  String lookPrice(int price);

  /// Dialog title: buy a table look with coins.
  ///
  /// In en, this message translates to:
  /// **'Buy {name}?'**
  String lookBuyTitle(String name);

  /// Dialog text: what the look costs and the coins the player has.
  ///
  /// In en, this message translates to:
  /// **'It costs {price} coins, and you have {coins}.'**
  String lookBuyBody(int price, int coins);

  /// Button: buy the table look.
  ///
  /// In en, this message translates to:
  /// **'Buy'**
  String get lookBuy;

  /// Dialog text: not enough coins for a look.
  ///
  /// In en, this message translates to:
  /// **'You need {missing} more coins. Finishing a game as King earns 10, as Sub-King 2.'**
  String lookNeedCoins(int missing);

  /// The server said the coins don't cover the price.
  ///
  /// In en, this message translates to:
  /// **'You don\'t have enough coins for that.'**
  String get errorNotEnoughCoins;

  /// First place in a finished Estimation match.
  ///
  /// In en, this message translates to:
  /// **'King'**
  String get placeKing;

  /// Second place.
  ///
  /// In en, this message translates to:
  /// **'Sub King'**
  String get placeSubKing;

  /// Third place.
  ///
  /// In en, this message translates to:
  /// **'Sub Koz'**
  String get placeSubKoz;

  /// Fourth place.
  ///
  /// In en, this message translates to:
  /// **'Koz'**
  String get placeKoz;

  /// Results: the player's place and what it earned (Dec 31).
  ///
  /// In en, this message translates to:
  /// **'You finished {place}: {rating} rating, {coins} coins'**
  String resultsReward(String place, String rating, String coins);

  /// Name of the default table look: green cloth with a gold frame.
  ///
  /// In en, this message translates to:
  /// **'Classic felt'**
  String get lookClassicFelt;

  /// Name of a table look: wood with a brass tray, like an old Egyptian coffee shop.
  ///
  /// In en, this message translates to:
  /// **'Coffee shop'**
  String get lookCoffeeShop;

  /// Name of a table look: lanterns in a blue night.
  ///
  /// In en, this message translates to:
  /// **'Ramadan night'**
  String get lookRamadanNight;

  /// Name of a table look: the sewn fabric of Egyptian tents; keep the Arabic word.
  ///
  /// In en, this message translates to:
  /// **'Khayameya'**
  String get lookKhayameya;

  /// Name of a table look: purple and gold with a crown.
  ///
  /// In en, this message translates to:
  /// **'Royal palace'**
  String get lookRoyalPalace;

  /// Name of a table look: glowing tubes and a grid.
  ///
  /// In en, this message translates to:
  /// **'Neon'**
  String get lookNeon;

  /// Name of a table look: the Nile with a felucca and the city.
  ///
  /// In en, this message translates to:
  /// **'Nile night'**
  String get lookNileNight;

  /// Name of a table look: a pitch at night.
  ///
  /// In en, this message translates to:
  /// **'Football stadium'**
  String get lookFootballStadium;

  /// Name of a table look: stars and planets.
  ///
  /// In en, this message translates to:
  /// **'Space'**
  String get lookSpace;

  /// Name of a table look: Moroccan mosaic tiles; keep the word zellige.
  ///
  /// In en, this message translates to:
  /// **'Blue zellige'**
  String get lookBlueZellige;

  /// History row of a team game.
  ///
  /// In en, this message translates to:
  /// **'With {partner}, against {others}'**
  String historyWithAgainst(String partner, String others);

  /// Tab at the top of the table: pull it down for the earlier rounds.
  ///
  /// In en, this message translates to:
  /// **'Scores'**
  String get scoreStrip;

  /// Screen reader: a player's total.
  ///
  /// In en, this message translates to:
  /// **'Score {points}'**
  String seatScore(String points);

  /// Screen reader: a player's points in the round just played.
  ///
  /// In en, this message translates to:
  /// **'{points} this round'**
  String seatPoints(String points);

  /// Screen reader: the player took what they said.
  ///
  /// In en, this message translates to:
  /// **'Made it'**
  String get seatMade;

  /// Screen reader: the player did not take what they said.
  ///
  /// In en, this message translates to:
  /// **'Missed'**
  String get seatMissed;

  /// First line of the Caller's badge.
  ///
  /// In en, this message translates to:
  /// **'Call {call}'**
  String seatCaller(String call);

  /// First line of a seat badge: estimated the same as the Caller.
  ///
  /// In en, this message translates to:
  /// **'With {count}'**
  String seatWith(int count);

  /// First line of a seat badge: their estimate.
  ///
  /// In en, this message translates to:
  /// **'Said {count}'**
  String seatSaid(int count);

  /// In the middle of the table between two rounds.
  ///
  /// In en, this message translates to:
  /// **'Round {number} is over'**
  String roundOver(int number);

  /// The Caller's round in one sentence.
  ///
  /// In en, this message translates to:
  /// **'You called {call} and made it'**
  String estimationYouMade(String call);

  /// The Caller's round in one sentence.
  ///
  /// In en, this message translates to:
  /// **'You called {call} and missed'**
  String estimationYouMissed(String call);

  /// The Caller's round in one sentence.
  ///
  /// In en, this message translates to:
  /// **'{name} called {call} and made it'**
  String estimationMade(String name, String call);

  /// The Caller's round in one sentence.
  ///
  /// In en, this message translates to:
  /// **'{name} called {call} and missed'**
  String estimationMissed(String name, String call);

  /// Over a seat's number of tricks bid, in play (LAM-93).
  ///
  /// In en, this message translates to:
  /// **'Bid'**
  String get seatCountBid;

  /// Over a seat's number of tricks won so far, in play.
  ///
  /// In en, this message translates to:
  /// **'Won'**
  String get seatCountWon;

  /// Over the caller's number of tricks, in play.
  ///
  /// In en, this message translates to:
  /// **'Call'**
  String get seatCountCall;

  /// Tarneeb: over the buyer's number of tricks, in play.
  ///
  /// In en, this message translates to:
  /// **'Bought'**
  String get seatCountBuyer;

  /// A seat's bid and tricks won, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'{name}: bid {bid}, won {won}'**
  String seatCountLabel(String name, String bid, int won);

  /// A seat's tricks won when it bid nothing, for a screen reader.
  ///
  /// In en, this message translates to:
  /// **'{name}: won {won}'**
  String seatCountWonLabel(String name, int won);

  /// Name of the Trix game.
  ///
  /// In en, this message translates to:
  /// **'Trix'**
  String get gameTrix;

  /// One line about Trix.
  ///
  /// In en, this message translates to:
  /// **'Four kingdoms: every player is king once.'**
  String get gameTrixHint;

  /// Short line on the Trix card.
  ///
  /// In en, this message translates to:
  /// **'The king, the queens and the layout'**
  String get homeTrixHint;

  /// Trix game: the K♥ costs its taker 75.
  ///
  /// In en, this message translates to:
  /// **'King of Hearts'**
  String get trixKing;

  /// Trix game: each queen costs its taker 25.
  ///
  /// In en, this message translates to:
  /// **'Queens'**
  String get trixQueens;

  /// Trix game: each diamond costs its taker 10.
  ///
  /// In en, this message translates to:
  /// **'Diamonds'**
  String get trixDiamonds;

  /// Trix game: each trick costs its taker 15.
  ///
  /// In en, this message translates to:
  /// **'Tricks'**
  String get trixTricks;

  /// Trix game: cards go into rows from the Jacks; first out scores most.
  ///
  /// In en, this message translates to:
  /// **'Trix'**
  String get trixTrix;

  /// Trix Complex's game: the K♥, queens, diamonds and tricks together.
  ///
  /// In en, this message translates to:
  /// **'Complex'**
  String get trixComplex;

  /// What the King of Hearts costs.
  ///
  /// In en, this message translates to:
  /// **'−75 for the K♥'**
  String get trixKingHint;

  /// What each queen costs.
  ///
  /// In en, this message translates to:
  /// **'−25 a queen'**
  String get trixQueensHint;

  /// What each diamond costs.
  ///
  /// In en, this message translates to:
  /// **'−10 a diamond'**
  String get trixDiamondsHint;

  /// What each trick costs.
  ///
  /// In en, this message translates to:
  /// **'−15 a trick'**
  String get trixTricksHint;

  /// What Trix pays.
  ///
  /// In en, this message translates to:
  /// **'+200 to +50, first out first'**
  String get trixTrixHint;

  /// What Complex is.
  ///
  /// In en, this message translates to:
  /// **'All four at once'**
  String get trixComplexHint;

  /// Title of the king's panel.
  ///
  /// In en, this message translates to:
  /// **'Choose the game'**
  String get trixChooseTitle;

  /// Hint of the king's panel.
  ///
  /// In en, this message translates to:
  /// **'Kingdom {kingdom} of 4'**
  String trixChooseHint(int kingdom);

  /// On a game of the kingdom already played.
  ///
  /// In en, this message translates to:
  /// **'Played'**
  String get trixPlayedGame;

  /// Title of the doubling panel.
  ///
  /// In en, this message translates to:
  /// **'Double?'**
  String get trixDoubleTitle;

  /// Hint of the doubling panel.
  ///
  /// In en, this message translates to:
  /// **'Whoever takes it loses double'**
  String get trixDoubleHint;

  /// Button that doubles the chosen cards.
  ///
  /// In en, this message translates to:
  /// **'Double'**
  String get trixDoubleButton;

  /// Button that doubles nothing.
  ///
  /// In en, this message translates to:
  /// **'No double'**
  String get trixNoDouble;

  /// Trix layout: the player has nothing to play.
  ///
  /// In en, this message translates to:
  /// **'No card fits'**
  String get trixPassTitle;

  /// Button to pass in the layout.
  ///
  /// In en, this message translates to:
  /// **'Pass'**
  String get trixPass;

  /// On the picture of the king of the kingdom.
  ///
  /// In en, this message translates to:
  /// **'King'**
  String get trixKingTag;

  /// Middle of the felt while the king chooses.
  ///
  /// In en, this message translates to:
  /// **'{name} is choosing'**
  String trixChoosing(String name);

  /// Whose kingdom it is.
  ///
  /// In en, this message translates to:
  /// **'{name}\'s kingdom'**
  String trixKingdomOf(String name);

  /// The player's own kingdom.
  ///
  /// In en, this message translates to:
  /// **'Your kingdom'**
  String get trixYourKingdom;

  /// Badge and label of a doubled card.
  ///
  /// In en, this message translates to:
  /// **'Doubled'**
  String get trixDoubled;

  /// Middle of the felt while players double.
  ///
  /// In en, this message translates to:
  /// **'Doubling'**
  String get trixDoubling;

  /// A player who finished in Trix, and their place.
  ///
  /// In en, this message translates to:
  /// **'Out {place}'**
  String trixOut(int place);

  /// Header: the round of the match.
  ///
  /// In en, this message translates to:
  /// **'Round {round} of {total}'**
  String trixRoundOf(int round, int total);

  /// Score strip column: the game of the round.
  ///
  /// In en, this message translates to:
  /// **'Game'**
  String get trixGameColumn;

  /// How the last round went for the player.
  ///
  /// In en, this message translates to:
  /// **'{game}: you {points}'**
  String trixOutcome(String game, String points);

  /// Rules: play Trix Complex.
  ///
  /// In en, this message translates to:
  /// **'Trix Complex'**
  String get rulesTrixComplex;

  /// Rules: what Trix Complex is.
  ///
  /// In en, this message translates to:
  /// **'Each kingdom is Complex, then Trix: 8 rounds'**
  String get rulesTrixComplexOn;

  /// Rules: solo Trix.
  ///
  /// In en, this message translates to:
  /// **'Five games in each kingdom: 20 rounds'**
  String get rulesTrixComplexOff;

  /// Rules: whether doubling is played.
  ///
  /// In en, this message translates to:
  /// **'Doubling the K♥ and the queens'**
  String get rulesTrixDoubling;

  /// Rules summary of Trix Complex.
  ///
  /// In en, this message translates to:
  /// **'Complex · 8 rounds'**
  String get rulesSummaryComplex;

  /// Rules summary of solo Trix.
  ///
  /// In en, this message translates to:
  /// **'Solo · 20 rounds'**
  String get rulesSummarySolo;

  /// Rules summary: doubling is played.
  ///
  /// In en, this message translates to:
  /// **'doubling'**
  String get rulesSummaryDoubling;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['ar', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ar':
      return AppLocalizationsAr();
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
