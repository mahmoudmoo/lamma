import 'package:flutter/material.dart';
import 'package:lamma/app/theme.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/stickers/domain/sticker_models.dart';

/// What a screen reader says for a sticker: a built-in one's phrase, or just "Sticker".
String stickerLabel(AppLocalizations l10n, Sticker sticker) => switch (sticker.key) {
  'sahbak-baak' => l10n.stickerSahbakBaak,
  'el-tarneeb-fein' => l10n.stickerElTarneebFein,
  'dash-ya-moallem' => l10n.stickerDashYaMoallem,
  'eh-el-leab-dah' => l10n.stickerEhElLeabDah,
  'with' => l10n.stickerWith,
  'over-wala-under' => l10n.stickerOverWalaUnder,
  'mestanni-eh' => l10n.stickerMestanniEh,
  'khallik-gamed' => l10n.stickerKhallikGamed,
  'yalla-besoraa' => l10n.stickerYallaBesoraa,
  'laaba-helwa' => l10n.stickerLaabaHelwa,
  'maalesh' => l10n.stickerMaalesh,
  'kasbaneen' => l10n.stickerKasbaneen,
  'hazz-wehesh' => l10n.stickerHazzWehesh,
  'akhadtaha' => l10n.stickerAkhadtaha,
  'sabrak-alayya' => l10n.stickerSabrakAlayya,
  'el-kotsheena' => l10n.stickerElKotsheena,
  _ => l10n.stickerCustom,
};

/// A sticker's picture: the bundled artwork of a built-in one, or an uploaded one's WebP. A
/// picture that can't load shows a plain mark instead.
class StickerImage extends StatelessWidget {
  const StickerImage({required this.sticker, this.size = 72, super.key});

  final Sticker sticker;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = sticker.asset;
    final url = sticker.url;
    Widget fallback(BuildContext context, Object error, StackTrace? stack) =>
        Icon(Icons.sentiment_satisfied_alt_rounded, size: size * 0.6, color: LammaColors.muted);
    final image =
        asset != null
            ? Image.asset(asset, width: size, height: size, errorBuilder: fallback)
            : url != null
            ? Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.contain,
              errorBuilder: fallback,
            )
            : fallback(context, Object(), null);
    return Semantics(
      label: stickerLabel(context.l10n, sticker),
      image: true,
      child: SizedBox.square(dimension: size, child: ExcludeSemantics(child: image)),
    );
  }
}

/// A sticker popping over its sender's seat at the table: a white card that grows in, with who
/// sent it under the sticker when [sender] is given. It stays until the table takes it away.
class StickerBubble extends StatelessWidget {
  const StickerBubble({required this.sticker, this.sender, this.size = 72, super.key});

  /// How long the sticker takes to grow in.
  static const growTime = Duration(milliseconds: 320);

  final Sticker sticker;

  /// The sender's name, for the caption.
  final String? sender;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0.3, end: 1),
    duration: growTime,
    curve: Curves.easeOutBack,
    builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
    child: Container(
      width: size + 30,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: LammaColors.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(color: Color(0x4D000000), blurRadius: 20, offset: Offset(0, 8)),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          StickerImage(sticker: sticker, size: size),
          if (sender != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                context.l10n.stickerSentBy(sender!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Color(0xFF4E5652)),
              ),
            ),
        ],
      ),
    ),
  );
}
