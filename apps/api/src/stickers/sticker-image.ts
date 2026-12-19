import sharp from 'sharp';

import { STICKER_MAX_SIZE_PX, type StickerContentType } from '@lamma/shared';

import { sniffImageType, UnreadableImageError } from '../users/avatar/avatar-image';

/**
 * The format a sticker upload really is, from its first bytes; null for anything but PNG, WebP or
 * GIF (a JPEG has no transparency, so it makes a poor sticker and is refused).
 */
export function sniffStickerType(data: Buffer): StickerContentType | null {
  const type = sniffImageType(data);
  return type === 'image/jpeg' ? null : type;
}

const SHARP_FORMAT = new Map<StickerContentType, string>([
  ['image/png', 'png'],
  ['image/webp', 'webp'],
  ['image/gif', 'gif'],
]);

/**
 * Threat: a decompression bomb. sharp counts every frame of an animation, so this allows a
 * 512 × 512 sticker of about 120 frames, or one 4096 × 4096 still.
 */
const MAX_INPUT_PIXELS = 4096 * 4096 * 2;

/** At most this many frames are kept from an animation. */
const MAX_FRAMES = 120;

/** A sticker as stored: a WebP of at most 512 px a side, animated when the upload was. */
export interface StickerImage {
  data: Buffer;
  animated: boolean;
}

/**
 * Re-encodes an upload as WebP, at most 512 px a side and never enlarged. An animated GIF or
 * WebP stays animated. Re-encoding drops everything but the pixels: EXIF and any payload hidden
 * after the image data.
 *
 * @throws UnreadableImageError when sharp can't decode it as `type`.
 */
export async function toStickerWebp(data: Buffer, type: StickerContentType): Promise<StickerImage> {
  try {
    const probe = await sharp(data, {
      failOn: 'error',
      limitInputPixels: MAX_INPUT_PIXELS,
    }).metadata();
    if (probe.format !== SHARP_FORMAT.get(type)) {
      throw new UnreadableImageError();
    }
    const animated = (probe.pages ?? 1) > 1;
    const image = sharp(data, {
      failOn: 'error',
      limitInputPixels: MAX_INPUT_PIXELS,
      animated,
      ...(animated ? { pages: Math.min(probe.pages ?? 1, MAX_FRAMES) } : {}),
    });
    const out = await image
      .resize(STICKER_MAX_SIZE_PX, STICKER_MAX_SIZE_PX, { fit: 'inside', withoutEnlargement: true })
      .webp({ quality: 80, effort: 4 })
      .toBuffer();
    return { data: out, animated };
  } catch (error) {
    if (error instanceof UnreadableImageError) {
      throw error;
    }
    throw new UnreadableImageError();
  }
}
