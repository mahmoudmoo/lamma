import integration from './jest.int.config.mjs';

/**
 * Load tests (`*.load-spec.ts`): the integration setup with one long test, run by hand with
 * `pnpm --filter @lamma/api test:load`, never in CI.
 * @type {import('jest').Config}
 */
const config = {
  ...integration,
  testMatch: ['<rootDir>/test/**/*.load-spec.ts'],
  testTimeout: 300_000,
};

export default config;
