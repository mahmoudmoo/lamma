# Lamma — approved UI prototype

**Source of truth for UI:** https://claude.ai/artifact/VsA6oajkMsWv4sK8LA1jeC (approved 2026-12-18).

The prototype is drawn in Arabic (RTL). English uses the same layouts mirrored (LTR), except the card
table, where seats stay relative to the player (you are always at the bottom).

`prototype/*.dc.html` is the prototype's own source: use it for exact copy, colors, sizes and spacing.

| Screen id          | File                   | Used by        |
| ------------------ | ---------------------- | -------------- |
| `m-signin`         | `Main.dc.html`         | LAM-49, LAM-48 |
| `m-onboarding`     | `Onboarding.dc.html`   | LAM-49         |
| `m-profile`        | `Profile.dc.html`      | LAM-50         |
| `m-home`           | `Home.dc.html`         | replaced (LAM-80) |
| `m-friends`        | `Friends.dc.html`      | LAM-52         |
| `m-lobby`          | `Lobby.dc.html`        | LAM-60         |
| `m-table-call`     | `TableCall.dc.html`    | LAM-61         |
| `m-table-play`     | `TablePlay.dc.html`    | LAM-61, LAM-64 |
| `m-table-stickers` | `TableStickers.dc.html`| LAM-65         |
| `m-table-chat`     | `TableChat.dc.html`    | LAM-63         |
| `m-round-score`    | `RoundScore.dc.html`   | removed (LAM-81) |
| `m-results`        | `Results.dc.html`      | LAM-62         |

## Tokens

- Ground `#F5F1E8`, surface `#FFFFFF`, ink `#1B1F1D`, muted `#5B635F`, line `#E3DDD0`
- Felt `#0F5A43`, felt dark `#0B4635`, felt light `#136B50`, gold `#E2A33B`, red suit `#C2332B`, success `#0F7A4F`
- Fonts: IBM Plex Sans Arabic (UI), Lalezar (logo and stickers only), Inter for Latin
- Radii: 12–16 px controls and cards, 24 px sheets; touch targets ≥ 44 px

## Later previews

[look-and-motion/](look-and-motion/README.md) holds the approved previews of M8: the table looks, the
dark home screen, the scores beside the players and the motion. The app has looked like that since
LAM-84, and those previews win over the prototype where they differ:

- `m-home`: the dark table with a card per game replaced the light page and its play card.
- `m-table-*`: each player picks one of ten looks, and every seat has its score beside it.
- `m-round-score`: there is no screen after a round. The points show at the seats, and the strip
  pulled down from the top has the earlier rounds.
- `m-results`: the results stand on the player's own table look.
