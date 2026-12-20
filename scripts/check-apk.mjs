#!/usr/bin/env node
/**
 * Release checks on a built APK (LAM-66), using the Android SDK's own tools:
 *
 *   node scripts/check-apk.mjs permissions <apk> <allow-list file>
 *     Fails when the APK asks for a permission the allow-list doesn't name (aapt2).
 *   node scripts/check-apk.mjs signer <apk> <expected SHA-256 of the release certificate>
 *     Fails unless the APK verifies and its only signer is that certificate (apksigner).
 *
 * The tools are found under $ANDROID_HOME (or $ANDROID_SDK_ROOT)/build-tools, newest first.
 */
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

/** Permission names from `aapt2 dump permissions` output, sorted and unique. */
export function parsePermissions(output) {
  const names = new Set();
  for (const line of output.split('\n')) {
    const match = /^\s*uses-permission(?:-sdk-23)?: name='([^']+)'/.exec(line);
    if (match) names.add(match[1]);
  }
  return [...names].sort();
}

/** The allow-list file: one permission per line; `#` starts a comment. */
export function parseAllowList(text) {
  return text
    .split('\n')
    .map((line) => line.replace(/#.*/, '').trim())
    .filter((line) => line.length > 0);
}

/**
 * Compares what the APK asks for with the allow-list. A name ending in `*` allows any permission
 * with that prefix (Android adds `<applicationId>.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`).
 */
export function comparePermissions(actual, allowed) {
  const allows = (name) =>
    allowed.some((entry) =>
      entry.endsWith('*') ? name.startsWith(entry.slice(0, -1)) : name === entry,
    );
  return {
    unexpected: actual.filter((name) => !allows(name)),
    unused: allowed.filter((entry) => !entry.endsWith('*') && !actual.includes(entry)),
  };
}

/** SHA-256 digests of the signers in `apksigner verify --print-certs` output, lower-case hex. */
export function parseSignerDigests(output) {
  return [...output.matchAll(/certificate SHA-256 digest: ([0-9a-fA-F:]+)/g)].map((match) =>
    normalizeDigest(match[1]),
  );
}

/** `AB:CD:…` (keytool) or `abcd…` (apksigner) → `abcd…`. */
export function normalizeDigest(digest) {
  return digest.replaceAll(':', '').trim().toLowerCase();
}

function buildTool(name) {
  const sdk = process.env.ANDROID_HOME ?? process.env.ANDROID_SDK_ROOT;
  if (!sdk) throw new Error('ANDROID_HOME is not set');
  const dir = join(sdk, 'build-tools');
  const versions = readdirSync(dir).sort((a, b) =>
    b.localeCompare(a, undefined, { numeric: true }),
  );
  for (const version of versions) {
    const tool = join(dir, version, name);
    if (existsSync(tool)) return tool;
  }
  throw new Error(`${name} not found under ${dir}`);
}

function checkPermissions(apk, allowListFile) {
  const output = execFileSync(buildTool('aapt2'), ['dump', 'permissions', apk], {
    encoding: 'utf8',
  });
  const actual = parsePermissions(output);
  const { unexpected, unused } = comparePermissions(
    actual,
    parseAllowList(readFileSync(allowListFile, 'utf8')),
  );
  console.log(`The APK asks for:\n${actual.map((name) => `  ${name}`).join('\n')}`);
  for (const name of unused) console.log(`note: allowed but not asked for: ${name}`);
  if (unexpected.length > 0) {
    throw new Error(
      `Permissions not in ${allowListFile}:\n${unexpected.map((name) => `  ${name}`).join('\n')}\n` +
        'Remove them (tools:node="remove" in AndroidManifest.xml) or allow them with a reason.',
    );
  }
}

function checkSigner(apk, expected) {
  const output = execFileSync(buildTool('apksigner'), ['verify', '--print-certs', apk], {
    encoding: 'utf8',
  });
  const digests = parseSignerDigests(output);
  const want = normalizeDigest(expected);
  if (!/^[0-9a-f]{64}$/.test(want)) throw new Error('The expected digest is not a SHA-256');
  if (digests.length !== 1 || digests[0] !== want) {
    throw new Error(`The APK is signed by ${digests.join(', ') || 'nothing'}, not the release key`);
  }
  console.log('The APK verifies and is signed by the release key only.');
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [command, apk, arg] = process.argv.slice(2);
  try {
    if (command === 'permissions') checkPermissions(apk, arg);
    else if (command === 'signer') checkSigner(apk, arg);
    else throw new Error('usage: check-apk.mjs permissions|signer <apk> <allow-list|sha256>');
  } catch (error) {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  }
}
