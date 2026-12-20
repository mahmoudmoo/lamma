# Lamma — Deploying

Every commit on `main` whose CI run passed goes live through `.github/workflows/deploy.yml`
(Engineering Standards §9):

1. `prisma migrate deploy` against Neon's direct endpoint.
2. The Render deploy hook, with the commit as `ref`.
3. `scripts/wait-for-health.mjs` polls `GET /health` until `version` is that commit (10 minutes at
   most). Render sets `RENDER_GIT_COMMIT`, which the API reports when `APP_VERSION` is unset.
4. Flutter web is built with `API_URL` and deployed to Vercel as static files.
5. A release APK, signed with the release key once the `ANDROID_*` secrets exist (checked with
   `apksigner`) and with the debug key before that, replaces the one on the rolling GitHub Release
   `latest`. Its versionCode is the workflow's run number. The install page (`/install` on the web
   app) links to it.

Until every GitHub secret below is set, the workflow's `preflight` job lists the missing ones in its
summary and skips the rest, so nothing turns red.

## One-time setup (owner only)

Never paste a secret into a chat, an issue or a commit: set each one in the dashboard it belongs to.

1. **Neon:** project `lamma`, region Frankfurt. Copy the pooled connection string (`DATABASE_URL`)
   and the direct one (`DIRECT_URL`).
2. **Render:** web service `lamma-api`, region Frankfurt, connected to this repository, with
   **Auto-Deploy off** (the workflow deploys only after CI passes).
   - Build command: `corepack enable && NODE_ENV=development pnpm install --frozen-lockfile && pnpm turbo run build --filter=@lamma/api...`
     (the build tools are dev dependencies, which pnpm skips when `NODE_ENV` is `production`)
   - Start command: `node apps/api/dist/src/main.js`
   - Health check path: `/health`
   - Environment: the API variables in the table below. Then copy the service's **deploy hook** URL
     and its public URL.
3. **Vercel:** project `lamma-app` with no build step (the workflow uploads the built files). Copy
   the team id (`VERCEL_ORG_ID`), the project id and a token.
4. **GitHub → Settings → Secrets and variables → Actions:** add the six repository secrets below.
5. **Android release key (LAM-66):** create it once on your own computer and keep the file and
   its passwords somewhere safe; a lost key means players must uninstall to update.
   ```sh
   keytool -genkeypair -v -keystore lamma-release.jks -alias lamma -keyalg RSA -keysize 4096 -validity 10000
   base64 -w0 lamma-release.jks   # macOS: base64 -i lamma-release.jks
   ```
   Add the base64 text as `ANDROID_KEYSTORE_BASE64`, plus `ANDROID_KEY_ALIAS` (`lamma`),
   `ANDROID_STORE_PASSWORD` and `ANDROID_KEY_PASSWORD`. Then add the key's SHA-1
   (`keytool -list -v -keystore lamma-release.jks -alias lamma`) to the Android OAuth client in
   Google Cloud, next to the debug one, so Google sign-in works in the release APK.
6. Add the Vercel domain (for example `https://lamma-app.vercel.app`) to `CORS_ORIGINS` on Render,
   or the web app can't reach the API.

## Where each variable lives

| Variable                                                                                         | Where                     | What it is                                                                                      |
| ------------------------------------------------------------------------------------------------ | ------------------------- | ----------------------------------------------------------------------------------------------- |
| `NODE_ENV`                                                                                       | Render                    | `production`                                                                                    |
| `DATABASE_URL`                                                                                   | Render                    | Neon pooled connection string                                                                   |
| `CORS_ORIGINS`                                                                                   | Render                    | The Vercel origin(s), comma-separated, exact                                                    |
| `JWT_SECRET`                                                                                     | Render                    | At least 32 random characters, generated in Render                                              |
| `JWT_ACCESS_TTL_SECONDS`, `REFRESH_TOKEN_TTL_DAYS`                                               | Render                    | Leave unset for the defaults (15 min, 30 days)                                                  |
| `RATE_LIMIT_PER_MINUTE`, `AUTH_RATE_LIMIT_PER_MINUTE`, `SEARCH_RATE_LIMIT_PER_MINUTE`            | Render                    | Leave unset for the defaults                                                                    |
| `LOG_LEVEL`                                                                                      | Render                    | `info`                                                                                          |
| `VOICE_PROVIDER`                                                                                 | Render                    | `livekit`                                                                                       |
| `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`                                           | Render                    | From the LiveKit Cloud project                                                                  |
| `STORAGE_PROVIDER`                                                                               | Render                    | `vercel-blob`                                                                                   |
| `BLOB_READ_WRITE_TOKEN`                                                                          | Render                    | From the Vercel Blob store (read-write token)                                                   |
| `PORT`, `RENDER_GIT_COMMIT`                                                                      | Render sets them          | Not set by hand                                                                                 |
| `DIRECT_URL`                                                                                     | GitHub secret             | Neon direct connection string, for migrations                                                   |
| `RENDER_DEPLOY_HOOK_URL`                                                                         | GitHub secret             | Render deploy hook URL                                                                          |
| `RENDER_API_URL`                                                                                 | GitHub secret             | Public API URL, for example `https://lamma-api.onrender.com`                                    |
| `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID_APP`                                         | GitHub secrets            | Vercel token, team id and project id                                                            |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` | GitHub secrets (optional) | The release keystore (base64) and its alias and passwords; without them the APK is debug-signed |

`.env.example` documents every API variable and its local default.

## Rolling back

- **API:** in Render, open `lamma-api` → Events, pick the last good deploy and choose Rollback.
  `/health` then reports that commit.
- **Web:** in Vercel, open `lamma-app` → Deployments, pick the last good one and choose Promote.
- **Database:** migrations are additive by convention (new columns nullable or with a default, no
  drops in the same release as the code that stops using them), so the previous API runs on the
  new schema. Undoing a migration takes a new forward migration, never an edit of an applied one.
- Then revert the bad commit on `main`; the next green CI deploys the revert.

## Restarts and cold starts

- A deploy or restart closes the sockets cleanly (`enableShutdownHooks`); live matches are saved
  after every move and pick up where they were when the new instance starts (see "a restarted
  server picks the match up where its snapshot left it" in `test/match/match.int-spec.ts`).
- Render's free plan sleeps after 15 minutes without traffic, and the first request then takes
  about 30 seconds. The health poll treats refused connections and 503s during that time as "not
  yet".
