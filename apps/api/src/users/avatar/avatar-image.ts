import sharp from 'sharp';

import { AVATAR_SIZE_PX, type AvatarContentType } from '@lamma/shared';

/**
 * The format a file really is, from its first bytes (Standards §10). The client's file name and
 * Content-Type are ignored: both are whatever the sender chose to write.
 */
export function sniffImageType(data: Buffer): AvatarContentType | null {
  if (data.length >= 3 && data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff) {
    return 'image/jpeg';
  }
  if (data.subarray(0, 8).equals(PNG_SIGNATURE)) {
    return 'image/png';
  }
  if (
    data.length >= 12 &&
    data.toString('latin1', 0, 4) === 'RIFF' &&
    data.toString('latin1', 8, 12) === 'WEBP'
  ) {
    return 'image/webp';
  }
  const head = data.toString('latin1', 0, 6);
  if (head === 'GIF87a' || head === 'GIF89a') {
    return 'image/gif';
  }
  return null;
}

const PNG_SIGNATURE = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);

/** sharp's name for each accepted type: the decoder must agree with the sniffed bytes. */
const SHARP_FORMAT = new Map<AvatarContentType, string>([
  ['image/jpeg', 'jpeg'],
  ['image/png', 'png'],
  ['image/webp', 'webp'],
  ['image/gif', 'gif'],
]);

/**
 * Threat: a "decompression bomb", a small file that decodes to a huge bitmap and exhausts memory.
 * 4096 × 4096 is far more than any phone photo needs once cropped to 256 px.
 */
const MAX_INPUT_PIXELS = 4096 * 4096;

/** Thrown when the bytes start like an image but don't decode as that image. */
export class UnreadableImageError extends Error {
  constructor() {
    super('The file is not a readable image');
    this.name = 'UnreadableImageError';
  }
}

/**
 * Re-encodes an upload as a 256 × 256 WebP. Re-encoding drops everything but the pixels: EXIF
 * (GPS position, camera, date) and any payload hidden after the image data. The EXIF orientation
 * is applied first so a phone photo stays upright once the tag is gone.
 *
 * @throws UnreadableImageError when sharp can't decode it as `type`.
 */
export async function toAvatarWebp(data: Buffer, type: AvatarContentType): Promise<Buffer> {
  const image = sharp(data, { failOn: 'error', limitInputPixels: MAX_INPUT_PIXELS });
  try {
    const { format } = await image.metadata();
    if (format !== SHARP_FORMAT.get(type)) {
      throw new UnreadableImageError();
    }
    return await image
      .rotate()
      .resize(AVATAR_SIZE_PX, AVATAR_SIZE_PX, { fit: 'cover' })
      .webp({ quality: 82 })
      .toBuffer();
  } catch (error) {
    if (error instanceof UnreadableImageError) {
      throw error;
    }
    throw new UnreadableImageError();
  }
}
