import unit from './jest.config.mjs';

/**
 * Integration tests (`*.int-spec.ts`): the real Nest app (same `configureApp` as production)
 * over HTTP with Supertest and real Socket.IO clients. Postgres via Testcontainers joins with
 * LAM-45.
 * @type {import('jest').Config}
 */
const config = {
  ...unit,
  testMatch: ['<rootDir>/test/**/*.int-spec.ts', '<rootDir>/src/**/*.int-spec.ts'],
  setupFiles: ['<rootDir>/test/app-env.ts'],
  collectCoverage: false,
  coverageThreshold: undefined,
  testTimeout: 30_000,
};

export default config;
