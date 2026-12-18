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

  /// Who is signed in, on the profile screen.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String profileSignedInAs(String name);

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
