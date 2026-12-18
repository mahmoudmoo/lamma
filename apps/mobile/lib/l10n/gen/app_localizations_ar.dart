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

  @override
  String get authContinueWithGoogle => 'المتابعة بحساب جوجل';

  @override
  String get authOr => 'أو';

  @override
  String get authEmailLabel => 'الإيميل';

  @override
  String get authEmailHint => 'name@example.com';

  @override
  String get authPasswordLabel => 'كلمة السر';

  @override
  String get authPasswordHint => '٨ حروف على الأقل';

  @override
  String get authShowPassword => 'اظهر كلمة السر';

  @override
  String get authHidePassword => 'اخفي كلمة السر';

  @override
  String get authSignInAction => 'دخول';

  @override
  String get authSignUpAction => 'اعمل الحساب';

  @override
  String get authNoAccount => 'معندكش حساب؟ ';

  @override
  String get authCreateAccountLink => 'اعمل حساب جديد';

  @override
  String get authHaveAccount => 'عندك حساب؟ ';

  @override
  String get authSignInLink => 'سجّل دخول';

  @override
  String get authEmailInvalid => 'اكتب إيميل صح';

  @override
  String get authPasswordTooShort => 'لازم ٨ حروف على الأقل';

  @override
  String get authPasswordTooLong => '٧٢ حرف على الأكتر';

  @override
  String get authErrorInvalidCredentials => 'الإيميل أو كلمة السر غلط';

  @override
  String get authErrorEmailTaken => 'فيه حساب بنفس الإيميل ده';

  @override
  String get authErrorRateLimited => 'محاولات كتير. جرّب كمان دقيقة.';

  @override
  String get errorNetwork => 'مش قادر أوصل للسيرفر. اتأكد من النت وجرّب تاني.';

  @override
  String get errorGeneric => 'حصلت مشكلة. جرّب تاني.';

  @override
  String get onboardingStep => 'خطوة ٢ من ٣';

  @override
  String get onboardingTitle => 'اختار اسمك في لمّة';

  @override
  String get onboardingSubtitle => 'صحابك هيدوّروا عليك بالاسم ده علشان يضيفوك ويعزموك على الأوضة.';

  @override
  String get usernameLabel => 'اسم المستخدم';

  @override
  String get usernameChecking => 'بنتأكد…';

  @override
  String get usernameAvailable => 'الاسم متاح';

  @override
  String get usernameTaken => 'الاسم ده واخده حد';

  @override
  String get usernameReserved => 'الاسم ده محجوز';

  @override
  String get usernameInvalid => 'استخدم من ٣ لـ ٢٠ حرف إنجليزي أو رقم أو _ أو .';

  @override
  String get usernameCheckFailed => 'معرفناش نتأكد من الاسم. جرّب تاني.';

  @override
  String get usernameCooldown => 'غيّرت اسم المستخدم من فترة قريبة. تقدر تغيّره تاني بعدين.';

  @override
  String get usernameSuggestions => 'اقتراحات:';

  @override
  String get displayNameLabel => 'الاسم اللي يظهر على الترابيزة';

  @override
  String get displayNameRequired => 'اكتب اسم';

  @override
  String get usernameRules =>
      'من ٣ لـ ٢٠ حرف: حروف إنجليزي صغيرة وأرقام و _ و . — وتقدر تغيّره مرة كل ٣٠ يوم.';

  @override
  String get onboardingContinue => 'كمّل';

  @override
  String get profileSignOut => 'تسجيل الخروج';

  @override
  String profileSignedInAs(String name) {
    return 'داخل باسم $name';
  }

  @override
  String get authGoogleNotConfigured =>
      'الدخول بجوجل لسه مش متفعّل في النسخة دي. ادخل بالإيميل دلوقتي.';

  @override
  String get authErrorGoogleFailed => 'الدخول بجوجل ما نجحش. جرّب تاني.';

  @override
  String get authErrorGoogleEmailUnverified =>
      'إيميل حساب جوجل بتاعك لسه مش متأكد. أكّده من جوجل وجرّب تاني.';

  @override
  String get authErrorGoogleDisabled => 'الدخول بجوجل مش متاح دلوقتي. ادخل بالإيميل وكلمة السر.';

  @override
  String get authErrorGoogleConflict => 'الإيميل ده مربوط بحساب جوجل تاني. ادخل بيه أو بكلمة السر.';

  @override
  String get authErrorGoogleMisconfigured =>
      'جوجل مش قابل الدخول من النسخة دي من التطبيق. ادخل بالإيميل وكلمة السر دلوقتي.';

  @override
  String get authErrorGoogleInterrupted => 'الدخول بجوجل اتقطع. جرّب تاني.';
}
