// Environment for the integration suite, set before any app module is imported (ConfigModule
// validates at import time). Real process env always beats the dotenv fallbacks.
process.env.NODE_ENV = 'test';
process.env.CORS_ORIGINS = 'http://localhost:5173';
process.env.APP_VERSION = 'test-sha';
process.env.RATE_LIMIT_PER_MINUTE = '1000';
// Suites exercise /auth far more than 5 times a minute; the auth limit has its own test.
process.env.AUTH_RATE_LIMIT_PER_MINUTE = '1000';
process.env.JWT_SECRET = 'test-secret-test-secret-test-secret-test';
// The throwaway database migrated by global-setup.ts, never the developer's `db`.
process.env.DATABASE_URL = process.env.TEST_DATABASE_URL;
