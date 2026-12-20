import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the app's bundled fonts, so golden images show real text instead of test boxes.
Future<void> loadAppFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final file in files) {
      loader.addFont(Future.value(ByteData.sublistView(File(file).readAsBytesSync())));
    }
    await loader.load();
  }

  const weights = ['Regular', 'Medium', 'SemiBold', 'Bold'];
  await family('Inter', [for (final w in weights) 'assets/fonts/Inter-$w.ttf']);
  await family('Lalezar', ['assets/fonts/Lalezar-Regular.ttf']);
  await family('IBMPlexSansArabic', [
    for (final w in weights) 'assets/fonts/IBMPlexSansArabic-$w.ttf',
  ]);
}
