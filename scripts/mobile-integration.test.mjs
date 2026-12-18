import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';

import { apiEnv, driveArgs, listJourneys } from './mobile-integration.mjs';

test('listJourneys returns only *_test.dart files, sorted', () => {
  const dir = mkdtempSync(join(tmpdir(), 'journeys-'));
  try {
    for (const name of ['b_test.dart', 'a_test.dart', 'helper.dart', 'notes.md']) {
      writeFileSync(join(dir, name), '');
    }
    assert.deepEqual(listJourneys(dir), ['a_test.dart', 'b_test.dart']);
  } finally {
    rmSync(dir, { recursive: true });
  }
});

test('the repository has at least the auth journey', () => {
  assert.ok(listJourneys().includes('auth_test.dart'));
});

test('driveArgs runs one journey on the web-server device and points the app at the API', () => {
  const args = driveArgs({
    journey: 'auth_test.dart',
    apiUrl: 'http://localhost:4200',
    webPort: 5000,
    headless: true,
  });
  assert.ok(args.includes('--target=integration_test/auth_test.dart'));
  assert.ok(args.includes('--driver=test_driver/integration_test.dart'));
  assert.ok(args.includes('--dart-define=API_URL=http://localhost:4200'));
  assert.ok(args.includes('--headless'));
  assert.equal(args[args.indexOf('-d') + 1], 'web-server');
  assert.equal(args[args.indexOf('--web-port') + 1], '5000');
});

test('driveArgs can show the browser', () => {
  const args = driveArgs({ journey: 'x_test.dart', apiUrl: 'u', webPort: 1, headless: false });
  assert.ok(args.includes('--no-headless'));
  assert.ok(!args.includes('--headless'));
});

test('apiEnv allows the Flutter origin, lifts the auth limit and keeps providers fake', () => {
  const env = apiEnv({
    base: { PATH: '/bin' },
    apiPort: 4200,
    webPort: 5000,
    databaseUrl: 'postgresql://u:p@localhost:5443/db',
  });
  assert.equal(env.CORS_ORIGINS, 'http://localhost:5000');
  assert.equal(env.API_PORT, '4200');
  assert.equal(env.NODE_ENV, 'test');
  assert.equal(env.AUTH_RATE_LIMIT_PER_MINUTE, '1000');
  assert.equal(env.VOICE_PROVIDER, 'fake');
  assert.equal(env.STORAGE_PROVIDER, 'fake');
  assert.equal(env.GOOGLE_TOKEN_VERIFIER, 'fake');
  assert.equal(env.PATH, '/bin');
  assert.ok(env.JWT_SECRET.length >= 32);
});

test('apiEnv keeps a JWT secret that is already set', () => {
  const env = apiEnv({
    base: { JWT_SECRET: 'x'.repeat(40) },
    apiPort: 1,
    webPort: 2,
    databaseUrl: 'u',
  });
  assert.equal(env.JWT_SECRET, 'x'.repeat(40));
});
