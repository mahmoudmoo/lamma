import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/widgets/avatar.dart';

void main() {
  Future<void> pump(WidgetTester tester, Widget child, {TextDirection? direction}) =>
      tester.pumpWidget(
        Directionality(textDirection: direction ?? TextDirection.ltr, child: Center(child: child)),
      );

  test('the colour is stable per player and comes from the palette', () {
    expect(Avatar.colorFor('user-1'), Avatar.colorFor('user-1'));
    expect(Avatar.palette, contains(Avatar.colorFor('user-1')));
    final colors = {for (var i = 0; i < 30; i++) Avatar.colorFor('user-$i')};
    expect(colors.length, greaterThan(1));
  });

  test('the initial is the first whole character, upper-cased', () {
    expect(Avatar.initialOf('  nour'), 'N');
    expect(Avatar.initialOf('سلمى'), 'س');
    expect(Avatar.initialOf('😀 smile'), '😀');
    expect(Avatar.initialOf('  '), '?');
  });

  testWidgets('shows the initial without a picture, and no dot by default', (tester) async {
    await pump(tester, const Avatar(userId: 'u1', name: 'karim'));

    expect(find.text('K'), findsOneWidget);
    expect(find.byKey(const Key('presence-dot')), findsNothing);
  });

  testWidgets('the dot sits at the bottom start corner', (tester) async {
    for (final direction in TextDirection.values) {
      await pump(
        tester,
        const Avatar(userId: 'u1', name: 'karim', size: 56, dotColor: Colors.green),
        direction: direction,
      );
      final avatar = tester.getRect(find.byType(Avatar));
      final dot = tester.getCenter(find.byKey(const Key('presence-dot')));
      expect(dot.dy, greaterThan(avatar.center.dy));
      expect(
        direction == TextDirection.ltr ? dot.dx < avatar.center.dx : dot.dx > avatar.center.dx,
        isTrue,
      );
    }
  });

  testWidgets('a picture that fails to load falls back to the initial', (tester) async {
    await pump(
      tester,
      const Avatar(userId: 'u1', name: 'omar', imageUrl: 'https://cdn.invalid/a.webp'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('O'), findsOneWidget);
  });

  testWidgets('a semantic label is read out; without one the picture is decorative', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, const Avatar(userId: 'u1', name: 'omar', semanticLabel: 'Omar, online'));
    expect(find.bySemanticsLabel('Omar, online'), findsOneWidget);

    await pump(tester, const Avatar(userId: 'u1', name: 'omar'));
    expect(find.bySemanticsLabel('O'), findsNothing);
    semantics.dispose();
  });
}
