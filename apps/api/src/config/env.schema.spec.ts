import { validateEnv } from './env.schema';

const DATABASE_URL = 'postgresql://lamma:lamma@localhost:5442/lamma';
const JWT_SECRET = 'test-secret-test-secret-test-secret-test';
const minimal = { CORS_ORIGINS: 'http://localhost:5173', DATABASE_URL, JWT_SECRET };

describe('validateEnv', () => {
  it('applies defaults to a minimal environment', () => {
    expect(validateEnv(minimal)).toEqual({
      NODE_ENV: 'development',
      API_PORT: 4000,
      CORS_ORIGINS: ['http://localhost:5173'],
      DATABASE_URL,
      LOG_LEVEL: 'info',
      RATE_LIMIT_PER_MINUTE: 120,
      AUTH_RATE_LIMIT_PER_MINUTE: 5,
      SEARCH_RATE_LIMIT_PER_MINUTE: 30,
      JWT_SECRET,
      JWT_ACCESS_TTL_SECONDS: 900,
      REFRESH_TOKEN_TTL_DAYS: 30,
      GOOGLE_CLIENT_IDS: [],
      GOOGLE_TOKEN_VERIFIER: 'google',
      VOICE_PROVIDER: 'fake',
      STORAGE_PROVIDER: 'fake',
      AVATAR_UPLOAD_RATE_LIMIT_PER_MINUTE: 10,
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

  describe('Google sign-in', () => {
    const WEB = '123-web.apps.googleusercontent.com';
    const ANDROID = '123-android.apps.googleusercontent.com';

    it('splits and trims the client id list', () => {
      expect(
        validateEnv({ ...minimal, GOOGLE_CLIENT_IDS: ` ${WEB} ,${ANDROID}, ` }).GOOGLE_CLIENT_IDS,
      ).toEqual([WEB, ANDROID]);
    });

    it('rejects something that is not an OAuth client id', () => {
      expect(() => validateEnv({ ...minimal, GOOGLE_CLIENT_IDS: 'my-secret' })).toThrow(
        /GOOGLE_CLIENT_IDS\.0/,
      );
    });

    it('allows the fake verifier only when NODE_ENV=test', () => {
      expect(
        validateEnv({ ...minimal, NODE_ENV: 'test', GOOGLE_TOKEN_VERIFIER: 'fake' })
          .GOOGLE_TOKEN_VERIFIER,
      ).toBe('fake');
      for (const NODE_ENV of ['development', 'production']) {
        expect(() => validateEnv({ ...minimal, NODE_ENV, GOOGLE_TOKEN_VERIFIER: 'fake' })).toThrow(
          /GOOGLE_TOKEN_VERIFIER: can only be "fake" when NODE_ENV=test/,
        );
      }
    });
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

  it('listens on PORT when the platform sets it, else on API_PORT', () => {
    expect(validateEnv({ ...minimal, PORT: '10000', API_PORT: '4001' }).API_PORT).toBe(10000);
    expect(validateEnv({ ...minimal, API_PORT: '4001' }).API_PORT).toBe(4001);
    expect(() => validateEnv({ ...minimal, PORT: '70000' })).toThrow(/PORT/);
  });

  it('requires a JWT_SECRET of at least 32 characters without echoing it', () => {
    expect(() => validateEnv({ CORS_ORIGINS: minimal.CORS_ORIGINS, DATABASE_URL })).toThrow(
      /JWT_SECRET/,
    );
    expect(() => validateEnv({ ...minimal, JWT_SECRET: 'short-secret' })).toThrow(
      /JWT_SECRET: must be at least 32 characters/,
    );
    expect(() => validateEnv({ ...minimal, JWT_SECRET: 'short-secret' })).not.toThrow(
      /short-secret/,
    );
  });

  it('parses the token lifetimes and the auth and search rate limits', () => {
    const env = validateEnv({
      ...minimal,
      JWT_ACCESS_TTL_SECONDS: '60',
      REFRESH_TOKEN_TTL_DAYS: '7',
      AUTH_RATE_LIMIT_PER_MINUTE: '10',
      SEARCH_RATE_LIMIT_PER_MINUTE: '12',
    });

    expect(env.JWT_ACCESS_TTL_SECONDS).toBe(60);
    expect(env.REFRESH_TOKEN_TTL_DAYS).toBe(7);
    expect(env.AUTH_RATE_LIMIT_PER_MINUTE).toBe(10);
    expect(env.SEARCH_RATE_LIMIT_PER_MINUTE).toBe(12);
    expect(() => validateEnv({ ...minimal, SEARCH_RATE_LIMIT_PER_MINUTE: '0' })).toThrow(
      /SEARCH_RATE_LIMIT_PER_MINUTE/,
    );
    expect(() => validateEnv({ ...minimal, JWT_ACCESS_TTL_SECONDS: '5' })).toThrow(
      /JWT_ACCESS_TTL_SECONDS/,
    );
  });

  it('trusts one proxy hop only on Render, unless TRUST_PROXY_HOPS says how many', () => {
    expect(validateEnv({ ...minimal, RENDER: 'true' }).TRUST_PROXY_HOPS).toBe(1);
    expect(validateEnv({ ...minimal, RENDER: 'yes' }).TRUST_PROXY_HOPS).toBe(0);
    expect(validateEnv({ ...minimal, TRUST_PROXY_HOPS: '1' }).TRUST_PROXY_HOPS).toBe(1);
    expect(
      validateEnv({ ...minimal, RENDER: 'true', TRUST_PROXY_HOPS: '0' }).TRUST_PROXY_HOPS,
    ).toBe(0);
    expect(() => validateEnv({ ...minimal, TRUST_PROXY_HOPS: '9' })).toThrow(/TRUST_PROXY_HOPS/);
  });

  it('keeps avatars in memory unless Vercel Blob has its token', () => {
    expect(validateEnv(minimal)).toMatchObject({ STORAGE_PROVIDER: 'fake' });
    expect(() => validateEnv({ ...minimal, STORAGE_PROVIDER: 'vercel-blob' })).toThrow(
      /BLOB_READ_WRITE_TOKEN: required when STORAGE_PROVIDER=vercel-blob/,
    );
    expect(
      validateEnv({ ...minimal, STORAGE_PROVIDER: 'vercel-blob', BLOB_READ_WRITE_TOKEN: 'tok' }),
    ).toMatchObject({ STORAGE_PROVIDER: 'vercel-blob', BLOB_READ_WRITE_TOKEN: 'tok' });
    expect(() => validateEnv({ ...minimal, STORAGE_PROVIDER: 's3' })).toThrow(/STORAGE_PROVIDER/);
  });

  it('runs voice with the fake provider unless LiveKit is fully configured', () => {
    expect(validateEnv(minimal)).toMatchObject({ VOICE_PROVIDER: 'fake' });
    expect(() => validateEnv({ ...minimal, VOICE_PROVIDER: 'livekit' })).toThrow(
      /LIVEKIT_URL: required[\s\S]*LIVEKIT_API_KEY: required[\s\S]*LIVEKIT_API_SECRET: required/,
    );
    const secret = 's'.repeat(32);
    expect(
      validateEnv({
        ...minimal,
        VOICE_PROVIDER: 'livekit',
        LIVEKIT_URL: 'wss://lamma.livekit.cloud',
        LIVEKIT_API_KEY: 'APIkey',
        LIVEKIT_API_SECRET: secret,
      }),
    ).toMatchObject({ VOICE_PROVIDER: 'livekit', LIVEKIT_API_KEY: 'APIkey' });
    expect(() => validateEnv({ ...minimal, LIVEKIT_URL: 'https://lamma.livekit.cloud' })).toThrow(
      /LIVEKIT_URL/,
    );
    expect(() => validateEnv({ ...minimal, LIVEKIT_API_SECRET: 'short-secret' })).toThrow(
      /LIVEKIT_API_SECRET: must be at least 32 characters/,
    );
    expect(() => validateEnv({ ...minimal, LIVEKIT_API_SECRET: 'short-secret' })).not.toThrow(
      /short-secret/,
    );
  });
});
