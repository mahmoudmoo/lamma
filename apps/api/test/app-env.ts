// Environment for the integration suite, set before any app module is imported (ConfigModule
// validates at import time). Real process env always beats the dotenv fallbacks.
process.env.NODE_ENV = 'test';
process.env.CORS_ORIGINS = 'http://localhost:5173';
process.env.APP_VERSION = 'test-sha';
process.env.RATE_LIMIT_PER_MINUTE = '1000';
