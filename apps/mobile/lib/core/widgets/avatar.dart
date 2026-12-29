import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';

/// A player's picture: their uploaded avatar, or their initial on a colour that stays the same for
/// the same player everywhere (prototype `m-home`, `m-friends`).
///
/// A [dotColor] adds the presence dot at the bottom start corner, ringed in the page colour.
class Avatar extends StatelessWidget {
  const Avatar({
    required this.userId,
    required this.name,
    this.imageUrl,
    this.size = 46,
    this.dotColor,
    this.dotRing = LammaColors.ground,
    this.semanticLabel,
    super.key,
  });

  final String userId;
  final String name;
  final String? imageUrl;
  final double size;
  final Color? dotColor;

  /// The colour of the page behind the dot.
  final Color dotRing;

  /// What a screen reader says for the picture; decorative (excluded) when null.
  final String? semanticLabel;

  /// Fills of the initials avatar, from the prototype.
  static const palette = [
    Color(0xFF7FB8A4),
    Color(0xFFC9B6E4),
    Color(0xFFF2B8A0),
    Color(0xFFA9C7EC),
    Color(0xFFE2A33B),
    Color(0xFFD9D2C3),
  ];

  /// The fill for [userId]: a stable hash (not `String.hashCode`, which may differ between runs).
  static Color colorFor(String userId) {
    var hash = 0;
    for (final unit in userId.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return palette[hash % palette.length];
  }

  /// The first letter of [name], upper-cased (whole characters, so an emoji is not cut in half).
  static String initialOf(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return '?';
    return String.fromCharCodes(trimmed.runes.take(1)).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final initials = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: colorFor(userId), shape: BoxShape.circle),
      child: Text(
        initialOf(name),
        style: TextStyle(
          fontSize: size * 0.4,
          fontWeight: FontWeight.w700,
          color: LammaColors.ink,
          height: 1,
        ),
      ),
    );
    final url = imageUrl;
    final picture =
        url == null
            ? initials
            : ClipOval(
              child: Image.network(
                url,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => initials,
              ),
            );
    final dot = dotColor;
    final dotSize = size * 0.26;
    final body = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          picture,
          if (dot != null)
            PositionedDirectional(
              start: size * 0.02,
              bottom: size * 0.02,
              child: Container(
                key: const Key('presence-dot'),
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: dot,
                  shape: BoxShape.circle,
                  border: Border.all(color: dotRing, width: 2),
                ),
              ),
            ),
        ],
      ),
    );
    final label = semanticLabel;
    return label == null
        ? ExcludeSemantics(child: body)
        : Semantics(label: label, image: true, child: ExcludeSemantics(child: body));
  }
}
