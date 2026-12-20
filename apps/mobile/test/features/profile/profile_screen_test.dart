import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/routes.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/core/network/app_failure.dart';
import 'package:lamma/core/widgets/avatar.dart';
import 'package:lamma/features/auth/application/onboarding_controller.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:lamma/features/auth/data/refresh_token_storage.dart';
import 'package:lamma/features/auth/presentation/sign_in_screen.dart';
import 'package:lamma/features/profile/data/avatar_picker.dart';
import 'package:lamma/features/profile/presentation/profile_screen.dart';
import 'package:lamma/l10n/gen/app_localizations.dart';

import '../../helpers/fake_backend.dart';
import '../../helpers/pump_app.dart';

final _photo = Uint8List.fromList([1, 2, 3, 4]);

class _Profile {
  _Profile(this.backend, this.store, this.picker, this.container, this.l10n, this.firstToken);

  final FakeBackend backend;
  final MemorySecureStore store;
  final FakeAvatarPicker picker;
  final ProviderContainer container;
  final AppLocalizations l10n;

  /// The refresh token stored before the app started (rotated on restore).
  final String firstToken;

  String? get avatarUrl => container.read(sessionControllerProvider).user?.avatarUrl;
}

/// Signs Nour in (restored session), opens the profile tab.
Future<_Profile> _openProfile(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  String? avatarUrl,
}) async {
  final backend =
      FakeBackend()..seed(
        email: 'nour@lamma.example',
        password: 'pw-12345678',
        username: 'nour',
        displayName: 'Nour',
        avatarUrl: avatarUrl,
      );
  final store = MemorySecureStore();
  final firstToken = store.values[RefreshTokenStorage.key] = backend.issueRefreshToken();
  final picker = FakeAvatarPicker(_photo);
  final container = await tester.pumpLammaApp(
    deviceLocale: locale,
    backend: backend,
    store: store,
    overrides: [avatarPickerProvider.overrideWithValue(picker)],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('nav-profile')));
  await tester.pumpAndSettle();
  expect(find.byType(ProfileScreen), findsOneWidget);
  return _Profile(backend, store, picker, container, lookupAppLocalizations(locale), firstToken);
}

Future<void> _pickFromGallery(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('profile-change-photo')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('photo-gallery')));
  await tester.pumpAndSettle();
}

String? _shownAvatar(WidgetTester tester) =>
    tester.widget<Avatar>(find.byKey(const Key('profile-avatar'))).imageUrl;

void main() {
  for (final locale in const [Locale('en'), Locale('ar')]) {
    testWidgets('shows the player and signs them out (${locale.languageCode})', (tester) async {
      final p = await _openProfile(tester, locale: locale);

      expect(find.byKey(const Key('profile-name')), findsOneWidget);
      expect(find.text('Nour'), findsWidgets);
      expect(find.text('\u2066${p.l10n.profileUsername('nour')}\u2069'), findsOneWidget);
      expect(find.text(p.l10n.profileLanguageValue), findsOneWidget);

      await tester.tap(find.byKey(const Key('sign-out-button')));
      await tester.pumpAndSettle();

      expect(find.byType(SignInScreen), findsOneWidget);
      expect(p.store.values, isEmpty, reason: 'the refresh token is forgotten');
      expect(p.backend.loggedOut, hasLength(greaterThanOrEqualTo(1)));
      expect(
        p.backend.loggedOut.contains(p.firstToken),
        isFalse,
        reason: 'it was rotated on restore',
      );
    });

    testWidgets('uploads a new picture with progress (${locale.languageCode})', (tester) async {
      final p = await _openProfile(tester, locale: locale);
      p.backend.uploadGate = Completer<void>();

      await _pickFromGallery(tester);
      expect(p.picker.sources, [AvatarSource.gallery]);
      expect(find.byKey(const Key('photo-preview')), findsOneWidget);
      expect(find.text(p.l10n.profilePhotoPreviewNote), findsOneWidget);
      await tester.tap(find.byKey(const Key('photo-use')));
      await tester.pump();

      expect(find.byKey(const Key('profile-photo-progress')), findsOneWidget);
      expect(find.text(p.l10n.profilePhotoUploading(50)), findsOneWidget);
      expect(
        tester.widget<IconButton>(find.byKey(const Key('profile-change-photo'))).onPressed,
        isNull,
        reason: 'no second upload while one runs',
      );

      p.backend.uploadGate!.complete();
      await tester.pumpAndSettle();

      expect(p.backend.uploads.single, _photo);
      expect(p.avatarUrl, isNotNull);
      expect(_shownAvatar(tester), p.avatarUrl);
      expect(find.byKey(const Key('profile-photo-progress')), findsNothing);
      expect(find.text(p.l10n.profilePhotoUpdated), findsOneWidget);
    });
  }

  testWidgets('the camera is offered too, and backing out uploads nothing', (tester) async {
    final p = await _openProfile(tester);
    expect(find.byKey(const Key('photo-remove')), findsNothing);

    await tester.tap(find.byKey(const Key('profile-change-photo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('photo-remove')), findsNothing, reason: 'nothing to remove');
    p.picker.bytes = null;
    await tester.tap(find.byKey(const Key('photo-camera')));
    await tester.pumpAndSettle();

    expect(p.picker.sources, [AvatarSource.camera]);
    expect(find.byKey(const Key('photo-preview')), findsNothing);
    expect(p.backend.uploads, isEmpty);
  });

  testWidgets('cancelling the preview uploads nothing', (tester) async {
    final p = await _openProfile(tester);
    await _pickFromGallery(tester);
    await tester.tap(find.text(p.l10n.actionCancel));
    await tester.pumpAndSettle();

    expect(p.backend.uploads, isEmpty);
    expect(p.avatarUrl, isNull);
  });

  for (final (code, text) in [
    (AppErrorCode.payloadTooLarge, (AppLocalizations l) => l.profilePhotoTooLarge),
    (AppErrorCode.unsupportedMediaType, (AppLocalizations l) => l.profilePhotoUnsupported),
    (AppErrorCode.rateLimited, (AppLocalizations l) => l.profilePhotoRateLimited),
  ]) {
    testWidgets('a refused upload says why (${code.name})', (tester) async {
      final p = await _openProfile(tester);
      p.backend.failNext = AppFailure(code: code, statusCode: 400);
      await _pickFromGallery(tester);
      await tester.tap(find.byKey(const Key('photo-use')));
      await tester.pumpAndSettle();

      final error = tester.widget<Text>(find.byKey(const Key('profile-photo-error')));
      expect(error.data, text(p.l10n));
      expect(p.avatarUrl, isNull);
      expect(find.byKey(const Key('profile-photo-progress')), findsNothing);
    });
  }

  testWidgets('removes the picture', (tester) async {
    final p = await _openProfile(tester, avatarUrl: 'https://storage.lamma.invalid/a/old.webp');
    expect(_shownAvatar(tester), 'https://storage.lamma.invalid/a/old.webp');

    await tester.tap(find.byKey(const Key('profile-change-photo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('photo-remove')));
    await tester.pumpAndSettle();

    expect(p.backend.avatarRemovals, 1);
    expect(p.avatarUrl, isNull);
    expect(_shownAvatar(tester), isNull);
    expect(find.text(p.l10n.profilePhotoRemoved), findsOneWidget);
  });

  testWidgets('edits the display name', (tester) async {
    final p = await _openProfile(tester);
    await tester.tap(find.byKey(const Key('profile-edit-name')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('edit-name-field')), '   ');
    await tester.tap(find.byKey(const Key('edit-name-save')));
    await tester.pumpAndSettle();
    expect(find.text(p.l10n.displayNameRequired), findsOneWidget);

    p.backend.failNext = const AppFailure(code: AppErrorCode.network);
    await tester.enterText(find.byKey(const Key('edit-name-field')), 'Nour A.');
    await tester.tap(find.byKey(const Key('edit-name-save')));
    await tester.pumpAndSettle();
    expect(find.text(p.l10n.errorNetwork), findsOneWidget);

    await tester.tap(find.byKey(const Key('edit-name-save')));
    await tester.pumpAndSettle();

    expect(p.backend.currentUser.displayName, 'Nour A.');
    expect(p.backend.currentUser.username, 'nour', reason: 'the username is kept');
    expect(find.text('Nour A.'), findsWidgets);
    expect(find.text(p.l10n.profileNameSaved), findsOneWidget);
  });

  testWidgets('the name dialog can be cancelled', (tester) async {
    final p = await _openProfile(tester);
    await tester.tap(find.byKey(const Key('profile-edit-name')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('edit-name-field')), 'Other');
    await tester.tap(find.text(p.l10n.actionCancel));
    await tester.pumpAndSettle();
    expect(p.backend.currentUser.displayName, 'Nour');
  });

  testWidgets('changes the username after the live check', (tester) async {
    final p = await _openProfile(tester);
    await tester.tap(find.byKey(const Key('profile-change-username')));
    await tester.pumpAndSettle();

    Finder save() => find.byKey(const Key('change-username-save'));
    bool enabled() => tester.widget<FilledButton>(save()).onPressed != null;
    expect(enabled(), isFalse, reason: 'the same name is not a change');
    expect(find.text(p.l10n.profileUsernameNote), findsOneWidget);

    await tester.enterText(find.byKey(const Key('change-username-field')), 'taken_one');
    await tester.pump(usernameDebounce);
    await tester.pumpAndSettle();
    expect(find.text(p.l10n.usernameTaken), findsOneWidget);
    expect(enabled(), isFalse);

    await tester.enterText(find.byKey(const Key('change-username-field')), 'Nour_Cards');
    await tester.pump(usernameDebounce);
    await tester.pumpAndSettle();
    expect(enabled(), isTrue);

    p.backend.failNext = const AppFailure(code: AppErrorCode.usernameCooldown, statusCode: 429);
    await tester.tap(save());
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('change-username-error')), findsOneWidget);
    expect(find.text(p.l10n.usernameCooldown), findsOneWidget);
    expect(p.backend.currentUser.username, 'nour');

    await tester.tap(save());
    await tester.pumpAndSettle();

    expect(p.backend.currentUser.username, 'nour_cards');
    expect(p.backend.currentUser.displayName, 'Nour', reason: 'the display name is kept');
    expect(find.byKey(const Key('change-username-field')), findsNothing);
    expect(find.text('\u2066${p.l10n.profileUsername('nour_cards')}\u2069'), findsOneWidget);
    expect(find.text(p.l10n.profileUsernameSaved), findsOneWidget);
    expect(p.backend.takenUsernames.contains('nour'), isFalse, reason: 'the old name is freed');
  });

  testWidgets('the language row switches the app language', (tester) async {
    final p = await _openProfile(tester);
    await tester.tap(find.byKey(const Key('profile-language')));
    await tester.pumpAndSettle();
    expect(p.container.read(localeControllerProvider).languageCode, 'ar');
    expect(find.text(lookupAppLocalizations(const Locale('ar')).screenProfile), findsWidgets);

    await tester.tap(find.byKey(const Key('profile-language')));
    await tester.pumpAndSettle();
    expect(p.container.read(localeControllerProvider).languageCode, 'en');
  });

  test('avatarFailureText maps every code to a sentence', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(avatarFailureText(l10n, AppErrorCode.payloadTooLarge), l10n.profilePhotoTooLarge);
    expect(
      avatarFailureText(l10n, AppErrorCode.unsupportedMediaType),
      l10n.profilePhotoUnsupported,
    );
    expect(avatarFailureText(l10n, AppErrorCode.rateLimited), l10n.profilePhotoRateLimited);
    expect(avatarFailureText(l10n, AppErrorCode.network), l10n.errorNetwork);
    expect(avatarFailureText(l10n, AppErrorCode.internalError), l10n.errorGeneric);
  });

  test('the profile route is /profile', () {
    expect(AppRoutes.profile, '/profile');
  });
}
