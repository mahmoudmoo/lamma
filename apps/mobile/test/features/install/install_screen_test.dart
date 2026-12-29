import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/router.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/features/install/data/install_links.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../helpers/pump_app.dart';

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    group('Install page (${locale.languageCode})', () {
      final l10n = lookupAppLocalizations(locale);

      Future<List<Uri>> openInstall(WidgetTester tester, {bool opens = true}) async {
        final opened = <Uri>[];
        final container = await tester.pumpLammaApp(
          deviceLocale: locale,
          overrides: [
            linkOpenerProvider.overrideWithValue((uri) async {
              opened.add(uri);
              return opens;
            }),
          ],
        );
        await tester.pumpAndSettle();
        container.read(routerProvider).go(AppRoutes.install);
        await tester.pumpAndSettle();
        return opened;
      }

      testWidgets('says what Lamma is, offers the APK and a QR code of its link', (tester) async {
        await openInstall(tester);

        expect(find.text(l10n.appTagline), findsOneWidget);
        expect(find.text(l10n.installTitle), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('install-download')),
            matching: find.text(l10n.installDownload),
          ),
          findsOneWidget,
        );
        expect(find.byType(QrImageView), findsOneWidget);
        await tester.scrollUntilVisible(find.text(l10n.installScan), 200);
        // The QR code is labelled for screen readers with the text under it.
        expect(find.bySemanticsLabel(l10n.installScan), findsNWidgets(2));
        expect(
          directionAt(tester, find.byKey(const Key('install-title'))),
          locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
        );
      });

      testWidgets('explains the install from outside the Play Store, step by step', (tester) async {
        await openInstall(tester);

        final steps = [l10n.installStep1, l10n.installStep2, l10n.installStep3, l10n.installStep4];
        for (final (index, step) in steps.indexed) {
          final finder = find.byKey(Key('install-step-${index + 1}'));
          await tester.scrollUntilVisible(finder, 200);
          expect(tester.widget<Text>(finder).data, step);
        }
        await tester.scrollUntilVisible(find.text(l10n.installPermissions), 200);
        expect(find.text(l10n.installPermissions), findsOneWidget);
      });

      testWidgets('the download button opens the APK link', (tester) async {
        final opened = await openInstall(tester);

        await tester.tap(find.byKey(const Key('install-download')));
        await tester.pump();

        expect(opened, [InstallLinks.apk]);
        expect(find.byType(SnackBar), findsNothing);
      });

      testWidgets('when the link cannot open, the link is shown to copy', (tester) async {
        await openInstall(tester, opens: false);

        await tester.tap(find.byKey(const Key('install-download')));
        await tester.pump();

        expect(find.text(l10n.installOpenFailed(InstallLinks.apk.toString())), findsOneWidget);
      });

      testWidgets('signed out, "play in the browser" goes to sign-in', (tester) async {
        await openInstall(tester);

        final button = find.byKey(const Key('install-play-web'));
        await tester.scrollUntilVisible(button, 200);
        await tester.tap(button);
        await tester.pumpAndSettle();

        expect(find.text(l10n.installTitle), findsNothing);
        expect(find.byKey(const Key('google-button')), findsOneWidget);
      });
    });
  }

  test('the APK link is the rolling release deploy.yml publishes', () {
    expect(
      InstallLinks.apk.toString(),
      'https://github.com/mahmoudmoo/lamma/releases/download/latest/lamma.apk',
    );
  });
}
