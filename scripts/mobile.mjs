#!/usr/bin/env node
/**
 * Cross-shell runner for the Flutter app (`pnpm mobile:<task>`). `apps/mobile` is not a pnpm
 * workspace, and PowerShell and bash disagree on `cd`, `&&` and env syntax, so every task is a
 * list of commands spawned from Node with `apps/mobile` as the working directory.
 *
 * `API_URL` and, when set, `GOOGLE_WEB_CLIENT_ID` (env) are forwarded as `--dart-define`s; extra CLI args are passed to the main command,
 * e.g. `pnpm mobile:test test/app`.
 */
import { spawnSync } from 'node:child_process';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const mobileDir = join(root, 'apps', 'mobile');
const apiUrl = process.env.API_URL ?? 'http://localhost:4000';
/**
 * `--dart-define`s for every build/run task. The Google web client id is a public identifier, not a
 * secret; without it the app shows "Continue with Google" disabled, with the reason.
 */
const googleWebClientId = process.env.GOOGLE_WEB_CLIENT_ID?.trim();
const defines = [
  `--dart-define=API_URL=${apiUrl}`,
  ...(googleWebClientId ? [`--dart-define=GOOGLE_WEB_CLIENT_ID=${googleWebClientId}`] : []),
];
/** `BUILD_NUMBER` (env) becomes the APK's versionCode; CI passes its run number (LAM-66). */
const buildNumber = process.env.BUILD_NUMBER ? [`--build-number=${process.env.BUILD_NUMBER}`] : [];
/** Fixed port so the API's CORS allow-list (`CORS_ORIGINS`) can name the Flutter web origin. */
const webPort = process.env.MOBILE_WEB_PORT ?? '5000';

/** @type {Record<string, string[][]>} */
const TASKS = {
  gen: [
    ['flutter', 'gen-l10n'],
    ['dart', 'run', 'build_runner', 'build', '--delete-conflicting-outputs'],
    // Generated files are committed, so keep them in the same format CI checks.
    ['dart', 'format', '.'],
  ],
  analyze: [['flutter', 'analyze']],
  format: [['dart', 'format', '--set-exit-if-changed', '.']],
  test: [
    ['flutter', 'test', '--coverage'],
    [
      'node',
      join(root, 'scripts', 'check-flutter-coverage.mjs'),
      join(mobileDir, 'coverage', 'lcov.info'),
      '80',
    ],
  ],
  'run:web': [
    [
      'flutter',
      'run',
      '-d',
      'web-server',
      '--web-port',
      webPort,
      '--web-hostname',
      'localhost',
      ...defines,
    ],
  ],
  'build:web': [['flutter', 'build', 'web', '--release', ...defines]],
  'build:apk': [['flutter', 'build', 'apk', '--debug', ...defines]],
  // Signed with the release key when ANDROID_KEYSTORE_PATH and its passwords are set (CI deploy),
  // else with the debug key (android/app/build.gradle.kts).
  // Jan 1 (LAM-96): one APK per phone processor instead of one with all four, and no emulator
  // processors (x86): 110 MB became about 18 MB for a 64-bit phone. The Dart code is obfuscated,
  // its debug symbols kept out of the APK in build/debug-info.
  'build:apk:release': [
    [
      'flutter',
      'build',
      'apk',
      '--release',
      '--split-per-abi',
      '--target-platform',
      'android-arm,android-arm64',
      '--obfuscate',
      '--split-debug-info=build/debug-info',
      ...buildNumber,
      ...defines,
    ],
  ],
};

const [task, ...extra] = process.argv.slice(2);
const steps = TASKS[task];
if (!steps) {
  console.error(`Unknown mobile task "${task}". Known: ${Object.keys(TASKS).join(', ')}`);
  process.exit(2);
}

// Extra args go to the main command: the first one for `test` (the coverage gate follows it),
// the last one otherwise.
const target = task === 'test' ? 0 : steps.length - 1;

steps.forEach((step, index) => {
  const [command, ...args] = index === target ? [...step, ...extra] : step;
  // flutter/dart are .bat shims on Windows, which only run through a shell.
  const result = spawnSync(command, args, {
    cwd: mobileDir,
    stdio: 'inherit',
    shell: process.platform === 'win32' && command !== 'node',
  });
  if (result.status !== 0) process.exit(result.status ?? 1);
});
