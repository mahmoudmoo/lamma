import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/app/theme.dart';

void main() {
  test('uses the prototype tokens', () {
    final theme = buildAppTheme(const Locale('en'));
    expect(theme.colorScheme.primary, LammaColors.felt);
    expect(theme.colorScheme.secondary, LammaColors.gold);
    expect(theme.colorScheme.onSurface, LammaColors.ink);
    expect(theme.scaffoldBackgroundColor, LammaColors.ground);
  });

  test('picks the font by language with the other as fallback', () {
    final en = buildAppTheme(const Locale('en'));
    final ar = buildAppTheme(const Locale('ar'));
    expect(en.textTheme.bodyMedium?.fontFamily, 'Inter');
    expect(en.textTheme.bodyMedium?.fontFamilyFallback, ['IBMPlexSansArabic']);
    expect(ar.textTheme.bodyMedium?.fontFamily, 'IBMPlexSansArabic');
    expect(ar.textTheme.bodyMedium?.fontFamilyFallback, ['Inter']);
  });

  test('component text styles use the bundled faces too', () {
    for (final (locale, family) in const [
      (Locale('en'), 'Inter'),
      (Locale('ar'), 'IBMPlexSansArabic'),
    ]) {
      final theme = buildAppTheme(locale);
      for (final style in [
        theme.filledButtonTheme.style!.textStyle!.resolve({}),
        theme.tabBarTheme.labelStyle,
        theme.tabBarTheme.unselectedLabelStyle,
        theme.snackBarTheme.contentTextStyle,
        theme.inputDecorationTheme.errorStyle,
      ]) {
        expect(style?.fontFamily, family);
        expect(style?.fontFamilyFallback, isNotEmpty);
      }
    }
  });

  test('buttons keep 48 dp touch targets', () {
    final theme = buildAppTheme(const Locale('en'));
    expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
    for (final style in [
      theme.filledButtonTheme.style,
      theme.outlinedButtonTheme.style,
      theme.textButtonTheme.style,
      theme.iconButtonTheme.style,
    ]) {
      final size = style!.minimumSize!.resolve({})!;
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  test('a disabled outlined button looks disabled', () {
    final style = buildAppTheme(const Locale('en')).outlinedButtonTheme.style!;
    const disabled = {WidgetState.disabled};

    expect(style.backgroundColor!.resolve({}), LammaColors.surface);
    expect(style.foregroundColor!.resolve({}), LammaColors.ink);
    expect(style.backgroundColor!.resolve(disabled), Colors.transparent);
    expect(style.foregroundColor!.resolve(disabled), isNot(LammaColors.ink));
  });
}
