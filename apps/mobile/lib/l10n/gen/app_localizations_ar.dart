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
  String get appTagline => 'استيميشن وطرنيب مع صحابك — صوت وشات وستيكرز\nوالورق بيتوزّع بالعدل';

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
  String get errorAppUpdateRequired =>
      'النسخة اللي عندك من لمّة مفيهاش اللعبة دي. حدّث التطبيق وجرّب تاني.';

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
  String get homePickGame => 'هتلعب إيه؟';

  @override
  String get homePlay => 'العب';

  @override
  String homePlayGame(String game, String hint) {
    return 'العب $game. $hint';
  }

  @override
  String get homeEstimationHint => 'كل واحد لنفسه';

  @override
  String get homeTarneebHint => 'إنت وشريكك';

  @override
  String get homeEstimationCoin => '5؟';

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
  String get roomErrorInGame => 'إنت لسه في جيم شغال.';

  @override
  String get roomBackToGame => 'ارجع للجيم بتاعي';

  @override
  String get homeBackGame => 'الجيم بتاعك لسه شغال';

  @override
  String homeBackRoom(String code) {
    return 'إنت لسه في أوضة $code';
  }

  @override
  String get homeBackAction => 'ارجعله';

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

  @override
  String tableRound(int current, int total) {
    return 'دور $current من $total';
  }

  @override
  String tableRoundShort(int current, int total) {
    return 'دور $current/$total';
  }

  @override
  String get tableCalling => 'لسه بنقول الكول';

  @override
  String tableTrump(String suit) {
    return 'الطرنيب $suit';
  }

  @override
  String get tableSans => 'صن';

  @override
  String tableOver(String count) {
    return 'أوفر $count';
  }

  @override
  String tableUnder(String count) {
    return 'أندر $count';
  }

  @override
  String get tableExact => '١٣ بالظبط';

  @override
  String get tableLeave => 'اخرج من الماتش';

  @override
  String get tablePassed => 'باس';

  @override
  String get tableDashCall => 'داش كول';

  @override
  String get tableDashQuestion => 'داش كول؟';

  @override
  String get tableDashQuestionHint => 'تتعهد إنك ما تاخدش ولا لمّة الجولة دي';

  @override
  String get tableNoDashCall => 'لأ';

  @override
  String tableBadgeCaller(String call, int won) {
    return 'كول $call · أخد $won';
  }

  @override
  String tableBadgeWith(int count, int won) {
    return 'ويذ $count · أخد $won';
  }

  @override
  String tableBadgeSaid(int count, int won) {
    return 'قال $count · أخد $won';
  }

  @override
  String tableBadgeDash(int won) {
    return 'داش · $won';
  }

  @override
  String tableBadgeDashCall(int won) {
    return 'داش كول · $won';
  }

  @override
  String get tableBadgeWaiting => '…';

  @override
  String get tableAuto => 'أوتو';

  @override
  String tableBotName(int number) {
    return 'بوت $number';
  }

  @override
  String get tablePlayer => 'لاعب';

  @override
  String get tableYou => 'إنت';

  @override
  String get tableHighestCall => 'أعلى كول لحد دلوقتي';

  @override
  String get tableNoCallYet => 'لسه محدش قال كول';

  @override
  String tableYourTurn(String time) {
    return 'دورك · فاضل $time';
  }

  @override
  String tableYourTurnFollow(String suit, String time) {
    return 'دورك — لازم تنزل $suit · $time';
  }

  @override
  String tableTheirTurn(String name, String time) {
    return 'دور $name · $time';
  }

  @override
  String get tableCallTitle => 'قول الكول بتاعك';

  @override
  String tableMustBeat(String call) {
    return 'لازم تعدّي $call';
  }

  @override
  String tableNoHigherCall(String call) {
    return 'محدش يقدر يقول كول أعلى من $call، فمفيش كول ليك في الجولة دي.';
  }

  @override
  String tableMinCall(int count) {
    return 'أقل حاجة $count';
  }

  @override
  String get tableTricks => 'لمّات';

  @override
  String get tableFewer => 'أقل';

  @override
  String get tableMore => 'أكتر';

  @override
  String tableCallButton(String call) {
    return 'كول $call';
  }

  @override
  String get tableEstimateTitle => 'قدّر لمّاتك';

  @override
  String tableEstimateHint(String name, String call) {
    return '$name قال كول $call';
  }

  @override
  String get tableWith => 'ويذ';

  @override
  String get tableDash => 'داش';

  @override
  String get tableRiskRule => 'آخر تقدير مينفعش يخلّي المجموع ١٣ بالظبط.';

  @override
  String get tableMoveRefused => 'الحركة دي ماتمّتش. جرّب تاني.';

  @override
  String get tableRedeal => 'كله قال باس. هنوزّع تاني.';

  @override
  String get tableRoundResult => 'نتيجة الدور';

  @override
  String get tableDealVerified => 'التوزيع اتأكد إنه سليم';

  @override
  String get tableDealVerifiedBody => 'ترتيب الورق اتقفل بعلامة قبل الكول، واتكشف دلوقتي وطابق.';

  @override
  String get tableDealFailed => 'التوزيع ده مطابقش العلامة بتاعته';

  @override
  String get tableDealDetails => 'التفاصيل';

  @override
  String get tableDealCode => 'العلامة اللي اتبعتت قبل الكول';

  @override
  String get tableDealSalt => 'السر اللي اتكشف بعد الدور';

  @override
  String tableNextRound(int seconds) {
    return 'الدور الجاي · بيبدأ بعد $seconds';
  }

  @override
  String get tableScoreboardEmpty => 'لسه مفيش دور خلص.';

  @override
  String get tableTotal => 'المجموع';

  @override
  String get tableRoundColumn => 'الدور';

  @override
  String get tableLeaveTitle => 'تسيب الماتش؟';

  @override
  String get tableLeaveBody => 'بوت هيلعب مكانك لحد الآخر.';

  @override
  String get tableLeaveConfirm => 'اخرج';

  @override
  String get tableLoadFailed => 'مقدرناش نفتح الماتش ده.';

  @override
  String tableEstimateButton(int count) {
    return 'قول $count';
  }

  @override
  String get tablePending => 'بنبعت…';

  @override
  String lobbyRematch(String time) {
    return 'ماتش تاني · فاضل $time على جاهز';
  }

  @override
  String resultsOver(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count دور',
      few: '$count أدوار',
      two: 'دورين',
      one: 'دور واحد',
    );
    return 'خلص الماتش · $_temp0';
  }

  @override
  String get resultsYouWon => 'كسبت!';

  @override
  String resultsWon(String names) {
    return 'الفوز لـ $names!';
  }

  @override
  String resultsTie(String names) {
    return 'تعادل على المركز الأول: $names';
  }

  @override
  String resultsAnd(String first, String second) {
    return '$first و$second';
  }

  @override
  String resultsNameTotal(String name, String total) {
    return '$name · $total';
  }

  @override
  String get resultsBestRound => 'أحسن دور ليك';

  @override
  String resultsBestRoundValue(int number, String points) {
    return 'دور $number · $points';
  }

  @override
  String get resultsMadeIt => 'جِبت رقمك';

  @override
  String resultsMadeItValue(int made, int total) {
    return '$made من $total';
  }

  @override
  String get resultsRematch => 'ماتش تاني بنفس الشلة';

  @override
  String get resultsBackToRoom => 'ارجع للأوضة';

  @override
  String get resultsHome => 'الرئيسية';

  @override
  String get profileHistory => 'الماتشات اللي فاتت';

  @override
  String get historyTitle => 'الماتشات اللي فاتت';

  @override
  String get historyEmpty => 'لسه مفيش ماتشات خلصت';

  @override
  String get historyEmptyBody => 'ماتشاتك هتظهر هنا لما تخلص.';

  @override
  String get historyLoadFailed => 'مش قادر أجيب ماتشاتك.';

  @override
  String get historyLoadMore => 'هات أكتر';

  @override
  String historyPlace(int place) {
    return 'المركز $place';
  }

  @override
  String get historyMatchTitle => 'تفاصيل الماتش';

  @override
  String get historyStandings => 'الترتيب النهائي';

  @override
  String get historyUnfinished => 'الماتش ده مكملش لآخره.';

  @override
  String get historyRounds => 'دور بدور';

  @override
  String historyRoundTitle(int number) {
    return 'دور $number';
  }

  @override
  String get historyAllPassed => 'الكل باس';

  @override
  String get historySaid => 'قال';

  @override
  String get historyTook => 'خد';

  @override
  String get historyPoints => 'النقط';

  @override
  String get historyCheckDeal => 'اتأكد من التوزيع';

  @override
  String get historyNotRevealed => 'التوزيع ده متكشفش.';

  @override
  String get chatOpen => 'الشات';

  @override
  String chatUnread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count رسالة جديدة',
      few: '$count رسايل جديدة',
      two: 'رسالتين جداد',
      one: 'رسالة جديدة',
    );
    return '$_temp0';
  }

  @override
  String get chatTitle => 'شات الترابيزة';

  @override
  String get chatEmpty => 'لسه مفيش رسايل. قول أهلاً!';

  @override
  String get chatOlder => 'رسايل أقدم';

  @override
  String get chatHint => 'اكتب رسالة…';

  @override
  String get chatSend => 'ابعت';

  @override
  String get chatQuickHurry => 'يلا بسرعة';

  @override
  String get chatQuickGoodGame => 'لعبة حلوة';

  @override
  String get chatQuickSorry => 'معلش';

  @override
  String get chatQuickNice => 'Nice!';

  @override
  String get chatRateLimited => 'بتبعت بسرعة. استنى ثواني.';

  @override
  String get chatLoadFailed => 'مش قادر أفتح الشات.';

  @override
  String chatMuted(String name) {
    return 'شات $name اتخفى. دوس مطوّل تاني علشان يظهر.';
  }

  @override
  String chatUnmuted(String name) {
    return 'شات $name رجع يظهر.';
  }

  @override
  String get voiceAskTitle => 'تتكلم مع الترابيزة؟';

  @override
  String get voiceAskBody =>
      'لمّة بتستخدم المايك بتاعك علشان مكالمة الترابيزة. تقدر تقفل المايك أو تكتم المكالمة في أي وقت.';

  @override
  String get voiceAskJoin => 'ادخل الصوت';

  @override
  String get voiceAskLater => 'مش دلوقتي';

  @override
  String get voiceMuteMic => 'اقفل المايك بتاعي';

  @override
  String get voiceUnmuteMic => 'افتح المايك بتاعي';

  @override
  String get voiceMuteCall => 'اكتم المكالمة';

  @override
  String get voiceUnmuteCall => 'اسمع المكالمة تاني';

  @override
  String get voiceJoinCall => 'ادخل مكالمة الترابيزة';

  @override
  String get voiceDenied => 'المايك بتاعك مقفول، فالصوت مش شغال. الشات شغال عادي.';

  @override
  String get voiceFailed => 'الصوت مش متاح دلوقتي. الشات شغال عادي.';

  @override
  String get voiceNotSetUp => 'الدردشة الصوتية لسه مش متظبطة على السيرفر. الشات المكتوب شغال.';

  @override
  String get voiceReconnecting => 'بنرجّع الصوت…';

  @override
  String voiceSpeaking(String name) {
    return '$name بيتكلم';
  }

  @override
  String voiceMicOff(String name) {
    return 'المايك بتاع $name مقفول';
  }

  @override
  String voiceNotInCall(String name) {
    return '$name مش في المكالمة';
  }

  @override
  String get voiceNotificationTitle => 'مكالمة لمّة';

  @override
  String get voiceNotificationText => 'إنت في مكالمة الترابيزة.';

  @override
  String get stickersOpen => 'الستيكرات';

  @override
  String get stickersTabPack => 'قفشات لمّة';

  @override
  String get stickersTabMine => 'ستيكراتي';

  @override
  String get stickersTabFriends => 'بتوع الشلة';

  @override
  String get stickersMineEmpty => 'لسه معندكش ستيكرات بتاعتك. ضيف صورة من موبايلك.';

  @override
  String get stickersFriendsEmpty => 'الستيكرات اللي الشلة بيضيفوها بتظهر هنا.';

  @override
  String get stickersAdd => 'اعمل ستيكر من صورة عندك';

  @override
  String get stickersRateLimited => 'ستيكرات كتير ورا بعض. استنى ثواني.';

  @override
  String stickersQuota(int count) {
    return 'عندك $count ستيكر، وده أقصى عدد. امسح واحد علشان تضيف غيره.';
  }

  @override
  String get stickersTooLarge => 'الصورة دي أكبر من 2 ميجا. اختار صورة أصغر.';

  @override
  String get stickersUnsupported => 'استخدم صورة PNG أو WebP أو GIF.';

  @override
  String get stickersLoadFailed => 'مقدرناش نحمّل الستيكرات. جرّب تاني.';

  @override
  String get stickersRetry => 'جرّب تاني';

  @override
  String get stickersDelete => 'امسح';

  @override
  String get stickersDeleteConfirm => 'تمسح الستيكر ده من ستيكراتك؟';

  @override
  String get stickersSave => 'احفظه في ستيكراتي';

  @override
  String get stickersSaved => 'اتحفظ في ستيكراتك.';

  @override
  String get stickerRemoved => 'الستيكر اتمسح';

  @override
  String get stickersCropTitle => 'ظبّط الستيكر جوه المربع';

  @override
  String get stickersCropHint => 'قرّب وحرّك علشان تختار اللي يظهر.';

  @override
  String get stickersCropUse => 'استخدمه';

  @override
  String get stickerCustom => 'ستيكر';

  @override
  String get stickerSahbakBaak => 'صاحبك باعك';

  @override
  String get stickerElTarneebFein => 'الطرنيب فين؟';

  @override
  String get stickerDashYaMoallem => 'داش يا معلم';

  @override
  String get stickerEhElLeabDah => 'إيه اللعب ده';

  @override
  String get stickerWith => 'ويذ!';

  @override
  String get stickerOverWalaUnder => 'أوفر ولا أندر؟';

  @override
  String get stickerMestanniEh => 'مستني إيه؟';

  @override
  String get stickerKhallikGamed => 'خلّيك جامد';

  @override
  String get stickerYallaBesoraa => 'يلا بسرعة';

  @override
  String get stickerLaabaHelwa => 'لعبة حلوة';

  @override
  String get stickerMaalesh => 'معلش';

  @override
  String get stickerKasbaneen => 'كسبانين';

  @override
  String get stickerHazzWehesh => 'حظ وحش';

  @override
  String get stickerAkhadtaha => 'أخدتها!';

  @override
  String get stickerSabrakAlayya => 'صبرك عليا';

  @override
  String get stickerElKotsheena => 'الكتشينة';

  @override
  String stickerSentBy(String name) {
    return '$name بعت ستيكر';
  }

  @override
  String get rulesTitle => 'قوانين اللعب';

  @override
  String get rulesStandard => 'القوانين الأساسية';

  @override
  String get rulesHouse => 'قوانين الشلة';

  @override
  String rulesSummaryRounds(int count) {
    return '$count دور';
  }

  @override
  String rulesSummaryMinCall(int count) {
    return 'أقل كول $count';
  }

  @override
  String get rulesSummaryDashOn => 'داش كول ✓';

  @override
  String get rulesSummaryDashOff => 'داش كول ✗';

  @override
  String get rulesSectionMatch => 'الماتش';

  @override
  String get rulesSectionCall => 'الكول';

  @override
  String get rulesSectionEstimation => 'التقدير';

  @override
  String get rulesSectionScoring => 'الحساب';

  @override
  String get rulesRounds => 'عدد الأدوار';

  @override
  String get rulesTurnTimer => 'وقت الدور';

  @override
  String rulesSeconds(int count) {
    return '$count ث';
  }

  @override
  String get rulesMinCall => 'أقل كول';

  @override
  String get rulesDashCall => 'مسموح بالداش كول';

  @override
  String get rulesMaxDash => 'أقصى داش كول في الدور';

  @override
  String get rulesAllPass => 'لو الكل باس';

  @override
  String get rulesAllPassRedeal => 'يتوزع تاني';

  @override
  String get rulesAllPassDealer => 'الموزع لازم يكول';

  @override
  String get rulesRiskRule => 'قاعدة الريسك: التقديرات ماتكملش 13';

  @override
  String get rulesExactBase => 'جاب اللي قاله بالظبط';

  @override
  String get rulesCallerBonus => 'زيادة الكولر';

  @override
  String get rulesWithBonus => 'زيادة الويذ';

  @override
  String get rulesDashMadeUnder => 'داش نجح أندر';

  @override
  String get rulesDashMadeOver => 'داش نجح أوفر';

  @override
  String get rulesDashMissedUnder => 'داش وقع أندر';

  @override
  String get rulesDashMissedOver => 'داش وقع أوفر';

  @override
  String get rulesDashCallPoints => 'الداش كول';

  @override
  String get rulesOnlyWinner => 'واحد بس جاب';

  @override
  String get rulesOnlyLoser => 'واحد بس وقع';

  @override
  String get rulesBigCallFrom => 'الكول الكبير من (لمّات)';

  @override
  String get rulesBigCallTimes => 'مضاعف الكول الكبير';

  @override
  String rulesIncrease(String label) {
    return 'زوّد: $label';
  }

  @override
  String rulesDecrease(String label) {
    return 'قلّل: $label';
  }

  @override
  String get rulesReset => 'رجّع القوانين الأساسية';

  @override
  String get rulesSaveDefault => 'احفظها كقوانيني';

  @override
  String get rulesSave => 'احفظ القوانين';

  @override
  String get rulesSaved => 'القوانين اتحفظت.';

  @override
  String get rulesHostOnly => 'صاحب الأوضة بس اللي بيغيّر القوانين.';

  @override
  String get rulesClearsReady => 'الحفظ بيخلّي الكل يستعد من الأول.';

  @override
  String get rulesLoadFailed => 'مقدرناش نحمّل القوانين. جرّب تاني.';

  @override
  String get rulesRetry => 'جرّب تاني';

  @override
  String get rulesLink => 'القوانين';

  @override
  String get rulesUnknown => 'مش قادرين نعرض قوانين الماتش ده.';

  @override
  String get profileHouseRules => 'قوانين شلتي';

  @override
  String get profileHouseRulesHint => 'الأوض اللي بتفتحها بتبدأ بيها.';

  @override
  String get installTitle => 'نزّل لمّة على موبايلك الأندرويد';

  @override
  String get installDownload => 'نزّل ملف الـ APK';

  @override
  String get installAndroidOnly => 'لأندرويد ٦ وأحدث. على الآيفون أو الكمبيوتر، العب من المتصفح.';

  @override
  String get installScan => 'على الكمبيوتر؟ صوّر الكود ده بكاميرا موبايلك علشان ينزل عليه.';

  @override
  String get installStepsTitle => 'إزاي تسطّبه';

  @override
  String installStepNumber(int number) {
    return '$number';
  }

  @override
  String get installStep1 => 'لما ينزل، افتح ملف lamma.apk من الإشعارات أو من فولدر التنزيلات.';

  @override
  String get installStep2 =>
      'لو الأندرويد وقفك، دوس الإعدادات واسمح للمتصفح يسطّب تطبيقات غير معروفة، وارجع.';

  @override
  String get installStep3 => 'دوس تثبيت، وبعدها افتح لمّة وسجّل دخول.';

  @override
  String get installStep4 =>
      'علشان تحدّث، نزّل الملف الجديد وسطّبه بنفس الطريقة. حسابك وصحابك هيفضلوا زي ما هما.';

  @override
  String get installPermissions =>
      'لمّة بيطلب المايك بس علشان المكالمة الصوتية، وبيسيب إشعار طول ما المكالمة شغالة.';

  @override
  String get installPlayWeb => 'العب من المتصفح بدل كده';

  @override
  String installOpenFailed(String url) {
    return 'مقدرناش نفتح التنزيل. انسخ اللينك ده في المتصفح: $url';
  }

  @override
  String get gameEstimation => 'الاستيميشن';

  @override
  String get gameTarneeb => 'الطرنيب';

  @override
  String get gameEstimationHint => 'كل واحد لنفسه: قول لمّاتك وجيبها.';

  @override
  String get gameTarneebHint => 'فريقين: كل اتنين شركا قاعدين قصاد بعض.';

  @override
  String homeInviteFromGame(String name, String game) {
    return '$name عازمك على $game';
  }

  @override
  String get lobbyYourTeam => 'فريقك';

  @override
  String get lobbyOtherTeam => 'الفريق التاني';

  @override
  String get lobbyTeamsHint => 'الشركا قاعدين قصاد بعض. اقعد على كرسي فاضي تاني عشان تغيّر شريكك.';

  @override
  String rulesSummaryTarget(int count) {
    return 'لحد $count';
  }

  @override
  String rulesSummaryMinBid(int count) {
    return 'أقل طلب $count';
  }

  @override
  String get rulesTargetScore => 'النقط اللي تكسّب';

  @override
  String get rulesSectionBidding => 'الطلب';

  @override
  String get rulesMinBid => 'أقل طلب';

  @override
  String get rulesKabootMade => 'طلب ١٣ وجابها: ياخد';

  @override
  String get rulesKabootMissed => 'طلب ١٣ ووقع: يتخصم';

  @override
  String get rulesSectionFixed => 'ثابت';

  @override
  String get rulesTarneebRedeal => 'لو الأربعة قالوا باس الورق يتوزّع تاني';

  @override
  String get rulesTarneebNoSans => 'مفيش سانس: كل طلب بيحدد الطرنيب';

  @override
  String get rulesTarneebFirstLead => 'اللي اشترى يبدأ أول لمّة بأي ورقة';

  @override
  String get tarneebPartner => 'شريكك';

  @override
  String get tarneebBidding => 'وقت الطلب';

  @override
  String get tarneebHighestBid => 'أعلى طلب';

  @override
  String get tarneebNoBidYet => 'لسه محدش طلب';

  @override
  String get tarneebBidTitle => 'طلبك';

  @override
  String tarneebBidButton(String bid) {
    return 'اطلب $bid';
  }

  @override
  String tarneebBuyer(String bid) {
    return 'اشترى $bid';
  }

  @override
  String tarneebTook(int won) {
    return 'خد $won';
  }

  @override
  String tarneebTookOf(int won, int bid) {
    return 'طلب $bid · خد $won';
  }

  @override
  String tarneebYouMade(String bid) {
    return 'إنت طلبت $bid وجبتها';
  }

  @override
  String tarneebYouMissed(String bid) {
    return 'إنت طلبت $bid ووقعت';
  }

  @override
  String tarneebMade(String name, String bid) {
    return '$name طلب $bid وجابها';
  }

  @override
  String tarneebMissed(String name, String bid) {
    return '$name طلب $bid ووقع';
  }

  @override
  String get tarneebDealVerifiedBody => 'ترتيب الورق اتقفل بعلامة قبل الطلب، واتكشف دلوقتي وطابق.';

  @override
  String get tarneebDealCode => 'العلامة اللي اتبعتت قبل الطلب';

  @override
  String get tarneebBidColumn => 'الطلب';

  @override
  String get tarneebYourTeamWon => 'فريقك كسب!';

  @override
  String get tarneebOtherTeamWon => 'الفريق التاني كسب';

  @override
  String get tarneebLastRound => 'آخر دور';

  @override
  String get tarneebBestRound => 'أحسن دور لفريقك';

  @override
  String get tarneebBidsMade => 'طلبات فريقك جابها';

  @override
  String get tarneebNeverBought => 'ماشتريتوش خالص';

  @override
  String get tarneebRematch => 'ماتش تاني بنفس الشركا';

  @override
  String get historyWon => 'كسبت';

  @override
  String get historyLost => 'خسرت';

  @override
  String get lookTitle => 'شكل الترابيزة';

  @override
  String get lookOnlyYou => 'إنت بس اللي بتشوفه، وأصحابك كل واحد وترابيزته.';

  @override
  String walletRating(String rating) {
    return 'الريت: $rating';
  }

  @override
  String walletCoins(int coins) {
    return 'الكوينز: $coins';
  }

  @override
  String lookYourCoins(int coins) {
    return 'الكوينز بتاعتك: $coins. العب واكسب أكتر.';
  }

  @override
  String lookPrice(int price) {
    return '$price كوين';
  }

  @override
  String lookBuyTitle(String name) {
    return 'تشتري $name؟';
  }

  @override
  String lookBuyBody(int price, int coins) {
    return 'تمنها $price كوين، ومعاك $coins.';
  }

  @override
  String get lookBuy => 'اشتري';

  @override
  String lookNeedCoins(int missing) {
    return 'محتاج $missing كوين كمان. لما تطلع كينج تاخد 10، وسب كينج تاخد 2.';
  }

  @override
  String get errorNotEnoughCoins => 'الكوينز اللي معاك مش كفاية.';

  @override
  String get placeKing => 'كينج';

  @override
  String get placeSubKing => 'سب كينج';

  @override
  String get placeSubKoz => 'سب كوز';

  @override
  String get placeKoz => 'كوز';

  @override
  String resultsReward(String place, String rating, String coins) {
    return 'طلعت $place: $rating ريت، و$coins كوين';
  }

  @override
  String get lookClassicFelt => 'جوخ كلاسيك';

  @override
  String get lookCoffeeShop => 'قهوة بلدي';

  @override
  String get lookRamadanNight => 'سهرة رمضان';

  @override
  String get lookKhayameya => 'خيامية';

  @override
  String get lookRoyalPalace => 'قصر ملكي';

  @override
  String get lookNeon => 'نيون';

  @override
  String get lookNileNight => 'ليل النيل';

  @override
  String get lookFootballStadium => 'استاد كورة';

  @override
  String get lookSpace => 'فضاء';

  @override
  String get lookBlueZellige => 'زليج أزرق';

  @override
  String historyWithAgainst(String partner, String others) {
    return 'مع $partner ضد $others';
  }

  @override
  String get scoreStrip => 'السكور';

  @override
  String seatScore(String points) {
    return 'السكور $points';
  }

  @override
  String seatPoints(String points) {
    return '$points في الدور ده';
  }

  @override
  String get seatMade => 'جابها';

  @override
  String get seatMissed => 'وقع';

  @override
  String seatCaller(String call) {
    return 'كول $call';
  }

  @override
  String seatWith(int count) {
    return 'ويذ $count';
  }

  @override
  String seatSaid(int count) {
    return 'قال $count';
  }

  @override
  String roundOver(int number) {
    return 'خلص دور $number';
  }

  @override
  String estimationYouMade(String call) {
    return 'إنت قلت كول $call وجبتها';
  }

  @override
  String estimationYouMissed(String call) {
    return 'إنت قلت كول $call ووقعت';
  }

  @override
  String estimationMade(String name, String call) {
    return '$name قال كول $call وجابها';
  }

  @override
  String estimationMissed(String name, String call) {
    return '$name قال كول $call ووقع';
  }

  @override
  String get seatCountBid => 'طلب';

  @override
  String get seatCountWon => 'خد';

  @override
  String get seatCountCall => 'كول';

  @override
  String get seatCountBuyer => 'اشترى';

  @override
  String seatCountLabel(String name, String bid, int won) {
    return '$name: طلب $bid، خد $won';
  }

  @override
  String seatCountWonLabel(String name, int won) {
    return '$name: خد $won';
  }

  @override
  String get gameTrix => 'تركس';

  @override
  String get gameTrixHint => 'أربع ممالك: كل لاعب بيبقى ملك مرة.';

  @override
  String get homeTrixHint => 'الكينج والبنات والتركس';

  @override
  String get trixKing => 'الكينج';

  @override
  String get trixQueens => 'البنات';

  @override
  String get trixDiamonds => 'الديناري';

  @override
  String get trixTricks => 'اللطوش';

  @override
  String get trixTrix => 'التركس';

  @override
  String get trixComplex => 'الكومبلكس';

  @override
  String get trixKingHint => '−75 للي ياخد الكينج';

  @override
  String get trixQueensHint => '−25 لكل بنت';

  @override
  String get trixDiamondsHint => '−10 لكل ديناري';

  @override
  String get trixTricksHint => '−15 لكل لطش';

  @override
  String get trixTrixHint => '+200 لحد +50، اللي يخلص الأول';

  @override
  String get trixComplexHint => 'الأربعة مع بعض';

  @override
  String get trixChooseTitle => 'اختار الجيم';

  @override
  String trixChooseHint(int kingdom) {
    return 'المملكة $kingdom من 4';
  }

  @override
  String get trixPlayedGame => 'اتلعبت';

  @override
  String get trixDoubleTitle => 'تدبل؟';

  @override
  String get trixDoubleHint => 'اللي ياخدها يخسر الضعف';

  @override
  String get trixDoubleButton => 'دبّل';

  @override
  String get trixNoDouble => 'من غير دبل';

  @override
  String get trixPassTitle => 'مفيش ورقة تنفع';

  @override
  String get trixPass => 'باص';

  @override
  String get trixKingTag => 'الملك';

  @override
  String trixChoosing(String name) {
    return '$name بيختار';
  }

  @override
  String trixKingdomOf(String name) {
    return 'مملكة $name';
  }

  @override
  String get trixYourKingdom => 'مملكتك';

  @override
  String get trixDoubled => 'مدبّل';

  @override
  String get trixDoubling => 'الدبل';

  @override
  String trixOut(int place) {
    return 'خلص $place';
  }

  @override
  String trixRoundOf(int round, int total) {
    return 'الجيم $round من $total';
  }

  @override
  String get trixGameColumn => 'الجيم';

  @override
  String trixOutcome(String game, String points) {
    return '$game: إنت $points';
  }

  @override
  String get rulesTrixComplex => 'تركس كومبلكس';

  @override
  String get rulesTrixComplexOn => 'كل مملكة كومبلكس وبعدين تركس: 8 جيمات';

  @override
  String get rulesTrixComplexOff => 'خمس جيمات في كل مملكة: 20 جيم';

  @override
  String get rulesTrixDoubling => 'دبل الكينج والبنات';

  @override
  String get rulesSummaryComplex => 'كومبلكس · 8 جيمات';

  @override
  String get rulesSummarySolo => 'فردي · 20 جيم';

  @override
  String get rulesSummaryDoubling => 'بالدبل';
}
