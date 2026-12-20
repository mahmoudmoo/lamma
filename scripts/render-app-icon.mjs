#!/usr/bin/env node
// Draws Lamma's app icon and splash logo (LAM-66) as SVG and renders every size the Android app
// and the web app need. Original artwork in the prototype's style: the fanned A♠, K♥ and
// wordmark cards from the sign-in screen (docs/design/prototype/Main.dc.html) on the felt green.
//
//   node scripts/render-app-icon.mjs
//
// Writes apps/mobile/assets/brand/*.svg (the sources), the Android launcher icons (legacy, adaptive
// foreground and monochrome), the splash logos, and the web icons and favicon. The wordmark uses
// the Lalezar font from apps/mobile/assets/fonts: install it for fontconfig first (copy it to
// ~/.fonts and run fc-cache), or the text falls back to another font.
import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
// sharp is a dependency of the API, not of the workspace root.
const sharp = createRequire(join(root, 'apps/api/package.json'))('sharp');

const mobile = join(root, 'apps/mobile');
const res = join(mobile, 'android/app/src/main/res');

const FELT = '#0F5A43';
const FELT_DARK = '#0B4635';
const FELT_LIGHT = '#136B50';
const GOLD = '#E2A33B';
const INK = '#1B1F1D';
const RED = '#C2332B';
const LINE = '#E3DDD0';

/** Android density buckets and their scale from mdpi. */
const DENSITIES = { mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 };

// Suits in a 0..1 box: a heart, and a spade (an upside-down heart with a stem).
const HEART =
  'M0.5 0.95 C0.2 0.72 0 0.52 0 0.3 C0 0.12 0.14 0 0.3 0 C0.4 0 0.47 0.06 0.5 0.14 C0.53 0.06 0.6 0 0.7 0 C0.86 0 1 0.12 1 0.3 C1 0.52 0.8 0.72 0.5 0.95 Z';
const SPADE =
  'M0.5 0 C0.8 0.24 1 0.42 1 0.62 C1 0.78 0.87 0.88 0.72 0.88 C0.63 0.88 0.56 0.84 0.53 0.78 C0.55 0.88 0.6 0.95 0.7 1 L0.3 1 C0.4 0.95 0.45 0.88 0.47 0.78 C0.44 0.84 0.37 0.88 0.28 0.88 C0.13 0.88 0 0.78 0 0.62 C0 0.42 0.2 0.24 0.5 0 Z';

/** One suit glyph at (x, y), `size` wide. */
function suit(path, x, y, size, fill) {
  return `<path d="${path}" fill="${fill}" transform="translate(${x} ${y}) scale(${size})"/>`;
}

/**
 * The three fanned cards, drawn in a 108 × 108 box (Android's adaptive icon canvas) and kept
 * inside its 66-unit safe zone, so every launcher mask shows all of them.
 * `mono` draws white shapes only, for Android 13's themed icons.
 */
function cards({ mono = false } = {}) {
  const w = 24;
  const h = 34;
  const r = 3.2;
  const face = mono ? '#FFFFFF' : '#FFFFFF';
  const card = (cx, cy, angle, body, fill, stroke) =>
    `<g transform="rotate(${angle} ${cx} ${cy})">` +
    `<rect x="${cx - w / 2}" y="${cy - h / 2}" width="${w}" height="${h}" rx="${r}" fill="${fill}"` +
    (stroke ? ` stroke="${stroke}" stroke-width="0.5"` : '') +
    '/>' +
    body(cx - w / 2, cy - h / 2) +
    '</g>';
  const shadow = mono
    ? ''
    : '<filter id="s" x="-30%" y="-30%" width="160%" height="160%">' +
      `<feDropShadow dx="0" dy="1.6" stdDeviation="1.6" flood-color="${FELT_DARK}" flood-opacity="0.45"/>` +
      '</filter>';
  const ace = (x, y) =>
    mono
      ? ''
      : `<text x="${x + 3}" y="${y + 9.2}" font-family="Inter" font-weight="700" font-size="8.5" fill="${INK}">A</text>` +
        suit(SPADE, x + 3, y + 11, 5.2, INK) +
        suit(SPADE, x + 7.5, y + 15.5, 9, INK);
  const king = (x, y) =>
    mono
      ? ''
      : `<text x="${x + 3}" y="${y + 9.2}" font-family="Inter" font-weight="700" font-size="8.5" fill="${RED}">K</text>` +
        suit(HEART, x + 3, y + 11.4, 5.2, RED) +
        suit(HEART, x + 7.5, y + 16.5, 9, RED);
  const word = (x, y) =>
    mono
      ? ''
      : `<text x="${x + w / 2}" y="${y + h / 2 + 3.6}" text-anchor="middle" font-family="Lalezar" font-size="10" fill="${FELT_DARK}">لمّة</text>`;
  return (
    `<defs>${shadow}</defs><g${mono ? '' : ' filter="url(#s)"'}>` +
    card(41, 58, -16, ace, face, mono ? null : LINE) +
    card(54, 52, 0, king, face, mono ? null : LINE) +
    card(67, 58, 16, word, mono ? '#FFFFFF' : GOLD, null) +
    '</g>'
  );
}

const background =
  '<defs><radialGradient id="g" cx="50%" cy="42%" r="65%">' +
  `<stop offset="0" stop-color="${FELT_LIGHT}"/><stop offset="1" stop-color="${FELT}"/>` +
  '</radialGradient></defs><rect width="108" height="108" fill="url(#g)"/>';

const svg = (body, viewBox = '0 0 108 108') =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${viewBox}">${body}</svg>`;

/** Adaptive icon layers. */
const foregroundSvg = svg(cards());
const monochromeSvg = svg(cards({ mono: true }));
const backgroundSvg = svg(background);
/** Full-bleed square: the web's maskable icon (the cards sit inside its 80 % safe circle). */
const fullSvg = svg(background + cards());
/**
 * The classic launcher icon and the web's plain icon: the adaptive icon's middle 72 units (what a
 * launcher mask shows), with rounded corners.
 */
const roundedSvg = svg(
  '<clipPath id="c"><rect x="18" y="18" width="72" height="72" rx="16"/></clipPath>' +
    `<g clip-path="url(#c)">${background}${cards()}</g>`,
  '18 18 72 72',
);
/** The splash logo: the cards alone on the felt background, cropped to the safe zone. */
const splashSvg = svg(cards(), '21 21 66 66');

async function png(source, size, file) {
  mkdirSync(dirname(file), { recursive: true });
  await sharp(Buffer.from(source), { density: 72 * (size / 108) * 4 })
    .resize(size, size)
    .png({ compressionLevel: 9 })
    .toFile(file);
}

const brand = join(mobile, 'assets/brand');
mkdirSync(brand, { recursive: true });
for (const [name, source] of Object.entries({
  'icon-foreground': foregroundSvg,
  'icon-background': backgroundSvg,
  'icon-monochrome': monochromeSvg,
  'icon-full': fullSvg,
  'icon-rounded': roundedSvg,
  splash: splashSvg,
})) {
  writeFileSync(join(brand, `${name}.svg`), `${source}\n`);
}

for (const [density, scale] of Object.entries(DENSITIES)) {
  const dir = join(res, `mipmap-${density}`);
  await png(roundedSvg, 48 * scale, join(dir, 'ic_launcher.png'));
  await png(foregroundSvg, 108 * scale, join(dir, 'ic_launcher_foreground.png'));
  await png(monochromeSvg, 108 * scale, join(dir, 'ic_launcher_monochrome.png'));
  // Pre-Android 12 splash: drawn at its own size in the middle of the felt (160 dp).
  await png(splashSvg, 160 * scale, join(res, `drawable-${density}`, 'splash_logo.png'));
}

const web = join(mobile, 'web');
await png(roundedSvg, 192, join(web, 'icons/Icon-192.png'));
await png(roundedSvg, 512, join(web, 'icons/Icon-512.png'));
await png(fullSvg, 192, join(web, 'icons/Icon-maskable-192.png'));
await png(fullSvg, 512, join(web, 'icons/Icon-maskable-512.png'));
await png(roundedSvg, 32, join(web, 'favicon.png'));

console.log('App icon, splash logo and web icons written.');
