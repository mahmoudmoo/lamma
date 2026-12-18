import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';

import { message } from './not-yet.mjs';

test('names the script and the issue that will provide it', () => {
  assert.equal(
    message('db:up', 'LAM-45'),
    'pnpm db:up is not available yet — it arrives with LAM-45.\n',
  );
});

test('prints the message and exits 0 when run as a script', () => {
  const script = fileURLToPath(new URL('./not-yet.mjs', import.meta.url));
  const out = execFileSync(process.execPath, [script, 'mobile:test', 'LAM-43'], {
    encoding: 'utf8',
  });
  assert.equal(out, message('mobile:test', 'LAM-43'));
});
