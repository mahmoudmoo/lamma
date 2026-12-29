# Lamma — Engineering Standards

These rules apply to **every** Linear issue and every pull request. An issue is not done until everything here that applies to it is true. If an issue's own "Definition of Done" is stricter, the issue wins.

---

## 1. Product in one paragraph

Lamma (لمّة — Arabic for both "a trick" in cards and "a get-together of friends") lets a group of friends play **Estimation** (the Egyptian trick-taking card game) on their phones. You sign up with **Google or email + password**, pick a unique **username** and a **profile picture**, search for friends by username and add them. One player opens a **room**, invites friends, and empty seats are filled by **bots**, so 1–4 humans can play. The moment a match starts, the four seats share a **voice call** (mute your mic, or mute the call), a **text chat** and **stickers** (a built-in pack of comic reactions plus stickers the group uploads). Dealing is **fair and provably random**: the server shuffles one 52-card deck with a CSPRNG, each player receives exactly 13 cards and only ever sees their own hand. Everything is bilingual: **Arabic (RTL) and English**.

- **Rules of the game:** [GAME_RULES.md](GAME_RULES.md) — the single source of truth for bidding, play and scoring. The engine implements it exactly; every rule has a test. This file covers Estimation; **each game has its own rules file**: Tarneeb is [TARNEEB_RULES.md](TARNEEB_RULES.md).
- **Approved UI prototype (source of truth for UI):** https://claude.ai/artifact/VsA6oajkMsWv4sK8LA1jeC — screen ids, tokens and the source (`docs/design/prototype/*.dc.html`) are in [design/README.md](design/README.md).
- **Sister projects:** Mawid (`mahmoudmoo/mawid`, local `C:\Users\mahmo\Projects\mawid`) — Flutter app, NestJS API, auth with Google, CI, Flutter test harness. Lamma **reuses its foundations**. Copy and adapt — don't reinvent — and keep the same quality bar.

---

## 2. Tech stack (fixed — do not swap without an ADR)

| Area              | Choice                                                                                                                                                                                                 |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Monorepo          | pnpm 9 workspaces + Turborepo, Node.js 22 LTS, TypeScript `strict: true` everywhere                                                                                                                    |
| API + realtime    | NestJS (`apps/api`): REST for accounts/friends/rooms/uploads, **Socket.IO gateway** for presence, lobby, game, chat and stickers. Prisma ORM, PostgreSQL 16                                            |
| Game engine       | `packages/engine` — pure TypeScript, no I/O, no Nest: deck, deal, bidding, estimation, tricks, scoring, bots. Deterministic given an injected RNG                                                       |
| Shared contracts  | `packages/shared` — Zod schemas for REST bodies **and every socket event payload**; the Flutter app mirrors them in typed Dart models (`freezed` + `json_serializable`)                                 |
| Voice             | **LiveKit** (LiveKit Cloud). The API mints short-lived room tokens; the app uses `livekit_client`. Behind a `VoiceProvider` interface with a fake for tests                                            |
| Images            | Avatars and custom stickers stored in **Vercel Blob** behind a `StorageProvider` interface (fake in tests). Images resized/re-encoded server-side (`sharp`), EXIF stripped                              |
| Mobile            | Flutter 3.29+ / Dart 3.7 (`apps/mobile`): Riverpod, go_router, dio, `socket_io_client`, `livekit_client`, `flutter_localizations` + ARB (ar/en), `flutter_secure_storage`, `google_sign_in`, `image_picker`. Targets: **Android** (APK) and **web** (live demo + E2E) |
| Unit tests        | Jest (API, engine), `flutter_test` + `mocktail` (mobile)                                                                                                                                               |
| Integration tests | Jest + Supertest + `socket.io-client` + Testcontainers (`postgres:16`)                                                                                                                                 |
| E2E tests         | Flutter `integration_test` on Chrome against the real API + Postgres (voice and storage = fakes); multi-client game journeys driven by scripted socket clients                                         |
| CI/CD             | GitHub Actions. API → **Render** (long-lived Node service; WebSockets need it — Vercel functions can't hold sockets). DB → **Neon**. Flutter web → Vercel (static). APK → GitHub Releases              |

## 3. Repository layout

```
apps/
  api/        NestJS API + Socket.IO gateways   (src/<module>/{*.controller,*.gateway,*.service,*.repository,*.module,dto}.ts)
  mobile/     Flutter app (lib/{app,core,features/<feature>/{data,domain,presentation}}, test/, integration_test/)
packages/
  engine/     Rules engine + bots (pure TS): src/core (shared), src/contract (what a game implements), one folder per game
  shared/     Zod schemas (REST + socket events), shared types, constants
  config/     Shared ESLint, Prettier, tsconfig presets
docs/
  ENGINEERING.md, GAME_RULES.md, TARNEEB_RULES.md, ARCHITECTURE.md, design/*.png, adr/*.md
```

- **API module pattern:** `controller` (HTTP only) / `gateway` (socket I/O only) → `service` (business logic) → `repository` (the only layer that touches Prisma) → `dto` (Zod schemas from `packages/shared`).
- **Game authority:** the server owns the game. Clients send **intents** (`bid`, `estimate`, `playCard`); the server validates them with the engine and broadcasts **per-seat views** (your hand + public state). A client never receives another player's cards or the deck.
- **Flutter feature pattern:** `data/` (dio / socket client + DTOs + repository implementation) → `domain/` (models, repository interfaces) → `presentation/` (screens, widgets, Riverpod notifiers). Widgets never call dio or the socket directly.
- `apps/mobile` is **not** a pnpm workspace package; root scripts call Flutter through `pnpm mobile:*` wrappers.

---

## 4. Git workflow

1. **One Linear issue = one branch = one PR.** Branch name = Linear's suggested branch name.
2. `main` is protected: no direct pushes, PR required, **all CI checks must pass**, branch up to date, squash merge.
3. **Commits:** Conventional Commits, enforced by commitlint + Husky. Scopes: `api`, `mobile`, `engine`, `db`, `auth`, `friends`, `rooms`, `game`, `chat`, `voice`, `stickers`, `ci`, `deploy`, `docs`, `repo` (+ `deps` for Dependabot).
4. **PR title** = Conventional Commit + Linear ID: `feat(engine): add bidding and estimation phases [LAM-55]`.
5. Aim for < 600 changed lines (excluding lockfiles, generated Dart files `*.g.dart` / `*.freezed.dart`, l10n output and binary assets). Split if bigger.

## 5. Pull request description (`.github/pull_request_template.md`)

```md
## Summary

What this PR does and why, in 2–4 sentences. Closes LAM-XX.

## Changes

- Engine: …
- Backend / realtime: …
- Mobile: …
- Database / migrations: …
- Infra / CI: …

## Screenshots (required for any UI change)

| Prototype | Implementation (EN) | Implementation (AR / RTL) |
| --------- | ------------------- | ------------------------- |

## How to test

1. `pnpm i && pnpm db:up && pnpm dev` (and `pnpm mobile:run:web` for the app)
2. Steps a reviewer can follow, with expected results.

## Tests added

- Unit: …
- Integration: …
- E2E: …
- Coverage: engine __% · api __% · mobile __%

## Security & fairness considerations

Auth, hidden information (hands never leak), input validation, rate limits, uploads, secrets touched by this PR — or "None".

## Checklist

- [ ] Every item in the issue's Definition of Done is met
- [ ] CI is green (lint, typecheck, unit, integration, mobile, build, security)
- [ ] No `console.log` / `print`, commented-out code, `any` / `dynamic` without reason, or TODO without a Linear issue
- [ ] Both languages (ar/en) and RTL checked for UI changes
- [ ] Docs / README / .env.example updated if behaviour or config changed
```

## 6. Code comments

- Comment **why**, not what. Every exported service method, gateway handler, engine function, notifier and non-obvious function gets a short doc comment (TSDoc / `///`).
- Security-, fairness- and integrity-relevant decisions (shuffle RNG, per-seat views, turn validation, token handling, upload validation) **must** have a comment naming the threat or failure they prevent.
- Engine code cites the rule it implements: `// GAME_RULES §4.3 — last estimator cannot make the total 13`.
- No commented-out code. A TODO must reference a Linear issue: `// TODO(LAM-70): …`.

---

## 7. Testing policy (non-negotiable)

**Every file with logic has a test file next to it** (`foo.service.ts` → `foo.service.spec.ts`; `lib/features/game/data/game_repository.dart` → `test/features/game/data/game_repository_test.dart`).

| What                     | Minimum tests                                                                                                                                                                                                                                                      |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Engine**               | Pure unit tests for **every rule in GAME_RULES.md** (one `describe` per section), illegal moves rejected with a typed error, full scripted rounds with known scores, and **property tests** (`fast-check`): any legal sequence keeps 52 unique cards, 13 per hand, 13 tricks, scores consistent. Coverage ≥ 95 % lines / 90 % branches. |
| **Shuffle fairness**     | Unit: deck always 52 unique cards; RNG is `crypto` (injected for tests); statistical test (fixed seed set, χ² on card-position distribution over 100 000 shuffles) runs in CI; commit-reveal hash verifies.                                                       |
| **Bots**                 | Unit: bot only receives its seat view (type-level and runtime), always returns a legal move, bids/estimates within rules, deterministic for a seeded RNG; a 1 000-game bot-vs-bot simulation finishes without errors.                                              |
| **Controllers**          | Unit: right service call with validated input; error → HTTP code mapping. Integration (Supertest): happy path + 400 + 401 + 403/404 (other user's resource) for every endpoint.                                                                                    |
| **Gateways**             | Integration with real `socket.io-client`s against the running app: auth on connect (reject missing/expired token), payload validation, **a client never receives another seat's hand**, out-of-turn and illegal intents rejected, reconnect restores the view.     |
| **Services**             | Unit with mocked repositories/providers: every branch, every thrown error.                                                                                                                                                                                         |
| **Repositories**         | Integration against real Postgres (Testcontainers): queries, scoping, constraint violations mapped to domain errors.                                                                                                                                              |
| **Flutter**              | Widget tests for every screen in **en and ar** (assert `Directionality` is RTL for ar), interactions, loading/empty/error states, form validation; unit tests for every repository and notifier (dio/socket mocked).                                                |
| **E2E**                  | Each user-facing issue adds or extends a journey in `apps/mobile/integration_test` (Chrome, against the real API; voice/storage fakes). Game journeys: one Flutter client + scripted socket clients/bots play a full round.                                        |

- **Coverage gates (CI fails below):** `packages/engine` ≥ 95 % lines; `apps/api` ≥ 85 % lines / 80 % branches; `apps/mobile` ≥ 80 % lines on `lib/**` (excluding generated files and `main.dart`).
- Deterministic tests only: no real network, no real LiveKit, no real Google sign-in, no real blob storage, no sleeps (fake timers / `fakeAsync`), seeded RNG and fixed clock injected where they matter.
- A bug-fix PR starts with a failing test that reproduces the bug.

## 8. CI pipeline (GitHub Actions — all required for merge)

Runs on every PR and on `main`:

1. `install` — pnpm store + Turborepo cache; Flutter SDK cache (`subosito/flutter-action`, pinned version).
2. `lint` — ESLint (+ `eslint-plugin-security`) + Prettier check + ARB key parity check.
3. `typecheck` — `tsc --noEmit` in every TS workspace.
4. `unit` — Jest with coverage thresholds (engine, api, shared); coverage uploaded as an artifact.
5. `integration` — API + gateway integration tests against Testcontainers Postgres.
6. `mobile` — `flutter analyze` (very_good_analysis, zero warnings) → `dart format --set-exit-if-changed` → `flutter test --coverage` (gate) → `integration_test` on Chrome against the API started in the job.
7. `build` — production build of API, Flutter web and a release APK (artifact).
8. `security` — `pnpm audit --audit-level=high`, gitleaks, CodeQL (JS/TS).
9. `pr-title` — Conventional Commit + `[LAM-n]` check.

Dependabot: npm, pub and GitHub Actions, weekly; majors grouped and reviewed by hand.

## 9. CD (deploy on merge to `main`)

- **API** on Render (web service, Docker or native Node, region Frankfurt next to Neon). Deploy is triggered from `.github/workflows/deploy.yml` (deploy hook) only after CI succeeds on `main`: `prisma migrate deploy` against Neon (direct URL) → trigger Render deploy → poll `GET /health` until it reports the merge SHA (fail after 10 min).
- **Flutter web** → Vercel project `lamma-app` (static), deployed by the same workflow.
- **APK** attached to a rolling GitHub Release `latest` on every merge (release-signed once LAM-66 lands).
- **Single API instance** (v1): live games are held in memory and **snapshotted to Postgres after every move**, so a restart restores every game. Scaling out later needs the Socket.IO Redis adapter (ADR when needed).
- **Secrets** live only in GitHub Actions secrets / Render / Vercel env — never in the repo. `.env.example` documents every variable; `docs/deploy.md` lists where each is set.

---

## 10. Security & fairness baseline (applies to every issue)

- **Auth:** passwords hashed with **argon2id**. Access token = JWT, 15 min. Refresh token = opaque, 30 days, stored **hashed**, rotated on every use, reuse detection revokes the family, revoked on logout. App sends `Authorization: Bearer`; refresh token in `flutter_secure_storage`.
- **Google sign-in:** the client sends a Google **ID token**; the API verifies signature, `iss`, `aud` (our client IDs only), `exp` and `email_verified` with `google-auth-library`, then creates or links the account via `AuthIdentity(provider, subject)`. Never trust an email or name sent by the client.
- **Sockets:** the access token is checked in the Socket.IO handshake and on every reconnect; the user id comes from the token, never from an event payload. Every event payload is validated with its Zod schema; unknown events are ignored. Per-socket rate limits (chat 10/10 s, stickers 5/10 s, game intents 5/s).
- **Hidden information:** the server sends each seat **only** its own hand. Bots get the same seat view as humans (they cannot peek). Logs never contain hands or the deck.
- **Fair dealing:** Fisher–Yates with `crypto.randomInt` (never `Math.random`). Before a round the server publishes `sha256(deckOrder + salt)`; after the round it reveals `deckOrder + salt` so any client can verify the deal was fixed before bidding. One deck, 52 unique cards, 13 per seat, dealer rotates.
- **Rooms:** only room members receive room events; only friends (or holders of the room's invite code) can join; the host can kick before the match starts. Voice tokens are minted per room member, expire in 1 h, and grant publish/subscribe to that room only.
- **Usernames:** 3–20 chars `[a-z0-9_.]`, case-insensitive unique, reserved words blocked. Search returns public profile fields only (username, display name, avatar).
- **Uploads:** images only (JPEG/PNG/WebP/GIF), ≤ 2 MB, type checked by magic bytes, re-encoded with `sharp` (EXIF stripped), avatars 256 px, stickers ≤ 512 px. Per-user quota (50 custom stickers). Owner/group can delete.
- **Validation:** every body, query, param and socket payload validated with Zod; unknown keys stripped.
- **HTTP hardening:** Helmet, strict CORS allow-list (Flutter web origin), `@nestjs/throttler` (auth 5/min/IP; search 30/min/user; uploads 10/min/user).
- **Data & logs:** no PII in logs (emails masked); structured logs with request id; errors return a generic message + request id, never stack traces.
- **Secrets:** gitleaks in CI; `.env*`, `key.properties`, `*.jks`, `google-services.json` git-ignored.

## 11. UI rules

- Match the prototype (`docs/design/`): layout, spacing, hierarchy, copy. Deviations need a note + screenshot in the PR.
- Every string from ARB files (`lib/l10n/app_en.arb`, `app_ar.arb`); use `EdgeInsetsDirectional`, `AlignmentDirectional`, `PositionedDirectional` — never left/right; directional icons flip in RTL. **Exception:** the card table's seat positions are relative to *you* (you are always at the bottom), not to text direction.
- `Semantics` labels on icon-only buttons (mic, mute call, stickers, chat); 48 dp touch targets; text scales to 1.3× without overflow.
- Every data view has loading (skeleton), empty and error (with retry) states. The game table shows connection state (reconnecting banner) and each seat's voice state (speaking ring, muted icon).
- Mobile tested at 360×800 and 412×915, portrait. Each movement ≤ 300 ms, and all of them respect "reduce motion". **Exception:** the paper that falls for the winners at the end of a match takes about 2 s (`MatchEndTimes.paper`, LAM-83): it is behind the results, stays clear of the text and buttons that stand straight on the table, and nothing waits for it.

## 12. Global Definition of Done (in addition to each issue's own DoD)

- [ ] Acceptance criteria met and demonstrated in the PR.
- [ ] Tests per §7 written and passing; coverage gates pass.
- [ ] CI fully green; PR description complete per §5.
- [ ] UI matches the prototype in **en** and **ar/RTL** (checked in the Flutter web build in Chrome at phone size).
- [ ] Security & fairness baseline §10 respected; hidden-information and auth tested for every new event/endpoint.
- [ ] No new lint warnings, no `any`/unjustified `dynamic`, no `console.log`/`print`.
- [ ] Docs / `.env.example` / README updated where relevant.
- [ ] Merged to `main` and **deployed**; the feature works on the live URLs.
