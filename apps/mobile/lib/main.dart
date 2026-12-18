import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lamma/app/app.dart';
import 'package:lamma/core/l10n/locale_controller.dart';
import 'package:lamma/features/auth/application/session_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();
  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        authInterceptorsOverride,
        accessTokenReaderOverride,
      ],
      child: const LammaApp(),
    ),
  );
}
