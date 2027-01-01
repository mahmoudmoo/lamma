# Lamma — Deploying

Every commit on `main` whose CI run passed goes live through `.github/workflows/deploy.yml`
(Engineering Standards §9):

1. `prisma migrate deploy` against Neon's direct endpoint.
2. `railway up` sends the checkout to Railway, which builds the root `Dockerfile` (the API only)
   and replaces the running container. The commit goes in as `release-sha`, so the image's
   `APP_VERSION` is that commit.
3. `scripts/wait-for-health.mjs` polls `GET /health` until `version` is that commit (10 minutes at
   most).
4. Flutter web is built with `API_URL` and deployed to Vercel as static files.
5. A release APK, signed with the release key once the `ANDROID_*` secrets exist (checked with
   `apksigner`) and with the debug key before that, replaces the one on the rolling GitHub Release
   `latest`. Its versionCode is the workflow's run number. The install page (`/install` on the web
   app) links to it. Since LAM-96 there is one APK per phone processor: `lamma.apk` for 64-bit
   phones (about 18 MB) and `lamma-32bit.apk` for old ones. Flutter adds 1000 (32-bit) or 2000
   (64-bit) to the versionCode of each, so both install over the single APK of before.

Until every GitHub secret below is set, the workflow's `preflight` job lists the missing ones in its
summary and skips the rest, so nothing turns red.

## One-time setup (owner only)

Never paste a secret into a chat, an issue or a commit: set each one in the dashboard it belongs to.

1. **Neon:** project `lamma`, region Frankfurt. Copy the pooled connection string (`DATABASE_URL`)
   and the direct one (`DIRECT_URL`).
2. **Railway** (trial: $5 of credit for 30 days, no card; then the Free plan, $1 of credit a month,
   where the service sleeps after a few idle minutes and wakes on the next request):
   - Sign up with **GitHub**, so the account is verified (unverified trials can't reach outside
     ports such as Neon's).
   - **New project → Empty project**, named `lamma`; in it **Create → Empty service**, named
     `lamma-api`. The deploy workflow uploads to the service with that exact name.
   - The service's **Settings:** region Europe; **Healthcheck path** `/health`;
     **Networking → Generate domain** (this is `LAMMA_API_URL`, for example
     `https://lamma-api-production.up.railway.app`).
   - The service's **Variables:** the API variables in the table below. Railway sets `PORT`.
   - **Project settings → Tokens:** create a token for the `production` environment
     (`RAILWAY_TOKEN`).
   - The service shows nothing until the first deploy.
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
6. Add the Vercel domain (for example `https://lamma-app.vercel.app`) to `CORS_ORIGINS` on Railway,
   or the web app can't reach the API.

## Where each variable lives

| Variable                                                                                         | Where                      | What it is                                                                                                |
| ------------------------------------------------------------------------------------------------ | -------------------------- | --------------------------------------------------------------------------------------------------------- |
| `NODE_ENV`                                                                                       | Railway service            | `production`                                                                                              |
| `DATABASE_URL`                                                                                   | Railway service            | Neon pooled connection string                                                                             |
| `CORS_ORIGINS`                                                                                   | Railway service            | The Vercel origin(s), comma-separated, exact                                                              |
| `JWT_SECRET`                                                                                     | Railway service            | At least 32 random characters, from a password generator                                                  |
| `JWT_ACCESS_TTL_SECONDS`, `REFRESH_TOKEN_TTL_DAYS`                                               | Railway service            | Leave unset for the defaults (15 min, 30 days)                                                            |
| `RATE_LIMIT_PER_MINUTE`, `AUTH_RATE_LIMIT_PER_MINUTE`, `SEARCH_RATE_LIMIT_PER_MINUTE`            | Railway service            | Leave unset for the defaults                                                                              |
| `LOG_LEVEL`                                                                                      | Railway service            | `info`                                                                                                    |
| `TRUST_PROXY_HOPS`                                                                               | Railway service            | `1`: Railway's proxy sits in front, so the per-IP limits see the player's address                         |
| `VOICE_PROVIDER`                                                                                 | Railway service            | `livekit`                                                                                                 |
| `LIVEKIT_URL`, `LIVEKIT_API_KEY`, `LIVEKIT_API_SECRET`                                           | Railway service            | From the LiveKit Cloud project                                                                            |
| `STORAGE_PROVIDER`                                                                               | Railway service            | `vercel-blob`                                                                                             |
| `BLOB_READ_WRITE_TOKEN`                                                                          | Railway service            | From the Vercel Blob store (read-write token)                                                             |
| `PORT`                                                                                           | Railway sets it            | Not set by hand                                                                                           |
| `DIRECT_URL`                                                                                     | GitHub secret              | Neon direct connection string, for migrations                                                             |
| `RAILWAY_TOKEN`                                                                                  | GitHub secret              | Railway project token for the `production` environment                                                    |
| `LAMMA_API_URL`                                                                                  | GitHub secret              | Public API URL (the Railway domain)                                                                       |
| `VERCEL_TOKEN`, `VERCEL_ORG_ID`, `VERCEL_PROJECT_ID_APP`                                         | GitHub secrets             | Vercel token, team id and project id                                                                      |
| `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEY_ALIAS`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD` | GitHub secrets (optional)  | The release keystore (base64) and its alias and passwords; without them the APK is debug-signed           |
| `GOOGLE_CLIENT_IDS`                                                                              | Railway service (optional) | The Google Web and Android client ids, comma-separated; the API accepts Google sign-in only for them      |
| `GOOGLE_WEB_CLIENT_ID`                                                                           | GitHub secret (optional)   | The Google Web client id, built into the web app and the APK; without it the Google button shows disabled |

`.env.example` documents every API variable and its local default.

## Rolling back

- **API:** in Railway, open `lamma-api` → Deployments, pick the last good deploy and choose Rollback.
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
- On Railway's trial the service runs all the time. Once the trial ends, the Free plan puts it to
  sleep after a few minutes without traffic, and the first request wakes it (a few seconds). The
  health poll treats refused connections and 503s during that time as "not yet".
