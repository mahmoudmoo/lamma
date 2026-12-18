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
  String get navHome => 'الرئيسية';

  @override
  String get navFriends => 'الأصحاب';

  @override
  String get navProfile => 'حسابي';

  @override
  String get homeGreeting => 'أهلاً';

  @override
  String get homeHeroTitle => 'يلا نلعب استيميشن';

  @override
  String get homeHeroBody => 'افتح أوضة واعزم صحابك — والكراسي الفاضية يقعد عليها بوت.';

  @override
  String get homeNewRoom => 'أوضة جديدة';

  @override
  String get homeJoinWithCode => 'ادخل بكود';

  @override
  String get homeInvites => 'عزومات';

  @override
  String get homeNoInvites => 'مفيش عزومات دلوقتي. لما حد من صحابك يعزمك على أوضة هتظهر هنا.';

  @override
  String get homeFriendsOnline => 'صحابك أونلاين';

  @override
  String get homeSeeAll => 'الكل';

  @override
  String get homeNoFriendsOnline => 'مفيش حد من صحابك أونلاين دلوقتي.';

  @override
  String get homeAddFriend => 'ضيف';

  @override
  String get homeBusyLegend => 'النقطة الصفرا = بيلعب دلوقتي';

  @override
  String get friendsTabFriends => 'صحابي';

  @override
  String get friendsTabRequests => 'الطلبات';

  @override
  String get friendsTabSearch => 'دوّر';

  @override
  String get presenceOnline => 'أونلاين';

  @override
  String get presenceInRoom => 'في أوضة';

  @override
  String get presenceInMatch => 'بيلعب ماتش';

  @override
  String get presenceOffline => 'مش أونلاين';

  @override
  String get friendsEmpty => 'لسه مفيش أصحاب. دوّر على صحابك باسم المستخدم وضيفهم.';

  @override
  String get friendsFindAction => 'دوّر على صحابك';

  @override
  String get friendsRemove => 'شيل من الأصحاب';

  @override
  String get friendsRemoveConfirm => 'شيل';

  @override
  String get actionCancel => 'إلغاء';

  @override
  String get actionRetry => 'جرّب تاني';

  @override
  String get friendsRemoveBody => 'مش هتشوفوا بعض أونلاين، وتقدروا تضيفوا بعض تاني بعدين.';

  @override
  String get requestsIncoming => 'طلبات جاتلك';

  @override
  String get requestsOutgoing => 'طلبات بعتها';

  @override
  String get requestsEmpty => 'مفيش طلبات صداقة دلوقتي.';

  @override
  String get requestAccept => 'قبول';

  @override
  String get requestCancel => 'إلغاء الطلب';

  @override
  String get searchLabel => 'دوّر باسم المستخدم';

  @override
  String get searchHint => 'اكتب حرفين على الأقل من اسم المستخدم.';

  @override
  String get searchInvalid => 'اسم المستخدم فيه حروف إنجليزي وأرقام و _ و . بس';

  @override
  String get relationAdd => 'إضافة';

  @override
  String get relationRequested => 'اتبعت الطلب';

  @override
  String get relationFriends => 'صاحبك';

  @override
  String get friendsErrorRateLimited => 'دوّرت كتير. استنى شوية وجرّب تاني.';

  @override
  String friendsRemoveTitle(String name) {
    return 'تشيل $name من صحابك؟';
  }

  @override
  String friendsMoreFor(String name) {
    return 'خيارات $name';
  }

  @override
  String requestDecline(String name) {
    return 'رفض طلب $name';
  }

  @override
  String friendsRequestSent(String name) {
    return 'اتبعت طلب لـ $name';
  }

  @override
  String friendsNowFriends(String name) {
    return 'إنت و$name بقيتوا صحاب';
  }

  @override
  String searchResults(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count نتيجة',
      few: '$count نتايج',
      two: 'نتيجتين',
      one: 'نتيجة واحدة',
      zero: 'مفيش حد اسمه بيبدأ كده',
    );
    return '$_temp0';
  }

  @override
  String requestsBadge(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count طلب صداقة',
      few: '$count طلبات صداقة',
      two: 'طلبين صداقة',
      one: 'طلب صداقة واحد',
    );
    return '$_temp0';
  }

  @override
  String get actionSave => 'احفظ';

  @override
  String profileUsername(String username) {
    return '@$username';
  }

  @override
  String get profileChangePhoto => 'غيّر الصورة';

  @override
  String get profilePhotoCamera => 'صوّر دلوقتي';

  @override
  String get profilePhotoGallery => 'اختار من صورك';

  @override
  String get profilePhotoRemove => 'شيل الصورة';

  @override
  String get profilePhotoPreviewTitle => 'صورتك الجديدة';

  @override
  String get profilePhotoPreviewNote => 'صحابك هيشوفوا المربع اللي في النص.';

  @override
  String get profilePhotoUse => 'استخدم الصورة دي';

  @override
  String profilePhotoUploading(int percent) {
    return 'بيترفع $percent٪';
  }

  @override
  String get profilePhotoTooLarge => 'الصورة دي أكبر من 2 ميجا. اختار واحدة أصغر.';

  @override
  String get profilePhotoUnsupported =>
      'الملف ده مش صورة ينفع نستخدمها. اختار JPEG أو PNG أو WebP أو GIF.';

  @override
  String get profilePhotoRateLimited => 'غيّرت صورتك كتير. جرّب تاني كمان دقيقة.';

  @override
  String get profilePhotoUpdated => 'الصورة اتغيّرت';

  @override
  String get profilePhotoRemoved => 'الصورة اتشالت';

  @override
  String get profileEditName => 'تعديل الاسم';

  @override
  String get profileNameSaved => 'الاسم اتحفظ';

  @override
  String get profileUsernameRow => 'اسم المستخدم';

  @override
  String get profileUsernameChange => 'غيّر';

  @override
  String get profileUsernameTitle => 'غيّر اسم المستخدم';

  @override
  String get profileUsernameNote => 'تقدر تغيّره مرة كل 30 يوم.';

  @override
  String get profileUsernameSaved => 'اسم المستخدم اتغيّر';

  @override
  String get profileLanguage => 'اللغة';

  @override
  String get profileLanguageValue => 'العربية · English';

  @override
  String lobbyTitle(String name) {
    return 'أوضة $name';
  }

  @override
  String lobbySeated(int count) {
    return '$count من 4 قاعدين';
  }

  @override
  String get lobbyCode => 'الكود';

  @override
  String get lobbyCopyCode => 'انسخ الكود';

  @override
  String get lobbyCodeCopied => 'الكود اتنسخ';

  @override
  String get lobbyReady => 'جاهز';

  @override
  String get lobbyNotReady => 'لسه مش جاهز';

  @override
  String get lobbyHost => 'المضيف';

  @override
  String get lobbyYou => 'إنت';

  @override
  String get lobbyBotEasy => 'بوت سهل';

  @override
  String get lobbyBotNormal => 'بوت';

  @override
  String get lobbyBotHard => 'بوت صعب';

  @override
  String get lobbyEmptySeat => 'كرسي فاضي';

  @override
  String get lobbyAddBot => 'حط بوت';

  @override
  String get lobbyAddEasyBot => 'حط بوت سهل';

  @override
  String get lobbySitHere => 'اقعد هنا';

  @override
  String get lobbyRemoveBot => 'شيل البوت';

  @override
  String lobbyKick(String name) {
    return 'طلّع $name من الأوضة';
  }

  @override
  String get lobbyInviteFriends => 'اعزم صحابك';

  @override
  String get lobbyVoiceNote =>
      'الفويس هيتفتح لوحده أول ما اللعب يبدأ، وتقدر تقفل المايك أو صوت الكول في أي وقت.';

  @override
  String lobbyWaitingFor(String names) {
    return 'مستنيين $names يبقوا جاهزين';
  }

  @override
  String get lobbyEmptyGetBots => 'الكراسي الفاضية هيقعد عليها بوت';

  @override
  String get lobbyAllReady => 'الكل جاهز';

  @override
  String lobbyWaitingForHost(String name) {
    return 'مستنيين $name يبدأ';
  }

  @override
  String get lobbyPressReady => 'دوس جاهز لما تبقى مستعد';

  @override
  String get lobbyStart => 'ابدأ اللعب';

  @override
  String get lobbyImReady => 'أنا جاهز';

  @override
  String get lobbyCancelReady => 'مش جاهز لسه';

  @override
  String get lobbyLeave => 'اخرج من الأوضة';

  @override
  String get lobbyLeaveTitle => 'تخرج من الأوضة؟';

  @override
  String get lobbyLeaveBody => 'كرسيك هيفضى لحد تاني.';

  @override
  String get lobbyLeaveHostBody => 'إنت المضيف. حد تاني هيبقى المضيف، ولو مفيش حد الأوضة هتتقفل.';

  @override
  String get lobbyLeaveConfirm => 'اخرج';

  @override
  String get lobbyKicked => 'المضيف طلّعك من الأوضة.';

  @override
  String get lobbyClosed => 'الأوضة اتقفلت.';

  @override
  String get lobbyReplaced => 'بوت قعد مكانك علشان ماكنتش جاهز في الوقت.';

  @override
  String get lobbyNowHost => 'إنت بقيت المضيف.';

  @override
  String get lobbyReconnecting => 'بنرجّع الاتصال…';

  @override
  String get lobbyLoadFailed => 'مش قادر أفتح الأوضة دي.';

  @override
  String get lobbyBackHome => 'ارجع للرئيسية';

  @override
  String get lobbyMatchStarting => 'اللعب بيبدأ…';

  @override
  String get inviteSheetEmpty => 'ضيف صحاب الأول، وبعدين اعزمهم هنا.';

  @override
  String inviteSheetSend(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اعزم $count صحاب',
      one: 'اعزم صاحب واحد',
    );
    return '$_temp0';
  }

  @override
  String get inviteSheetInRoom => 'في الأوضة دي';

  @override
  String get inviteSheetLimit => 'تقدر تعزم لحد 10 مرة واحدة.';

  @override
  String invitesSent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'اتبعت $count عزومات',
      one: 'العزومة اتبعتت',
    );
    return '$_temp0';
  }

  @override
  String homeInviteFrom(String name) {
    return '$name عازمك على أوضة';
  }

  @override
  String get homeInviteAccept => 'ادخل';

  @override
  String get homeInviteDecline => 'لأ شكراً';

  @override
  String get inviteLater => 'بعدين';

  @override
  String get joinCodeTitle => 'ادخل بكود';

  @override
  String get joinCodeHint => '6 حروف وأرقام';

  @override
  String get joinCodeInvalid => 'كود الأوضة 6 حروف وأرقام.';

  @override
  String get roomErrorNotFound => 'مفيش أوضة بالكود ده.';

  @override
  String get roomErrorFull => 'الأوضة دي كاملة.';

  @override
  String get roomErrorStarted => 'اللعب في الأوضة دي بدأ خلاص.';

  @override
  String get roomErrorAlreadyIn => 'إنت قاعد في أوضة تانية.';

  @override
  String get roomLeaveOther => 'اخرج منها وكمّل';

  @override
  String get roomErrorSeatTaken => 'حد لسه قاعد على الكرسي ده.';

  @override
  String get roomErrorNotReady => 'لازم الكل يبقى جاهز الأول.';

  @override
  String get roomErrorNotFriends => 'تقدر تعزم صحابك بس.';

  @override
  String get roomErrorNotHost => 'المضيف بس اللي يقدر يعمل كده.';

  @override
  String get roomErrorInviteGone => 'العزومة دي مبقتش متاحة.';
}
