/**
 * Unit and property tests (`*.test.ts`). Engine coverage gate per Engineering Standards §7: ≥ 95 % lines / 90 % branches.
 * @type {import('jest').Config}
 */
const config = {
  rootDir: '.',
  testEnvironment: 'node',
  modulePathIgnorePatterns: ['<rootDir>/dist/'],
  testMatch: ['<rootDir>/src/**/*.test.ts'],
  transform: {
    '^.+\\.ts$': ['@swc/jest', { jsc: { target: 'es2022' }, module: { type: 'commonjs' } }],
  },
  collectCoverageFrom: [
    'src/**/*.ts',
    '!src/**/*.test.ts',
    '!src/test-utils.ts',
    '!src/estimation/bots/bot-test-helpers.ts',
    '!src/tarneeb/test-helpers.ts',
    '!src/trix/test-helpers.ts',
  ],
  coverageThreshold: {
    global: { lines: 95, branches: 90, functions: 95, statements: 95 },
  },
  coverageReporters: ['text-summary', 'text', 'lcov', 'json-summary'],
};

export default config;
