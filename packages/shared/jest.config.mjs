/**
 * Unit tests (`*.test.ts`) for the shared schemas, with a coverage gate (Engineering Standards §7–§8).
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
  collectCoverageFrom: ['src/**/*.ts', '!src/**/*.test.ts'],
  coverageThreshold: {
    global: { lines: 90, branches: 90, functions: 90, statements: 90 },
  },
  coverageReporters: ['text-summary', 'text', 'lcov', 'json-summary'],
};

export default config;
