# CLAUDE.md

Guidance for AI coding agents (and humans) working in this repository.

## Read first

- **[docs/ENGINEERING.md](docs/ENGINEERING.md)** is the source of truth: stack, repo layout, Git
  workflow, PR template, testing policy (§7), CI (§8), security & fairness baseline (§10), UI rules
  (§11) and the global Definition of Done (§12). If anything here disagrees with it, ENGINEERING.md
  wins.
- Each game has its own rules file, the source of truth for that game:
  **[docs/GAME_RULES.md](docs/GAME_RULES.md)** for Estimation and
  **[docs/TARNEEB_RULES.md](docs/TARNEEB_RULES.md)** for Tarneeb. Engine code cites the sections
  (`// GAME_RULES §4.3 — …`, `// TARNEEB_RULES §3.2 — …`) and every section has tests.
- The approved UI is the prototype (https://claude.ai/artifact/VsA6oajkMsWv4sK8LA1jeC); its source
  and tokens live in `docs/design/`.

## Layout

- `apps/api` — NestJS API + Socket.IO gateways · `apps/mobile` — Flutter app (not a pnpm workspace,
  use `pnpm mobile:*`)
- `packages/engine` — pure-TS rules engine and bots (no I/O): `src/core` is shared by every game,
  `src/contract` is what a game implements, one folder per game · `packages/shared` — Zod schemas for
  REST bodies and every socket event · `packages/config` — ESLint, Prettier, tsconfig presets

## API module pattern

Every feature module in `apps/api/src/<module>/` follows:

```
<module>.controller.ts   HTTP only — no business logic
<module>.gateway.ts      socket I/O only — validates payloads, calls the service
<module>.service.ts      business logic
<module>.repository.ts   the only layer that touches Prisma
<module>.module.ts
dto/                     Zod schemas from packages/shared
```

- Errors: throw Nest `HttpException`s; `AllExceptionsFilter` returns `{ error: { code, message, requestId } }`.
- The user id always comes from the authenticated token (REST or socket handshake), never from a payload.
- Fairness: a client or bot never receives another seat's hand or the deck; shuffle only with `crypto`.

## Before every commit

```sh
pnpm lint && pnpm typecheck && pnpm test && pnpm test:integration && pnpm build
```

Commits follow Conventional Commits with a scope from Standards §4 (`api, mobile, engine, db, auth,
friends, rooms, game, chat, voice, stickers, ci, deploy, docs, repo`, plus `deps` for Dependabot) —
the commit-msg hook rejects anything else. Never use `--no-verify`, never put real secrets in code or
`.env.example`, never call real LiveKit, Google or blob storage in tests.
