import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Fails unless every minus sign inside [within] is drawn left of its number, in Arabic too
/// (LAM-85). There has to be one.
void expectMinusFirst(WidgetTester tester, Finder within) {
  var seen = 0;
  final texts = find.descendant(of: within, matching: find.byType(RichText), matchRoot: true);
  for (final paragraph in tester.renderObjectList<RenderParagraph>(texts)) {
    final text = paragraph.text.toPlainText();
    for (final minus in RegExp(r'\u2212\d').allMatches(text)) {
      seen++;
      double left(int at) =>
          paragraph
              .getBoxesForSelection(TextSelection(baseOffset: at, extentOffset: at + 1))
              .single
              .left;
      expect(left(minus.start), lessThan(left(minus.start + 1)), reason: text);
    }
  }
  expect(seen, greaterThan(0), reason: 'no negative number');
}
