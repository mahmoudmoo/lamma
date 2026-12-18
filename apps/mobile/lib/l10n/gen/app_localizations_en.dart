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
}
