import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/widgets/google_logo.dart';

void main() {
  testWidgets('draws the "G" at the requested size and stays out of semantics', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.rtl,
        child: Center(child: GoogleLogo(size: 24)),
      ),
    );

    expect(tester.getSize(find.byType(GoogleLogo)), const Size.square(24));
    expect(find.byType(ExcludeSemantics), findsWidgets);
    semantics.dispose();
  });

  test('never repaints: the logo is static', () {
    const painter = GoogleLogoPainter();
    expect(painter.shouldRepaint(const GoogleLogoPainter()), isFalse);
  });
}
