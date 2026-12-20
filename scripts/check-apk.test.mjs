import assert from 'node:assert/strict';
import { test } from 'node:test';

import {
  comparePermissions,
  normalizeDigest,
  parseAllowList,
  parsePermissions,
  parseSignerDigests,
} from './check-apk.mjs';

test('reads the permission names aapt2 prints, sorted and once each', () => {
  const output = [
    'package: com.mahmoudmoo.lamma',
    "uses-permission: name='android.permission.RECORD_AUDIO'",
    "uses-permission: name='android.permission.INTERNET'",
    "uses-permission: name='android.permission.BLUETOOTH' maxSdkVersion='30'",
    "uses-permission-sdk-23: name='android.permission.INTERNET'",
    'permission: com.mahmoudmoo.lamma.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION',
  ].join('\n');
  assert.deepEqual(parsePermissions(output), [
    'android.permission.BLUETOOTH',
    'android.permission.INTERNET',
    'android.permission.RECORD_AUDIO',
  ]);
});

test('reads the allow-list without comments or blank lines', () => {
  const text = '# voice\nandroid.permission.RECORD_AUDIO  # the call\n\ncom.app.*\n';
  assert.deepEqual(parseAllowList(text), ['android.permission.RECORD_AUDIO', 'com.app.*']);
});

test('flags a permission the allow-list does not name, and notes unused entries', () => {
  const result = comparePermissions(
    ['android.permission.CAMERA', 'android.permission.INTERNET', 'com.app.DYNAMIC_RECEIVER'],
    ['android.permission.INTERNET', 'android.permission.RECORD_AUDIO', 'com.app.*'],
  );
  assert.deepEqual(result, {
    unexpected: ['android.permission.CAMERA'],
    unused: ['android.permission.RECORD_AUDIO'],
  });
});

test('reads every signer digest apksigner prints, and normalises keytool digests', () => {
  const digest = 'ab'.repeat(32);
  const output = [
    'Signer #1 certificate DN: CN=Lamma',
    `Signer #1 certificate SHA-256 digest: ${digest}`,
    'Signer #1 certificate SHA-1 digest: 0000',
    `Signer #2 certificate SHA-256 digest: ${'cd'.repeat(32)}`,
  ].join('\n');
  assert.deepEqual(parseSignerDigests(output), [digest, 'cd'.repeat(32)]);
  assert.equal(normalizeDigest('AB:CD:EF'), 'abcdef');
});
