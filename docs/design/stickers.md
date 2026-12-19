# Stickers: the built-in pack "قفشات لمّة" (LAM-65)

Sixteen original stickers with Egyptian card-table humour. Each one is a round face with an
expression, a prop (cards, suits, a clock, a glass of tea…) and the phrase in a speech bubble.

## License

Own work, drawn for Lamma. MIT, like the rest of the repository. Nothing is copied from WhatsApp
or any other app or game. Players' own stickers are pictures they upload themselves.

## Files

- Sources: `apps/mobile/assets/stickers/src/<key>.svg`
- In the app: `apps/mobile/assets/stickers/<key>.webp` (256 × 256)
- Drawn by `node scripts/render-stickers.mjs`, which writes both. The phrases use the Lalezar font
  from `apps/mobile/assets/fonts` (SIL OFL 1.1); install it for fontconfig before rendering.
- The ids are fixed: `BUILT_IN_STICKERS` in `packages/shared/src/stickers.ts`, inserted by the
  migration `20261218233000_stickers`.

## The pack, in the app's order

| #   | Key               | Phrase       | In English                 |
| --- | ----------------- | ------------ | -------------------------- |
| 1   | `sahbak-baak`     | صاحبك باعك   | Your partner sold you out  |
| 2   | `el-tarneeb-fein` | الطرنيب فين؟ | Where's the trump?         |
| 3   | `dash-ya-moallem` | داش يا معلم  | Dash, boss                 |
| 4   | `eh-el-leab-dah`  | إيه اللعب ده | What kind of play is this? |
| 5   | `with`            | ويذ!         | With!                      |
| 6   | `over-wala-under` | أوفر ولا أندر؟ | Over or under?           |
| 7   | `mestanni-eh`     | مستني إيه؟   | What are you waiting for?  |
| 8   | `khallik-gamed`   | خلّيك جامد   | Stay strong                |
| 9   | `yalla-besoraa`   | يلا بسرعة    | Hurry up                   |
| 10  | `laaba-helwa`     | لعبة حلوة    | Nice play                  |
| 11  | `maalesh`         | معلش         | Never mind                 |
| 12  | `kasbaneen`       | كسبانين      | We're winning              |
| 13  | `hazz-wehesh`     | حظ وحش       | Bad luck                   |
| 14  | `akhadtaha`       | أخدتها!      | Got it!                    |
| 15  | `sabrak-alayya`   | صبرك عليا    | Give me a moment           |
| 16  | `el-kotsheena`    | الكتشينة     | The cards                  |

## Custom stickers

`POST /stickers` takes a PNG, WebP or GIF of at most 2 MB and stores it as a WebP of at most 512 px
a side (an animated GIF stays animated; EXIF and anything else but the pixels is dropped). A player
keeps at most 50. The app frames a still picture in a square before it uploads it; a GIF goes up as
it is. Friends see each other's stickers and can send them, or save a copy from the chat.
