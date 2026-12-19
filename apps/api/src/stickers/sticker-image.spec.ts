import sharp from 'sharp';

import { UnreadableImageError } from '../users/avatar/avatar-image';
import { sniffStickerType, toStickerWebp } from './sticker-image';

function picture(width = 640, height = 480) {
  return sharp({
    create: { width, height, channels: 4, background: { r: 15, g: 90, b: 67, alpha: 0.5 } },
  });
}

/** A two-frame animated GIF, 300 × 200. */
async function animatedGif(): Promise<Buffer> {
  const frame = (r: number) =>
    sharp({
      create: { width: 300, height: 200, channels: 4, background: { r, g: 90, b: 67, alpha: 1 } },
    })
      .png()
      .toBuffer();
  const frames = await Promise.all([frame(15), frame(226)]);
  return sharp(frames, { join: { animated: true } })
    .gif({ loop: 0, delay: [100, 100] })
    .toBuffer();
}

describe('sniffStickerType', () => {
  it('takes PNG, WebP and GIF, not JPEG or anything else', async () => {
    expect(sniffStickerType(await picture().png().toBuffer())).toBe('image/png');
    expect(sniffStickerType(await picture().webp().toBuffer())).toBe('image/webp');
    expect(sniffStickerType(await picture().gif().toBuffer())).toBe('image/gif');
    expect(sniffStickerType(await picture().jpeg().toBuffer())).toBeNull();
    expect(sniffStickerType(Buffer.from('<svg/>'))).toBeNull();
  });
});

describe('toStickerWebp', () => {
  it('fits a large picture in 512 px and keeps its shape and transparency', async () => {
    const out = await toStickerWebp(await picture(2048, 1024).png().toBuffer(), 'image/png');
    expect(out.animated).toBe(false);
    const meta = await sharp(out.data).metadata();
    expect(meta).toMatchObject({ format: 'webp', width: 512, height: 256, hasAlpha: true });
  });

  it('never enlarges a small one', async () => {
    const out = await toStickerWebp(await picture(120, 80).webp().toBuffer(), 'image/webp');
    expect(await sharp(out.data).metadata()).toMatchObject({ width: 120, height: 80 });
  });

  it('keeps an animated GIF animated', async () => {
    const out = await toStickerWebp(await animatedGif(), 'image/gif');
    expect(out.animated).toBe(true);
    const meta = await sharp(out.data, { animated: true }).metadata();
    expect(meta).toMatchObject({ format: 'webp', pages: 2, width: 300 });
  });

  it('drops EXIF', async () => {
    const tagged = await picture(200, 200)
      .png()
      .withExif({ IFD0: { Copyright: 'secret place' } })
      .toBuffer();
    const out = await toStickerWebp(tagged, 'image/png');
    expect((await sharp(out.data).metadata()).exif).toBeUndefined();
  });

  it('refuses bytes that are not the image they claim to be', async () => {
    const png = await picture().png().toBuffer();
    await expect(toStickerWebp(png, 'image/gif')).rejects.toBeInstanceOf(UnreadableImageError);
    const broken = Buffer.concat([png.subarray(0, 40), Buffer.alloc(40)]);
    await expect(toStickerWebp(broken, 'image/png')).rejects.toBeInstanceOf(UnreadableImageError);
  });
});
