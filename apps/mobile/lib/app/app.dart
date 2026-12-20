import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/features/auth/application/realtime_link.dart';
import 'package:lamma/features/rooms/presentation/invite_banner.dart';

/// Root widget. The locale comes from [localeControllerProvider]; `MaterialApp` derives the text
/// direction from it, so Arabic is RTL everywhere without per-screen code.
class LammaApp extends ConsumerWidget {
  const LammaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final locale = ref.watch(localeControllerProvider);
    ref.watch(realtimeLinkProvider);
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildAppTheme(locale),
      routerConfig: router,
      builder:
          (context, child) => InviteBannerHost(
            navigatorContext: () => router.routerDelegate.navigatorKey.currentContext,
            child: child ?? const SizedBox.shrink(),
          ),
    );
  }
}
