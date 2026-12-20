#!/usr/bin/env node
/**
 * `pnpm mobile:integration` — runs every `apps/mobile/integration_test/*_test.dart` journey in
 * Chrome against the real API and a real Postgres.
 *
 * Flutter cannot run `integration_test` on web with `flutter test`; the supported route is
 * `flutter drive` on the `web-server` device, which needs a chromedriver that matches the
 * installed Chrome. This script:
 *   1. migrates the disposable test database (`pnpm db:test:up` starts it),
 *   2. starts the built API (`pnpm build` first; CORS allows the Flutter web origin),
 *   3. starts chromedriver,
 *   4. runs `flutter drive` once per journey file, then stops everything it started.
 *
 * Environment (all optional):
 *   E2E_DATABASE_URL      database to migrate (default: db-test on localhost:5443)
 *   MOBILE_IT_API_PORT    port for the API this script starts (default 4200)
 *   MOBILE_WEB_PORT       port of the Flutter web server (default 5000)
 *   CHROMEDRIVER_PATH     chromedriver binary (default: `chromedriver` on PATH)
 *   CHROME_EXECUTABLE     Chrome binary for flutter (default: the one Flutter finds)
 *   MOBILE_IT_HEADED=1    show the browser instead of running headless
 */
import { spawn, spawnSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const mobileDir = join(root, 'apps', 'mobile');
const isWindows = process.platform === 'win32';

/** Journey files in `integration_test/`, e.g. `auth_test.dart`. */
export function listJourneys(dir = join(mobileDir, 'integration_test')) {
  return readdirSync(dir)
    .filter((file) => file.endsWith('_test.dart'))
    .sort();
}

/** Arguments of one `flutter drive` run. */
export function driveArgs({ journey, apiUrl, webPort, headless }) {
  return [
    'drive',
    '--driver=test_driver/integration_test.dart',
    `--target=integration_test/${journey}`,
    '-d',
    'web-server',
    '--web-port',
    String(webPort),
    '--browser-name=chrome',
    headless ? '--headless' : '--no-headless',
    `--dart-define=API_URL=${apiUrl}`,
  ];
}

/** Environment of the API process this script starts (test mode, fake providers, wide limits). */
export function apiEnv({ base, apiPort, webPort, databaseUrl }) {
  return {
    ...base,
    NODE_ENV: 'test',
    API_PORT: String(apiPort),
    // The Flutter web app is served from this origin; CORS must allow it.
    CORS_ORIGINS: `http://localhost:${webPort}`,
    DATABASE_URL: databaseUrl,
    LOG_LEVEL: 'warn',
    // Journeys sign up and in many times from one IP; the defaults (5 per minute) would block them.
    AUTH_RATE_LIMIT_PER_MINUTE: '1000',
    RATE_LIMIT_PER_MINUTE: '10000',
    // Public local-development placeholder, same as .env.example. Never a real secret.
    JWT_SECRET: base.JWT_SECRET ?? 'dev-secret-dev-secret-dev-secret-dev-secret',
    // Google sign-in journeys send unsigned test tokens (`fake-google.<claims>`); the API refuses
    // this verifier outside NODE_ENV=test, so it can never reach a real deployment.
    GOOGLE_TOKEN_VERIFIER: 'fake',
    VOICE_PROVIDER: 'fake',
    STORAGE_PROVIDER: 'fake',
  };
}

async function waitFor(url, label, timeoutMs = 60_000) {
  const deadline = Date.now() + timeoutMs;
  while (Date.now() < deadline) {
    try {
      if ((await fetch(url)).ok) return;
    } catch {
      // not up yet
    }
    await new Promise((resolve) => setTimeout(resolve, 500));
  }
  throw new Error(`${label} did not answer at ${url} within ${timeoutMs / 1000}s`);
}

function run(command, args, options = {}) {
  const result = spawnSync(command, args, {
    stdio: 'inherit',
    shell: isWindows && command !== 'node',
    ...options,
  });
  return result.status ?? 1;
}

function start(command, args, options) {
  return spawn(command, args, {
    stdio: ['ignore', 'inherit', 'inherit'],
    shell: isWindows && command !== 'node',
    ...options,
  });
}

async function main() {
  const apiPort = process.env.MOBILE_IT_API_PORT ?? '4200';
  const webPort = process.env.MOBILE_WEB_PORT ?? '5000';
  const apiUrl = `http://localhost:${apiPort}`;
  const databaseUrl =
    process.env.E2E_DATABASE_URL ?? 'postgresql://lamma:lamma@localhost:5443/lamma_test';
  const chromedriver = process.env.CHROMEDRIVER_PATH ?? 'chromedriver';

  const check = spawnSync(chromedriver, ['--version'], { shell: isWindows, encoding: 'utf8' });
  if (check.status !== 0) {
    throw new Error(
      `chromedriver not found ("${chromedriver}"). Install the one matching your Chrome and put ` +
        'it on PATH or set CHROMEDRIVER_PATH (docs/testing.md).',
    );
  }

  const dbEnv = { ...process.env, DATABASE_URL: databaseUrl };
  delete dbEnv.DIRECT_URL;
  if (run('pnpm', ['--filter', '@lamma/api', 'db:migrate'], { cwd: root, env: dbEnv })) {
    throw new Error('Database migration failed. Is Postgres up? Run `pnpm db:test:up`.');
  }

  const children = [];
  let exitCode = 1;
  try {
    children.push(
      start('node', ['dist/src/main.js'], {
        cwd: join(root, 'apps', 'api'),
        env: apiEnv({ base: process.env, apiPort, webPort, databaseUrl }),
      }),
    );
    await waitFor(`${apiUrl}/health`, 'API');

    children.push(start(chromedriver, ['--port=4444']));
    await waitFor('http://localhost:4444/status', 'chromedriver', 15_000);

    const headless = process.env.MOBILE_IT_HEADED !== '1';
    exitCode = 0;
    for (const journey of listJourneys()) {
      const status = run('flutter', driveArgs({ journey, apiUrl, webPort, headless }), {
        cwd: mobileDir,
      });
      if (status !== 0) {
        exitCode = status;
        break;
      }
    }
  } finally {
    for (const child of children) child.kill();
  }
  process.exit(exitCode);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main().catch((error) => {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  });
}
