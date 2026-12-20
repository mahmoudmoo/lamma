import assert from 'node:assert/strict';
import { test } from 'node:test';

import { waitForHealth } from './wait-for-health.mjs';

const SHA = 'a'.repeat(40);

/** A clock and sleep that move only when the poller waits, so tests run instantly. */
function fakeTime() {
  let now = 0;
  return {
    now: () => now,
    sleep: async (ms) => {
      now += ms;
    },
  };
}

function respond(...answers) {
  const calls = [];
  const fetchImpl = async (url) => {
    calls.push(url);
    const next = answers.length > 1 ? answers.shift() : answers[0];
    if (next instanceof Error) throw next;
    const status = next.status ?? 200;
    return { ok: status === 200, status, json: async () => next.body };
  };
  return { fetchImpl, calls };
}

test('resolves once /health reports the expected version', async () => {
  const { fetchImpl, calls } = respond(
    { body: { status: 'ok', version: 'old' } },
    { body: { status: 'ok', version: SHA } },
  );
  const result = await waitForHealth({
    url: 'https://api.example/health',
    expected: SHA,
    timeoutMs: 60_000,
    intervalMs: 5_000,
    fetchImpl,
    ...fakeTime(),
  });
  assert.deepEqual(result, { attempts: 2, version: SHA });
  assert.deepEqual(calls, ['https://api.example/health', 'https://api.example/health']);
});

test('keeps polling through network errors and non-200 answers (cold start)', async () => {
  const { fetchImpl } = respond(
    new Error('ECONNREFUSED'),
    { status: 503, body: {} },
    { body: { status: 'ok', version: SHA } },
  );
  const result = await waitForHealth({
    url: 'https://api.example/health',
    expected: SHA,
    timeoutMs: 60_000,
    intervalMs: 5_000,
    fetchImpl,
    ...fakeTime(),
  });
  assert.equal(result.attempts, 3);
});

test('fails after the timeout with the last version it saw', async () => {
  const { fetchImpl } = respond({ body: { status: 'ok', version: 'old' } });
  await assert.rejects(
    waitForHealth({
      url: 'https://api.example/health',
      expected: SHA,
      timeoutMs: 20_000,
      intervalMs: 5_000,
      fetchImpl,
      ...fakeTime(),
    }),
    /still reports "old", expected "a{40}" after 20s/,
  );
});

test('fails after the timeout when the server never answers', async () => {
  const { fetchImpl } = respond(new Error('ECONNREFUSED'));
  await assert.rejects(
    waitForHealth({
      url: 'https://api.example/health',
      expected: SHA,
      timeoutMs: 10_000,
      intervalMs: 5_000,
      fetchImpl,
      ...fakeTime(),
    }),
    /no answer \(ECONNREFUSED\)/,
  );
});

test('refuses a non-https URL and an empty expected version', async () => {
  await assert.rejects(waitForHealth({ url: 'http://api.example/health', expected: SHA }), /https/);
  await assert.rejects(
    waitForHealth({ url: 'https://api.example/health', expected: '' }),
    /expected/,
  );
});
