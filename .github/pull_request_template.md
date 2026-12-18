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
