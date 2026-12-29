import 'package:flutter/widgets.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/features/looks/domain/look_drawing.dart';

/// Classic felt (preview: look 1): woven green cloth lit from the middle, darker at the edges, inside
/// a thin gold frame.
void paintClassicFelt(Canvas canvas, Size size, EdgeInsets safe) {
  final area = Offset.zero & size;
  canvas.drawRect(area, Paint()..color = LammaColors.felt);
  paintCloth(canvas, area);
  canvas.drawRect(
    area,
    Paint()
      ..shader = const RadialGradient(
        center: Alignment(0, -0.1),
        radius: 0.62,
        colors: [Color(0x731D7A5B), Color(0x000F5A43)],
      ).createShader(area, textDirection: TextDirection.ltr),
  );
  paintDarkEdges(canvas, size, const Color(0xD904271C));
  paintFrame(canvas, size, safe, LammaColors.gold.withValues(alpha: 0.5));
}

/// Red with a gold lattice and a diamond in the middle.
void paintClassicFeltCardBack(Canvas canvas, Size size) {
  const red = Color(0xFF8E2A2A);
  paintCardBack(canvas, size, red, (canvas, half) {
    final gold = strokeOf(LammaColors.gold.withValues(alpha: 0.6), 0.8);
    final (width, height) = (half.width + 3.5, half.height + 3.5);
    for (var x = -width - height * 2; x < width + height * 2; x += 8) {
      canvas
        ..drawLine(Offset(x, -height), Offset(x + height * 2, height), gold)
        ..drawLine(Offset(x, height), Offset(x + height * 2, -height), gold);
    }
    Path diamond(double half) => polygonOf([
      Offset(0, -half * 1.5),
      Offset(half, 0),
      Offset(0, half * 1.5),
      Offset(-half, 0),
    ]);
    canvas
      ..drawPath(diamond(12), Paint()..color = red)
      ..drawPath(diamond(12), strokeOf(LammaColors.gold, 0.8))
      ..drawPath(diamond(6), Paint()..color = LammaColors.gold);
  });
}
