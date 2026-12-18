// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Arabic (`ar`).
class AppLocalizationsAr extends AppLocalizations {
  AppLocalizationsAr([String locale = 'ar']) : super(locale);

  @override
  String get appTitle => 'لمّة';

  @override
  String get brandWordmark => 'لمّة';

  @override
  String get appTagline => 'استيميشن مع صحابك — صوت وشات وستيكرز\nوالورق بيتوزّع بالعدل';

  @override
  String get loadingLabel => 'جاري التحميل';

  @override
  String get switchLanguage => 'English';

  @override
  String get switchLanguageHint => 'غيّر لغة التطبيق للإنجليزي';

  @override
  String get comingSoon => 'الشاشة دي جاية قريب.';

  @override
  String get screenSignIn => 'تسجيل الدخول';

  @override
  String get screenOnboarding => 'اختار اسم المستخدم';

  @override
  String get screenHome => 'الرئيسية';

  @override
  String get screenFriends => 'الأصحاب';

  @override
  String get screenProfile => 'البروفايل';

  @override
  String screenRoom(String id) {
    return 'أوضة $id';
  }

  @override
  String screenMatch(String id) {
    return 'ماتش $id';
  }
}
