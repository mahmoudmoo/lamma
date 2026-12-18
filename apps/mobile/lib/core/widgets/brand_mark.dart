import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';

/// Logo typeface (bundled, SIL OFL): the wordmark only, never body text.
const lalezarFamily = 'Lalezar';

/// The big "لمّة" / "Lamma" wordmark under the logo.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontFamily: lalezarFamily,
      fontSize: 64,
      height: 1.1,
      color: LammaColors.felt,
    ),
  );
}

/// The fanned-cards logo from the prototype's sign-in screen (`docs/design/prototype/Main.dc.html`):
/// A♠ and K♥ face cards and a felt-green card carrying the wordmark.
///
/// The cards keep their visual left-to-right order in both languages (it is a picture, not
/// text), so the row is wrapped in an LTR [Directionality].
class BrandMark extends StatelessWidget {
  const BrandMark({required this.wordmark, super.key});

  /// The app name drawn on the green card ("لمّة").
  final String wordmark;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 170,
          height: 130,
          child: Stack(
            children: [
              _card(left: 22, top: 18, angle: -16, child: _face('A', '♠', LammaColors.ink)),
              _card(left: 53, top: 6, angle: 0, child: _face('K', '♥︎', LammaColors.redSuit)),
              _card(
                left: 84,
                top: 18,
                angle: 16,
                color: LammaColors.felt,
                child: Center(
                  // "Lamma" in English is wider than the Arabic wordmark: shrink instead of wrapping.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      wordmark,
                      style: const TextStyle(
                        fontFamily: lalezarFamily,
                        fontSize: 26,
                        color: LammaColors.gold,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _card({
    required double left,
    required double top,
    required double angle,
    required Widget child,
    Color color = LammaColors.surface,
  }) {
    return Positioned(
      left: left,
      top: top,
      child: Transform.rotate(
        angle: angle * math.pi / 180,
        child: Container(
          width: 64,
          height: 92,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(9),
            border: color == LammaColors.surface ? Border.all(color: LammaColors.line) : null,
            boxShadow: const [
              BoxShadow(color: Color(0x240B4635), blurRadius: 14, offset: Offset(0, 6)),
            ],
          ),
          child: child,
        ),
      ),
    );
  }

  static Widget _face(String rank, String suit, Color color) {
    final style = TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, color: color);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(rank, style: style.copyWith(fontSize: 18, height: 1.1)),
        Text(suit, style: style.copyWith(fontSize: 16, height: 1.1)),
      ],
    );
  }
}
