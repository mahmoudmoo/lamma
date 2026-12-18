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
  /// **'Estimation with your friends — voice, chat and stickers,\nand the cards are dealt fairly'**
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

  /// Title of a room lobby.
  ///
  /// In en, this message translates to:
  /// **'Room {id}'**
  String screenRoom(String id);

  /// Title of a match table.
  ///
  /// In en, this message translates to:
  /// **'Match {id}'**
  String screenMatch(String id);

  /// Google button on the sign-in screen (disabled until LAM-48).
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

  /// Title of the green card on Home.
  ///
  /// In en, this message translates to:
  /// **'Let\'s play Estimation'**
  String get homeHeroTitle;

  /// Body of the green card on Home.
  ///
  /// In en, this message translates to:
  /// **'Open a room and invite your friends — empty seats get a bot.'**
  String get homeHeroBody;

  /// Button that creates a room (enabled by LAM-60).
  ///
  /// In en, this message translates to:
  /// **'New room'**
  String get homeNewRoom;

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
