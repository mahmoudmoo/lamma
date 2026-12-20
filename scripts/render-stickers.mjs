#!/usr/bin/env node
// Draws the built-in sticker pack "قفشات لمّة" (LAM-65) as SVG and renders each one to a 256 px
// WebP for the app. Original artwork, MIT (docs/design/stickers.md).
//
//   node scripts/render-stickers.mjs
//
// Writes apps/mobile/assets/stickers/src/<key>.svg and apps/mobile/assets/stickers/<key>.webp.
// The text uses the Lalezar font from apps/mobile/assets/fonts: install it for fontconfig first
// (e.g. copy it to ~/.fonts and run fc-cache), or the text falls back to another font.
import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
// sharp is a dependency of the API, not of the workspace root.
const sharp = createRequire(join(root, 'apps/api/package.json'))('sharp');

const INK = '#1B1B1B';
const SKIN = '#F4C99B';
const COLORS = {
  green: '#1E7A5A',
  gold: '#E2A33B',
  red: '#C2332B',
  blue: '#2F6FB5',
  purple: '#6C4AB6',
  teal: '#1C8C8C',
};

/** The pack, in the app's order. Keys match BUILT_IN_STICKERS in @lamma/shared. */
const STICKERS = [
  {
    key: 'sahbak-baak',
    text: 'صاحبك باعك',
    color: 'red',
    face: { eyes: 'dot', brows: 'angry', mouth: 'frown' },
    prop: 'pointing',
  },
  {
    key: 'el-tarneeb-fein',
    text: 'الطرنيب فين؟',
    color: 'blue',
    face: { eyes: 'dot', brows: 'raised', mouth: 'flat' },
    prop: 'questions',
  },
  {
    key: 'dash-ya-moallem',
    text: 'داش يا معلم',
    color: 'gold',
    face: { eyes: 'shades', mouth: 'smirk', mustache: true },
    prop: 'spade',
  },
  {
    key: 'eh-el-leab-dah',
    text: 'إيه اللعب ده',
    color: 'purple',
    face: { eyes: 'wide', brows: 'raised', mouth: 'o' },
    prop: 'shock',
  },
  {
    key: 'with',
    text: 'ويذ!',
    color: 'green',
    face: { eyes: 'happy', mouth: 'grin', blush: true },
    prop: 'cards',
  },
  {
    key: 'over-wala-under',
    text: 'أوفر ولا أندر؟',
    color: 'teal',
    face: { eyes: 'dot', brows: 'worried', mouth: 'wavy' },
    prop: 'arrows',
  },
  {
    key: 'mestanni-eh',
    text: 'مستني إيه؟',
    color: 'red',
    face: { eyes: 'half', mouth: 'flat' },
    prop: 'clock',
  },
  {
    key: 'khallik-gamed',
    text: 'خلّيك جامد',
    color: 'blue',
    face: { eyes: 'shades', mouth: 'smile' },
    prop: 'thumb',
  },
  {
    key: 'yalla-besoraa',
    text: 'يلا بسرعة',
    color: 'gold',
    face: { eyes: 'dot', brows: 'angry', mouth: 'grin' },
    prop: 'speed',
  },
  {
    key: 'laaba-helwa',
    text: 'لعبة حلوة',
    color: 'green',
    face: { eyes: 'happy', mouth: 'smile', blush: true },
    prop: 'stars',
  },
  {
    key: 'maalesh',
    text: 'معلش',
    color: 'purple',
    face: { eyes: 'dot', brows: 'worried', mouth: 'smile', blush: true },
    prop: 'heart',
  },
  {
    key: 'kasbaneen',
    text: 'كسبانين',
    color: 'gold',
    face: { eyes: 'happy', mouth: 'laugh' },
    prop: 'crown',
  },
  {
    key: 'hazz-wehesh',
    text: 'حظ وحش',
    color: 'teal',
    face: { eyes: 'tears', brows: 'worried', mouth: 'frown' },
    prop: 'cloud',
  },
  {
    key: 'akhadtaha',
    text: 'أخدتها!',
    color: 'red',
    face: { eyes: 'wink', mouth: 'grin' },
    prop: 'card',
  },
  {
    key: 'sabrak-alayya',
    text: 'صبرك عليا',
    color: 'green',
    face: { eyes: 'wink', mouth: 'smirk' },
    prop: 'tea',
  },
  {
    key: 'el-kotsheena',
    text: 'الكتشينة',
    color: 'blue',
    face: { eyes: 'hearts', mouth: 'smile' },
    prop: 'fan',
  },
];

const CX = 256;
const CY = 362;
const R = 112;

function eyes(kind) {
  const l = CX - 42;
  const r = CX + 42;
  const y = CY - 14;
  switch (kind) {
    case 'happy':
      return [l, r]
        .map(
          (x) =>
            `<path d="M${x - 18} ${y + 6} Q${x} ${y - 16} ${x + 18} ${y + 6}" fill="none" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`,
        )
        .join('');
    case 'wide':
      return [l, r]
        .map(
          (x) =>
            `<circle cx="${x}" cy="${y}" r="20" fill="#fff" stroke="${INK}" stroke-width="7"/><circle cx="${x}" cy="${y}" r="8" fill="${INK}"/>`,
        )
        .join('');
    case 'half':
      return [l, r]
        .map(
          (x) =>
            `<path d="M${x - 18} ${y} h36" stroke="${INK}" stroke-width="9" stroke-linecap="round"/><path d="M${x - 14} ${y} a14 12 0 0 0 28 0z" fill="${INK}"/>`,
        )
        .join('');
    case 'wink':
      return `<circle cx="${l}" cy="${y}" r="11" fill="${INK}"/><path d="M${r - 18} ${y} Q${r} ${y + 14} ${r + 18} ${y}" fill="none" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`;
    case 'shades':
      return `<path d="M${CX - 92} ${y - 18} H${CX + 92}" stroke="${INK}" stroke-width="10"/><rect x="${l - 34}" y="${y - 20}" width="68" height="40" rx="14" fill="${INK}"/><rect x="${r - 34}" y="${y - 20}" width="68" height="40" rx="14" fill="${INK}"/><path d="M${l - 20} ${y - 8} l16 0" stroke="#fff" stroke-width="6" stroke-linecap="round"/><path d="M${r - 20} ${y - 8} l16 0" stroke="#fff" stroke-width="6" stroke-linecap="round"/>`;
    case 'tears':
      return [l, r]
        .map(
          (x) =>
            `<path d="M${x - 16} ${y + 4} Q${x} ${y - 12} ${x + 16} ${y + 4}" fill="none" stroke="${INK}" stroke-width="8" stroke-linecap="round"/><path d="M${x} ${y + 12} q-10 22 0 30 q10 -8 0 -30z" fill="#6EC6F0" stroke="${INK}" stroke-width="4"/>`,
        )
        .join('');
    case 'hearts':
      return [l, r].map((x) => heart(x, y + 2, 1.05, COLORS.red)).join('');
    default:
      return [l, r].map((x) => `<circle cx="${x}" cy="${y}" r="12" fill="${INK}"/>`).join('');
  }
}

function brows(kind) {
  const y = CY - 50;
  switch (kind) {
    case 'angry':
      return `<path d="M${CX - 66} ${y - 12} L${CX - 20} ${y + 6}" stroke="${INK}" stroke-width="10" stroke-linecap="round"/><path d="M${CX + 66} ${y - 12} L${CX + 20} ${y + 6}" stroke="${INK}" stroke-width="10" stroke-linecap="round"/>`;
    case 'worried':
      return `<path d="M${CX - 64} ${y + 4} L${CX - 22} ${y - 12}" stroke="${INK}" stroke-width="9" stroke-linecap="round"/><path d="M${CX + 64} ${y + 4} L${CX + 22} ${y - 12}" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`;
    case 'raised':
      return `<path d="M${CX - 66} ${y - 6} Q${CX - 42} ${y - 26} ${CX - 18} ${y - 6}" fill="none" stroke="${INK}" stroke-width="9" stroke-linecap="round"/><path d="M${CX + 18} ${y - 6} Q${CX + 42} ${y - 26} ${CX + 66} ${y - 6}" fill="none" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`;
    default:
      return '';
  }
}

function mouth(kind) {
  const y = CY + 46;
  switch (kind) {
    case 'grin':
      return `<path d="M${CX - 46} ${y - 10} Q${CX} ${y + 50} ${CX + 46} ${y - 10} Z" fill="${INK}"/><path d="M${CX - 30} ${y + 14} Q${CX} ${y + 34} ${CX + 30} ${y + 14} Q${CX} ${y + 24} ${CX - 30} ${y + 14}Z" fill="#E86A5C"/>`;
    case 'laugh':
      return `<path d="M${CX - 54} ${y - 16} Q${CX} ${y + 64} ${CX + 54} ${y - 16} Z" fill="${INK}"/><path d="M${CX - 44} ${y - 12} H${CX + 44} L${CX + 40} ${y - 2} H${CX - 40}Z" fill="#fff"/><path d="M${CX - 28} ${y + 22} Q${CX} ${y + 42} ${CX + 28} ${y + 22} Q${CX} ${y + 30} ${CX - 28} ${y + 22}Z" fill="#E86A5C"/>`;
    case 'o':
      return `<ellipse cx="${CX}" cy="${y + 6}" rx="20" ry="26" fill="${INK}"/>`;
    case 'frown':
      return `<path d="M${CX - 36} ${y + 16} Q${CX} ${y - 16} ${CX + 36} ${y + 16}" fill="none" stroke="${INK}" stroke-width="10" stroke-linecap="round"/>`;
    case 'flat':
      return `<path d="M${CX - 30} ${y + 4} H${CX + 30}" stroke="${INK}" stroke-width="10" stroke-linecap="round"/>`;
    case 'smirk':
      return `<path d="M${CX - 34} ${y + 6} Q${CX + 6} ${y + 22} ${CX + 40} ${y - 8}" fill="none" stroke="${INK}" stroke-width="10" stroke-linecap="round"/>`;
    case 'wavy':
      return `<path d="M${CX - 40} ${y + 6} q10 -12 20 0 t20 0 t20 0 t20 0" fill="none" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`;
    default:
      return `<path d="M${CX - 38} ${y - 4} Q${CX} ${y + 34} ${CX + 38} ${y - 4}" fill="none" stroke="${INK}" stroke-width="10" stroke-linecap="round"/>`;
  }
}

function heart(x, y, s, fill) {
  return `<path transform="translate(${x} ${y}) scale(${s})" d="M0 14 C-28 -6 -20 -26 -10 -26 C-4 -26 0 -20 0 -14 C0 -20 4 -26 10 -26 C20 -26 28 -6 0 14Z" fill="${fill}" stroke="${INK}" stroke-width="4"/>`;
}

function spade(x, y, s, fill = INK) {
  return `<path transform="translate(${x} ${y}) scale(${s})" d="M0 -30 C-10 -14 -30 -6 -30 8 C-30 20 -16 26 -4 18 L-10 32 H10 L4 18 C16 26 30 20 30 8 C30 -6 10 -14 0 -30Z" fill="${fill}" stroke="${INK}" stroke-width="3"/>`;
}

function card(x, y, angle, suit, fill = '#fff') {
  const mark =
    suit === 'heart'
      ? heart(0, 4, 0.8, COLORS.red)
      : suit === 'spade'
        ? spade(0, 0, 0.7)
        : diamond(0, 0);
  return `<g transform="translate(${x} ${y}) rotate(${angle})"><rect x="-34" y="-48" width="68" height="96" rx="10" fill="${fill}" stroke="${INK}" stroke-width="6"/>${mark}</g>`;
}

function diamond(x, y) {
  return `<path transform="translate(${x} ${y})" d="M0 -24 L18 0 L0 24 L-18 0Z" fill="${COLORS.red}" stroke="${INK}" stroke-width="4"/>`;
}

function star(x, y, s) {
  return `<path transform="translate(${x} ${y}) scale(${s})" d="M0 -24 L7 -8 L24 -7 L11 4 L15 22 L0 12 L-15 22 L-11 4 L-24 -7 L-7 -8Z" fill="#FFD54A" stroke="${INK}" stroke-width="4" stroke-linejoin="round"/>`;
}

/** What sits beside the face: drawn before (behind) or after (in front of) it. */
function prop(kind) {
  switch (kind) {
    case 'pointing':
      return {
        front: `<g transform="translate(398 410) rotate(-20)"><rect x="-26" y="-18" width="56" height="40" rx="18" fill="${SKIN}" stroke="${INK}" stroke-width="6"/><rect x="20" y="-14" width="58" height="18" rx="9" fill="${SKIN}" stroke="${INK}" stroke-width="6"/></g>${card(110, 430, -24, 'spade')}`,
      };
    case 'questions':
      return {
        front: `<text x="412" y="330" font-family="Lalezar" font-size="110" fill="${COLORS.gold}" stroke="${INK}" stroke-width="7" paint-order="stroke">?</text><text x="70" y="360" font-family="Lalezar" font-size="80" fill="${COLORS.gold}" stroke="${INK}" stroke-width="6" paint-order="stroke" transform="rotate(-14 90 330)">?</text>`,
      };
    case 'spade':
      return { front: spade(410, 418, 1.3) };
    case 'shock':
      return {
        front: `<path d="M120 300 l-30 -16 M116 340 l-36 0 M120 380 l-30 16 M392 300 l30 -16 M396 340 l36 0 M392 380 l30 16" stroke="${INK}" stroke-width="9" stroke-linecap="round"/>`,
      };
    case 'cards':
      return { front: `${card(400, 420, 16, 'spade')}${card(112, 420, -16, 'heart')}` };
    case 'arrows':
      return {
        front: `<path d="M418 440 V320 M392 346 L418 316 L444 346" fill="none" stroke="${COLORS.green}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/><path d="M94 300 V420 M68 394 L94 424 L120 394" fill="none" stroke="${COLORS.red}" stroke-width="16" stroke-linecap="round" stroke-linejoin="round"/>`,
      };
    case 'clock':
      return {
        front: `<g transform="translate(412 420)"><circle r="46" fill="#fff" stroke="${INK}" stroke-width="7"/><path d="M0 -28 V0 L20 12" fill="none" stroke="${INK}" stroke-width="7" stroke-linecap="round"/></g>`,
      };
    case 'thumb':
      return {
        front: `<g transform="translate(408 420)"><rect x="-34" y="-14" width="64" height="58" rx="16" fill="${SKIN}" stroke="${INK}" stroke-width="6"/><rect x="-26" y="-58" width="26" height="56" rx="13" fill="${SKIN}" stroke="${INK}" stroke-width="6"/></g>`,
      };
    case 'speed':
      return {
        back: `<path d="M40 330 h70 M24 370 h80 M44 410 h60" stroke="${INK}" stroke-width="10" stroke-linecap="round"/>`,
        front: `<g transform="translate(414 420)"><circle r="40" fill="#fff" stroke="${INK}" stroke-width="7"/><path d="M0 -24 V0 L18 -10" fill="none" stroke="${COLORS.red}" stroke-width="7" stroke-linecap="round"/></g>`,
      };
    case 'stars':
      return { front: `${star(110, 300, 1.4)}${star(410, 320, 1.1)}${star(420, 440, 0.9)}` };
    case 'heart':
      return { front: heart(410, 430, 1.8, COLORS.red) };
    case 'crown':
      return {
        front: `<g transform="translate(150 296) rotate(-24)"><path d="M-56 30 L-48 -30 L-22 0 L0 -42 L22 0 L48 -30 L56 30Z" fill="#FFD54A" stroke="${INK}" stroke-width="7" stroke-linejoin="round"/></g>${star(414, 330, 1)}${star(90, 420, 0.9)}`,
      };
    case 'cloud':
      return {
        front: `<g transform="translate(96 300)"><path d="M-40 10 a24 24 0 0 1 20 -36 a30 30 0 0 1 52 4 a22 22 0 0 1 10 40z" fill="#9AA7B4" stroke="${INK}" stroke-width="6"/><path d="M-20 26 l-6 16 M0 26 l-6 16 M20 26 l-6 16" stroke="#6EC6F0" stroke-width="7" stroke-linecap="round"/></g>`,
      };
    case 'card':
      return { front: `${card(408, 400, 18, 'diamond', '#fff')}${star(436, 330, 0.8)}` };
    case 'tea':
      return {
        front: `<g transform="translate(410 420)"><path d="M-30 -40 L-22 44 H22 L30 -40Z" fill="#C9662F" fill-opacity="0.85" stroke="${INK}" stroke-width="6" stroke-linejoin="round"/><path d="M-32 -40 H32" stroke="${INK}" stroke-width="6"/><path d="M-8 -54 q-8 -10 0 -20 M8 -54 q-8 -10 0 -20" fill="none" stroke="${INK}" stroke-width="4" stroke-linecap="round"/></g>`,
      };
    case 'fan':
      return {
        front: `${card(392, 430, -10, 'heart')}${card(420, 420, 8, 'spade')}${card(446, 420, 26, 'diamond')}`,
      };
    default:
      return {};
  }
}

function face({ eyes: e, brows: b, mouth: m, mustache, blush }) {
  return [
    `<circle cx="${CX}" cy="${CY}" r="${R}" fill="${SKIN}" stroke="${INK}" stroke-width="10"/>`,
    blush
      ? `<ellipse cx="${CX - 70}" cy="${CY + 26}" rx="20" ry="12" fill="#F08A7E" opacity="0.7"/><ellipse cx="${CX + 70}" cy="${CY + 26}" rx="20" ry="12" fill="#F08A7E" opacity="0.7"/>`
      : '',
    brows(b),
    eyes(e),
    mustache
      ? `<path d="M${CX} ${CY + 30} q-30 -14 -62 8 q30 4 62 -4 q32 8 62 4 q-32 -22 -62 -8z" fill="${INK}"/>`
      : '',
    mouth(m),
  ].join('');
}

/** The speech bubble and its phrase, sized so the longest phrase fits. */
function bubble(text, color) {
  const size = Math.min(116, Math.floor(1060 / Math.max(text.length, 4)));
  return `<path d="M60 26 H452 a40 40 0 0 1 40 40 V176 a40 40 0 0 1 -40 40 H300 L262 258 L254 216 H60 a40 40 0 0 1 -40 -40 V66 a40 40 0 0 1 40 -40Z" fill="${COLORS[color]}" stroke="${INK}" stroke-width="10" stroke-linejoin="round"/><text x="256" y="${126 + size * 0.36}" font-family="Lalezar" font-size="${size}" text-anchor="middle" fill="#fff" stroke="${INK}" stroke-width="9" stroke-linejoin="round" paint-order="stroke">${text}</text>`;
}

function svg({ text, color, face: f, prop: p }) {
  const { back = '', front = '' } = prop(p);
  const art = `${back}${face(f)}${front}${bubble(text, color)}`;
  // A white die-cut edge around the whole drawing, like a printed sticker.
  return `<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512">
<defs><filter id="edge" x="-10%" y="-10%" width="120%" height="120%"><feMorphology in="SourceAlpha" operator="dilate" radius="9" result="thick"/><feFlood flood-color="#fff"/><feComposite in2="thick" operator="in" result="outline"/><feMerge><feMergeNode in="outline"/><feMergeNode in="SourceGraphic"/></feMerge></filter></defs>
<g filter="url(#edge)">${art}</g>
</svg>
`;
}

const out = join(root, 'apps/mobile/assets/stickers');
mkdirSync(join(out, 'src'), { recursive: true });
for (const sticker of STICKERS) {
  const source = svg(sticker);
  writeFileSync(join(out, 'src', `${sticker.key}.svg`), source);
  await sharp(Buffer.from(source))
    .resize(256, 256)
    .webp({ quality: 90, alphaQuality: 100 })
    .toFile(join(out, `${sticker.key}.webp`));
}
console.log(`Rendered ${String(STICKERS.length)} stickers into ${out}`);
