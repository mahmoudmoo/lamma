# Lamma — لمّة

Play **Estimation** (the Egyptian trick-taking card game) with friends on your phone. Open a room,
invite friends, and bots fill the empty seats. Dealing is fair and provably random: the server
shuffles one deck with a CSPRNG, commits to it before bidding, and every player only ever sees their
own hand. Matches come with voice, text chat and stickers, in **Arabic (RTL) and English**.

> Status: foundation (milestone M0). Product rules: [docs/GAME_RULES.md](docs/GAME_RULES.md).
> Engineering standards: [docs/ENGINEERING.md](docs/ENGINEERING.md).
> CI gates and branch protection: [docs/ci.md](docs/ci.md).

## Stack

| Area             | Choice                                                                        |
| ---------------- | ----------------------------------------------------------------------------- |
| Monorepo         | pnpm 9 workspaces + Turborepo, Node.js 22, TypeScript `strict`                |
| API + realtime   | NestJS (`apps/api`), Socket.IO gateways, Prisma + PostgreSQL 16 (from LAM-45) |
| Game engine      | `packages/engine` — pure TypeScript, deterministic with an injected RNG       |
| Shared contracts | `packages/shared` — Zod schemas for REST bodies and socket events             |
| Mobile           | Flutter (`apps/mobile`): Android + web                                        |
| Voice            | LiveKit                                                                       |
| Hosting          | API on Render (WebSockets), DB on Neon, Flutter web on Vercel                 |

## Repository layout

```
apps/api          NestJS API + Socket.IO gateways
packages/engine   Estimation rules engine + bots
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
