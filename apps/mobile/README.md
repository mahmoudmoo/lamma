# Lamma — Flutter app

Android + web client. Not a pnpm workspace: run everything from the repo root with `pnpm mobile:*`
(see the root README). Layout and rules: `docs/ENGINEERING.md` §3, §7 and §11.

- `lib/app` — root widget, theme (prototype tokens from `docs/design/README.md`), routes, router
- `lib/core` — `ApiClient` (dio → typed `AppFailure`), `RealtimeClient` (Socket.IO with token
  handshake, backoff reconnect, typed events), locale controller, secure storage, shared widgets
- `lib/features/<feature>/{data,domain,application,presentation}` — one folder per feature
  (`auth`: sign-in/up, onboarding, session with refresh-on-401; `profile`: placeholder until LAM-50)
- `integration_test/` — Chrome journeys against the real API: `pnpm db:test:up && pnpm build &&
  pnpm mobile:integration` (needs a chromedriver that matches Chrome; set `CHROMEDRIVER_PATH`)
- `lib/l10n` — `app_en.arb` (template) and `app_ar.arb`; generated Dart in `lib/l10n/gen` is
  committed and refreshed by `pnpm mobile:gen`

The API base URL comes from `--dart-define=API_URL=…` (the scripts pass `API_URL` from the
environment, default `http://localhost:4000`).

`lib/features/match/presentation` holds the table every game shares; `estimation/` and `tarneeb/`
hold what each game adds to it (`TableGame`). A new game adds its models, its folder and a line in
`tableGameOf`.

The new look (M8) is off unless the app is built with `--dart-define=NEW_LOOK=true`, until LAM-84:
`pnpm mobile:run:web --dart-define=NEW_LOOK=true`. `lib/features/looks` holds the table looks: a new
one is a painter, a card back and its colours, added to `TableLook.choices`.
`look_drawing.dart` holds what the painters share and how bright a table may be;
`table_look_contrast_test.dart` measures every look in that list. The new Home (LAM-80) shows a card
per game from `GameType.values`: a new game adds its drawing in `game_drawing.dart` and its short line.
The scores on the table and the strip pulled down from the top (LAM-81) are in
`lib/features/match/presentation/live`; a new game describes its scores in a `LiveScores`. The cards'
movements (LAM-82), the trump flash and the end of the match (LAM-83) are in its `motion` folder and
are the same for every game. A game's results wrap each total in `FinalScore` and say whether the player
`won`.
