# Lamma — Flutter app

Android + web client. Not a pnpm workspace: run everything from the repo root with `pnpm mobile:*`
(see the root README). Layout and rules: `docs/ENGINEERING.md` §3, §7 and §11.

- `lib/app` — root widget, theme (prototype tokens from `docs/design/README.md`), routes, router
- `lib/core` — `ApiClient` (dio → typed `AppFailure`), `RealtimeClient` (Socket.IO with token
  handshake, backoff reconnect, typed events), locale controller, secure storage, shared widgets
- `lib/features/<feature>/{data,domain,presentation}` — one folder per feature
- `lib/l10n` — `app_en.arb` (template) and `app_ar.arb`; generated Dart in `lib/l10n/gen` is
  committed and refreshed by `pnpm mobile:gen`

The API base URL comes from `--dart-define=API_URL=…` (the scripts pass `API_URL` from the
environment, default `http://localhost:4000`).
