import sharp from 'sharp';

import { UnreadableImageError, sniffImageType, toAvatarWebp } from './avatar-image';

function picture(width = 640, height = 480) {
  return sharp({ create: { width, height, channels: 3, background: '#0F5A43' } });
}

describe('sniffImageType', () => {
  it.each([
    ['image/jpeg', () => picture().jpeg().toBuffer()],
    ['image/png', () => picture().png().toBuffer()],
    ['image/webp', () => picture().webp().toBuffer()],
    ['image/gif', () => picture().gif().toBuffer()],
  ])('recognises %s by its first bytes', async (type, make) => {
    expect(sniffImageType(await make())).toBe(type);
  });

  it.each([
    ['text', Buffer.from('hello, this is not a picture')],
    ['an SVG (scripts can hide in it)', Buffer.from('<svg xmlns="http://www.w3.org/2000/svg"/>')],
    ['a RIFF file that is not WebP', Buffer.from('RIFF\0\0\0\0WAVEfmt ')],
    ['too few bytes', Buffer.from([0xff, 0xd8])],
    ['nothing', Buffer.alloc(0)],
  ])('refuses %s', (_label, data) => {
    expect(sniffImageType(data)).toBeNull();
  });
});

describe('toAvatarWebp', () => {
  it('makes a 256 px square WebP whatever the shape and format', async () => {
    const out = await toAvatarWebp(await picture(1200, 300).png().toBuffer(), 'image/png');

    const meta = await sharp(out).metadata();
    expect(meta).toMatchObject({ format: 'webp', width: 256, height: 256 });
  });

  it('drops EXIF (location, camera) and keeps the photo upright', async () => {
    const tagged = await picture(400, 200)
      .jpeg()
      .withMetadata({ orientation: 6 })
      .withExifMerge({ IFD0: { Copyright: 'GPS 30.04N 31.23E' } })
      .toBuffer();
    expect((await sharp(tagged).metadata()).exif).toBeDefined();

    const out = await toAvatarWebp(tagged, 'image/jpeg');

    const meta = await sharp(out).metadata();
    expect(meta.exif).toBeUndefined();
    expect(meta.orientation).toBeUndefined();
    expect(out.includes(Buffer.from('GPS 30.04N'))).toBe(false);
  });

  it('drops bytes hidden after the image', async () => {
    const payload = Buffer.from('<script>alert(1)</script>');
    const polyglot = Buffer.concat([await picture().png().toBuffer(), payload]);

    const out = await toAvatarWebp(polyglot, 'image/png');

    expect(out.includes(payload)).toBe(false);
  });

  it('refuses a file whose bytes say one format and whose body is another', async () => {
    const png = await picture().png().toBuffer();
    const fakeJpeg = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), png]);

    await expect(toAvatarWebp(fakeJpeg, 'image/jpeg')).rejects.toBeInstanceOf(UnreadableImageError);
  });

  it('refuses a cut-off image', async () => {
    const jpeg = await picture().jpeg().toBuffer();

    await expect(toAvatarWebp(jpeg.subarray(0, 200), 'image/jpeg')).rejects.toBeInstanceOf(
      UnreadableImageError,
    );
  });

  it('refuses a small file that would decode to a huge bitmap', async () => {
    const bomb = await sharp({
      create: { width: 5000, height: 5000, channels: 3, background: '#000' },
    })
      .png({ compressionLevel: 9 })
      .toBuffer();
    expect(bomb.length).toBeLessThan(200_000);

    await expect(toAvatarWebp(bomb, 'image/png')).rejects.toBeInstanceOf(UnreadableImageError);
  });
});
