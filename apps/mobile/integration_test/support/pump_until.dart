import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the user could read right now, to make a timeout explain itself.
String visibleTexts() {
  final texts =
      find
          .byType(Text)
          .evaluate()
          .map((element) => (element.widget as Text).data)
          .whereType<String>()
          .toList();
  final tail = texts.reversed.take(30).toList().reversed;
  final spinners = find.byType(CircularProgressIndicator).evaluate().length;
  return 'spinners: $spinners || screen end: ${tail.join(' | ')}';
}

/// Pumps frames until [finder] matches, for screens that wait on the real network (their
/// progress indicators animate forever, so `pumpAndSettle` would never return). Fails with a
/// clear message after [timeout] instead of hanging.
Future<void> pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure(
        'Timed out after $timeout waiting for $finder. On screen: ${visibleTexts()}',
      );
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
}
