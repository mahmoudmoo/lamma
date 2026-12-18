# 0002. Host the API on Render because it needs long-lived WebSockets

Status: Accepted

## Context

The game is realtime: presence, lobby, game moves, chat and stickers all go over Socket.IO, and a
match keeps four sockets open for its whole duration. Mawid runs its NestJS API as a Vercel
function, but serverless functions are request-scoped: they cannot hold a WebSocket open, and
Socket.IO's polling fallback would spread one match over many short-lived instances that do not
share memory.

## Decision

- The API runs as a **long-lived Node service on Render** (web service, region Frankfurt next to the
  Neon database). Deploys are triggered from GitHub Actions after CI passes on `main`; the workflow
  polls `GET /health` until it reports the merged commit SHA (Engineering Standards §9).
- **One instance** in v1. Live games are held in memory and snapshotted to Postgres after every move,
  so a restart or deploy restores every game.
- Render sits exactly one proxy hop in front of the app, so the API trusts one hop of
  `X-Forwarded-For` only when `RENDER=true` (per-IP rate limits need the real client IP).
- The database stays on Neon and the Flutter web build on Vercel (static hosting is fine there).

## Consequences

- WebSockets work without workarounds, and in-memory game state is simple and fast.
- Scaling to more than one instance later needs the Socket.IO Redis adapter and shared game state;
  that will be a new ADR.
- Render's free tier sleeps when idle; the first request after a sleep is slow. Acceptable for a
  portfolio project; a paid instance removes it.
