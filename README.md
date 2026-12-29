# Lamma — لمّة

Play **Estimation** and **Tarneeb**, two trick-taking card games, with friends on your phone. Open a
room, invite friends, and bots fill the empty seats. Dealing is fair and provably random: the server
shuffles one deck with a CSPRNG, commits to it before bidding, and every player only ever sees their
own hand. Matches come with voice, text chat and stickers, in **Arabic (RTL) and English**.

> Status: the game is feature complete (rooms, bots, the full rules of both games, voice, chat,
> stickers, house rules, match history) and waits for its first deploy. Product rules:
> [docs/GAME_RULES.md](docs/GAME_RULES.md) (Estimation) and
> [docs/TARNEEB_RULES.md](docs/TARNEEB_RULES.md). Engineering standards:
> [docs/ENGINEERING.md](docs/ENGINEERING.md). Security review: [docs/SECURITY.md](docs/SECURITY.md).

**Live:** the web app, the API and the Android APK get their links here after the first deploy
([docs/deploy.md](docs/deploy.md)).

## Features

- **Rooms with friends:** add friends by username, see who is online, open a room and invite them
  or share a six-character code. Empty seats take easy or normal bots.
- **Tarneeb:** two teams with partners facing each other, bids of a number and a trump suit, and the
  first team to 31 wins.
- **Estimation, the whole game:** calls, Dash Call, With, estimations, the risk rule, trumps and
  scoring, 18 rounds.
- **At every table:** a turn clock (a bot plays for you when it runs out) and reconnects that pick up
  where you were.
- **House rules:** before the start, the host can change the rounds, the minimum call, Dash Call,
  the turn time and the scoring; everyone sees the rules of the match they are in.
- **Talk while you play:** voice through LiveKit with mic and call mute, text chat with quick
  phrases, and stickers (a built-in pack plus your own, made from a photo).
- **After the match:** results with places, a rematch in one tap, and the full history of every
  match, round by round.
- **Arabic and English:** right-to-left layout in Arabic, both languages everywhere.

## Screenshots

|         | English                                                                                      | العربية                                                                                     |
| ------- | -------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------- |
| Home    | <img src="docs/screenshots/lam-84/home-en-360.jpg" width="220" alt="Home">                   | <img src="docs/screenshots/lam-84/home-ar-360.jpg" width="220" alt="الرئيسية">              |
| Room    | <img src="docs/screenshots/lam-60/lobby-en.png" width="220" alt="Room lobby">                | <img src="docs/screenshots/lam-60/lobby-ar.png" width="220" alt="الأوضة">                   |
| Table   | <img src="docs/screenshots/lam-84/estimation-table-en-360.jpg" width="220" alt="Game table"> | <img src="docs/screenshots/lam-84/tarneeb-table-ar-360.jpg" width="220" alt="الترابيزة">    |
| Results | <img src="docs/screenshots/lam-84/estimation-results-en-360.jpg" width="220" alt="Results">  | <img src="docs/screenshots/lam-84/estimation-results-ar-360.jpg" width="220" alt="النتيجة"> |

More, per feature, in [docs/screenshots](docs/screenshots).

## How fairness works

Nobody can see another player's cards, and nobody, not even the server, can change the deal once
calling starts:

1. **One shuffle on the server.** The server shuffles one deck with a cryptographic random number
   generator and deals 13 cards to each seat.
2. **A sealed promise first.** Before anyone calls, every player gets a fingerprint of the deck:
   `sha256(deck order + a random 32-byte salt)`. The fingerprint reveals nothing about the cards,
   but only that exact deck and salt produce it.
3. **Each player sees only their own hand.** The server sends every seat its own view; other
   hands, the deck and the salt never leave the server during the round. Bots get the same view as
   people.
4. **Open the seal after the round.** The server reveals the deck order and the salt, and the app
   recomputes the fingerprint. If anything changed, the round shows as not matching its code.

The byte format is in [GAME_RULES.md](docs/GAME_RULES.md) and the threats it answers are in
[SECURITY.md](docs/SECURITY.md).

## Architecture

```mermaid
flowchart LR
    app["Flutter app<br/>Android + web"] -- "REST (HTTPS)" --> api
    app -- "Socket.IO<br/>rooms, match, chat, presence" --> api
    app -- "WebRTC audio" --> livekit["LiveKit Cloud"]
    api["NestJS API<br/>gateways + engine + bots"] -- Prisma --> db[("PostgreSQL 16<br/>Neon")]
    api -- "voice tokens" --> livekit
    api -- "pictures, stickers" --> blob["Vercel Blob"]
    api -- "ID token check" --> google["Google sign-in"]
```

The rules engine (`packages/engine`) is pure TypeScript with no I/O, so the server, the bots and
the tests run the same code. The data model and the realtime events are in
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Stack

| Area             | Choice                                                                        |
| ---------------- | ----------------------------------------------------------------------------- |
| Monorepo         | pnpm 9 workspaces + Turborepo, Node.js 22, TypeScript `strict`                |
| API + realtime   | NestJS (`apps/api`), Socket.IO gateways, Prisma + PostgreSQL 16 (from LAM-45) |
| Game engine      | `packages/engine` — pure TypeScript, deterministic with an injected RNG       |
| Shared contracts | `packages/shared` — Zod schemas for REST bodies and socket events             |
| Mobile           | Flutter (`apps/mobile`): Android + web                                        |
| Voice            | LiveKit                                                                       |
| Hosting          | API on Railway (Docker, WebSockets), DB on Neon, Flutter web on Vercel        |

## Repository layout

```
apps/api          NestJS API + Socket.IO gateways
packages/engine   Rules engine + bots: shared core, game contract, Estimation, Tarneeb
packages/shared   Zod schemas, shared types and error codes
packages/config   ESLint, Prettier and tsconfig presets
docs/             Engineering standards, architecture (ERD), game rules, design, ADRs
```

## Getting started

Requirements: Node.js 22 (`.nvmrc`), pnpm 9 (`corepack enable`), Docker (local Postgres and the
integration tests).

```sh
pnpm install
pnpm db:up          # Postgres 16 in Docker on localhost:5442
pnpm db:migrate     # apply the committed migrations
pnpm db:seed        # demo users, friendships, built-in sticker pack (idempotent)
pnpm dev            # API on http://localhost:4000 — try GET /health
```

The API reads `.env` (repo root or `apps/api`) and falls back to the documented `.env.example`
outside production, so a fresh clone runs without setup. Every variable is listed in
[.env.example](.env.example).

### Google sign-in (optional)

"Continue with Google" needs OAuth client ids from Google Cloud. Without them the API answers
`POST /auth/google` with 503 `GOOGLE_SIGN_IN_DISABLED` and the app shows the button disabled with
the reason, while email sign-in keeps working. Tests never call Google (a fake verifier is used).

1. Google Cloud console → **APIs & Services → OAuth consent screen**: app name "Lamma", External,
   support email, and add yourself as a test user while the app is in testing.
2. **Credentials → Create credentials → OAuth client ID → Web application**. Authorized JavaScript
   origins: `http://localhost:5000` (`pnpm mobile:run:web`) and the deployed web origin. This is
   the **web client id**.
3. **Create credentials → OAuth client ID → Android**: package name `com.mahmoudmoo.lamma` and the
   SHA-1 of the signing key: debug key `keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android -keypass android`
   (`~/.android/debug.keystore` on macOS/Linux); add a second Android client for the release
   key's SHA-1 later. The app never uses this id directly: Google matches the APK by package +
   SHA-1.
4. Put the ids where they are read (public identifiers, not secrets):
   - API: `GOOGLE_CLIENT_IDS=<web id>,<android id>` in `.env` locally and in Railway.
   - App: `GOOGLE_WEB_CLIENT_ID=<web id>` in the environment of `pnpm mobile:*` (forwarded as
     `--dart-define`), and as a GitHub Actions secret for the deploy builds. On Android it is the
     `serverClientId`, the audience of the ID token the API verifies.

## Scripts

| Script                    | What it does                                                                                                  |
| ------------------------- | ------------------------------------------------------------------------------------------------------------- |
| `pnpm dev`                | Run the API in watch mode                                                                                     |
| `pnpm build`              | Build every package                                                                                           |
| `pnpm lint`               | ESLint (`eslint-plugin-security`), Prettier, ARB key parity                                                   |
| `pnpm typecheck`          | `tsc --noEmit` in every workspace                                                                             |
| `pnpm test`               | Unit tests with coverage gates (engine ≥ 95 %, API ≥ 85 % lines)                                              |
| `pnpm test:integration`   | API integration tests (Supertest, Socket.IO, Testcontainers PG)                                               |
| `pnpm format`             | Format with Prettier                                                                                          |
| `pnpm db:up` / `:down`    | Start / stop the dev Postgres (`docker-compose.yml`)                                                          |
| `pnpm db:migrate`         | Apply migrations (`prisma migrate deploy`)                                                                    |
| `pnpm db:migrate:dev`     | Create a migration from `apps/api/prisma/schema.prisma`                                                       |
| `pnpm db:seed`            | Seed the demo data                                                                                            |
| `pnpm db:studio`          | Prisma Studio                                                                                                 |
| `pnpm db:test:up`         | Fixed-port test Postgres (optional, see `TEST_DATABASE_URL`)                                                  |
| `pnpm mobile:gen`         | gen-l10n + build_runner (generated files are committed)                                                       |
| `pnpm mobile:analyze`     | `flutter analyze` (very_good_analysis, zero issues)                                                           |
| `pnpm mobile:format`      | `dart format --set-exit-if-changed` (100 columns)                                                             |
| `pnpm mobile:test`        | Flutter tests with coverage gate (≥ 80 % lines on `lib/**`)                                                   |
| `pnpm mobile:integration` | Chrome journeys (`flutter drive`) against the built API + `db-test`; needs chromedriver (`CHROMEDRIVER_PATH`) |
| `pnpm mobile:run:web`     | Flutter web dev server on http://localhost:5000 (`API_URL` env)                                               |
| `pnpm mobile:build:*`     | `build:web` (release) and `build:apk` (debug APK)                                                             |

Commits follow [Conventional Commits](https://www.conventionalcommits.org) with the scopes of
Engineering Standards §4; a Husky hook enforces it.

## Architecture decisions

See [docs/adr](docs/adr).

## License

[MIT](LICENSE)
