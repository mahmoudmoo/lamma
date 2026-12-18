import { validateEnv } from './env.schema';

const DATABASE_URL = 'postgresql://lamma:lamma@localhost:5442/lamma';
const minimal = { CORS_ORIGINS: 'http://localhost:5173', DATABASE_URL };

describe('validateEnv', () => {
  it('applies defaults to a minimal environment', () => {
    expect(validateEnv(minimal)).toEqual({
      NODE_ENV: 'development',
      API_PORT: 4000,
      CORS_ORIGINS: ['http://localhost:5173'],
      DATABASE_URL,
      LOG_LEVEL: 'info',
      RATE_LIMIT_PER_MINUTE: 120,
      TRUST_PROXY_HOPS: 0,
      APP_VERSION: undefined,
    });
  });

  it('parses numbers and splits the CORS list', () => {
    const env = validateEnv({
      ...minimal,
      API_PORT: '8080',
      RATE_LIMIT_PER_MINUTE: '30',
      CORS_ORIGINS: ' https://lamma-app.vercel.app , http://localhost:5173 ,',
    });

    expect(env.API_PORT).toBe(8080);
    expect(env.RATE_LIMIT_PER_MINUTE).toBe(30);
    expect(env.CORS_ORIGINS).toEqual(['https://lamma-app.vercel.app', 'http://localhost:5173']);
  });

  it('fails the boot when a required variable is missing, naming it', () => {
    expect(() => validateEnv({})).toThrow(/Invalid environment variables:\n {2}- CORS_ORIGINS:/);
  });

  it('lists every problem at once without echoing values', () => {
    let message = '';
    try {
      validateEnv({ CORS_ORIGINS: 'https://*.vercel.app', API_PORT: 'secret-ish', LOG_LEVEL: 'x' });
    } catch (error) {
      message = (error as Error).message;
    }

    expect(message).toContain('CORS_ORIGINS.0');
    expect(message).toContain('API_PORT');
    expect(message).toContain('LOG_LEVEL');
    expect(message).not.toContain('secret-ish');
  });

  it('rejects a CORS list with no origins', () => {
    expect(() => validateEnv({ CORS_ORIGINS: ' , ' })).toThrow(/CORS_ORIGINS/);
  });

  it('prefers APP_VERSION and falls back to the Render commit', () => {
    expect(
      validateEnv({ ...minimal, APP_VERSION: 'abc123', RENDER_GIT_COMMIT: 'def' }).APP_VERSION,
    ).toBe('abc123');
    expect(validateEnv({ ...minimal, RENDER_GIT_COMMIT: 'def456' }).APP_VERSION).toBe('def456');
  });

  it('rejects a build id with characters that could inject text into /health', () => {
    expect(() => validateEnv({ ...minimal, APP_VERSION: '<script>' })).toThrow(/APP_VERSION/);
  });

  it('requires a postgres DATABASE_URL without echoing it', () => {
    expect(() => validateEnv({ CORS_ORIGINS: minimal.CORS_ORIGINS })).toThrow(/DATABASE_URL/);

    const secretUrl = 'mysql://user:hunter2@db.example/lamma';
    expect(() => validateEnv({ ...minimal, DATABASE_URL: secretUrl })).toThrow(
      /DATABASE_URL: must be a postgres:\/\/ URL/,
    );
    expect(() => validateEnv({ ...minimal, DATABASE_URL: secretUrl })).not.toThrow(/hunter2/);
  });

  it('trusts one proxy hop only on Render', () => {
    expect(validateEnv({ ...minimal, RENDER: 'true' }).TRUST_PROXY_HOPS).toBe(1);
    expect(validateEnv({ ...minimal, RENDER: 'yes' }).TRUST_PROXY_HOPS).toBe(0);
  });
});
