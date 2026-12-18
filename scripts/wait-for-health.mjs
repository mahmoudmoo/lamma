#!/usr/bin/env node
/**
 * Polls the API's `/health` until it reports the commit the deploy just shipped (LAM-46,
 * Engineering Standards §9). Render's free plan sleeps, so the first answers can be refused
 * connections or 503s while the instance wakes (about 30 s); those count as "not yet".
 *
 * Usage: `node scripts/wait-for-health.mjs <https url of /health> <expected version> [timeout s]`
 */
import { fileURLToPath } from 'node:url';

/**
 * @param {{
 *   url: string,
 *   expected: string,
 *   timeoutMs?: number,
 *   intervalMs?: number,
 *   fetchImpl?: typeof fetch,
 *   sleep?: (ms: number) => Promise<void>,
 *   now?: () => number,
 * }} options
 * @returns {Promise<{ attempts: number, version: string }>}
 */
export async function waitForHealth({
  url,
  expected,
  timeoutMs = 600_000,
  intervalMs = 10_000,
  fetchImpl = fetch,
  sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
  now = Date.now,
}) {
  if (!/^https:\/\//.test(url)) throw new Error(`The health URL must use https: ${url}`);
  if (!expected) throw new Error('An expected version is required');

  const start = now();
  let attempts = 0;
  let lastSeen = 'no answer';
  for (;;) {
    attempts += 1;
    try {
      const response = await fetchImpl(url, { signal: AbortSignal.timeout(intervalMs) });
      if (response.ok) {
        const body = await response.json();
        const version = typeof body?.version === 'string' ? body.version : '';
        if (version === expected) return { attempts, version };
        lastSeen = `still reports "${version}"`;
      } else {
        lastSeen = `answers ${response.status}`;
      }
    } catch (error) {
      lastSeen = `no answer (${error instanceof Error ? error.message : String(error)})`;
    }
    if (now() - start >= timeoutMs) {
      throw new Error(
        `${url} ${lastSeen}, expected "${expected}" after ${Math.round(timeoutMs / 1000)}s`,
      );
    }
    await sleep(intervalMs);
  }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [url, expected, timeoutSeconds = '600'] = process.argv.slice(2);
  try {
    const { attempts } = await waitForHealth({
      url,
      expected,
      timeoutMs: Number(timeoutSeconds) * 1000,
    });
    console.log(`${url} reports ${expected} (after ${attempts} checks)`);
  } catch (error) {
    console.error(error instanceof Error ? error.message : error);
    process.exit(1);
  }
}
