import { JwtService } from '@nestjs/jwt';

import { TokenService } from './token.service';

import type { AppConfigService } from '../config/app-config.service';

const SECRET = 'unit-secret-unit-secret-unit-secret';
const USER_ID = '0b8f5a52-4c1e-4d3e-9a51-2f6b5c7d8e9f';
const NOW = new Date('2026-12-18T10:00:00Z');

function makeService(env: Record<string, unknown> = {}): TokenService {
  const values = new Map<string, unknown>(
    Object.entries({
      JWT_SECRET: SECRET,
      JWT_ACCESS_TTL_SECONDS: 900,
      REFRESH_TOKEN_TTL_DAYS: 30,
      ...env,
    }),
  );
  const config = { get: (key: string) => values.get(key) } as unknown as AppConfigService;
  return new TokenService(config);
}

const jwt = new JwtService();
const SIGN_DEFAULTS = { issuer: 'lamma-api', audience: 'lamma-app' } as const;

describe('TokenService', () => {
  beforeEach(() => {
    jest.useFakeTimers({ now: NOW });
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  describe('access tokens', () => {
    it('signs an HS256 token for the user that expires after the configured TTL', () => {
      const service = makeService();
      const token = service.signAccessToken(USER_ID);

      const check = service.checkAccessToken(token);

      expect(check).toEqual({
        status: 'valid',
        token: { userId: USER_ID, expiresAt: NOW.getTime() + 900_000 },
      });
      expect(service.verifyAccessToken(token)).toEqual({ userId: USER_ID });
      expect(JSON.parse(Buffer.from(token.split('.')[0] ?? '', 'base64url').toString())).toEqual({
        alg: 'HS256',
        typ: 'JWT',
      });
    });

    it('reports an expired token as expired', () => {
      const service = makeService();
      const token = service.signAccessToken(USER_ID);
      jest.setSystemTime(NOW.getTime() + 901_000);

      expect(service.checkAccessToken(token)).toEqual({ status: 'expired' });
      expect(service.verifyAccessToken(token)).toBeNull();
    });

    it.each([
      ['missing', undefined],
      ['empty', ''],
      ['malformed', 'not-a-jwt'],
    ])('rejects a %s token', (_label, token) => {
      expect(makeService().checkAccessToken(token)).toEqual({ status: 'invalid' });
    });

    it('rejects a token signed with another secret', () => {
      const forged = jwt.sign(
        { sub: USER_ID },
        { secret: 'another-secret-another-secret-12345', expiresIn: 60, ...SIGN_DEFAULTS },
      );

      expect(makeService().checkAccessToken(forged)).toEqual({ status: 'invalid' });
    });

    it('rejects an expired token signed with another secret as invalid, not expired', () => {
      const forged = jwt.sign(
        { sub: USER_ID, exp: Math.floor(NOW.getTime() / 1000) - 60 },
        { secret: 'another-secret-another-secret-12345', ...SIGN_DEFAULTS },
      );

      expect(makeService().checkAccessToken(forged)).toEqual({ status: 'invalid' });
    });

    it('rejects an unsigned (alg: none) token (algorithm confusion)', () => {
      const header = Buffer.from(JSON.stringify({ alg: 'none', typ: 'JWT' })).toString('base64url');
      const payload = Buffer.from(
        JSON.stringify({
          sub: USER_ID,
          exp: Math.floor(NOW.getTime() / 1000) + 60,
          iss: 'lamma-api',
          aud: 'lamma-app',
        }),
      ).toString('base64url');

      expect(makeService().checkAccessToken(`${header}.${payload}.`)).toEqual({
        status: 'invalid',
      });
    });

    it('rejects a token for another audience or issuer', () => {
      const wrongAudience = jwt.sign(
        { sub: USER_ID },
        { secret: SECRET, expiresIn: 60, issuer: 'lamma-api', audience: 'someone-else' },
      );
      const wrongIssuer = jwt.sign(
        { sub: USER_ID },
        { secret: SECRET, expiresIn: 60, issuer: 'evil', audience: 'lamma-app' },
      );

      expect(makeService().checkAccessToken(wrongAudience)).toEqual({ status: 'invalid' });
      expect(makeService().checkAccessToken(wrongIssuer)).toEqual({ status: 'invalid' });
    });

    it('rejects a correctly signed token with bad claims', () => {
      const notAUuid = jwt.sign({ sub: 'u1' }, { secret: SECRET, expiresIn: 60, ...SIGN_DEFAULTS });

      expect(makeService().checkAccessToken(notAUuid)).toEqual({ status: 'invalid' });
    });

    it('exposes the configured lifetimes', () => {
      const service = makeService({ JWT_ACCESS_TTL_SECONDS: 60, REFRESH_TOKEN_TTL_DAYS: 2 });

      expect(service.accessTokenTtlSeconds).toBe(60);
      expect(service.refreshTokenTtlMs).toBe(2 * 86_400_000);
    });
  });

  describe('refresh tokens', () => {
    it('generates a 256-bit opaque token and stores only its SHA-256', () => {
      const service = makeService();
      const { token, hash } = service.generateRefreshToken();

      expect(Buffer.from(token, 'base64url')).toHaveLength(32);
      expect(hash).toMatch(/^[0-9a-f]{64}$/);
      expect(hash).toBe(service.hashRefreshToken(token));
      expect(service.generateRefreshToken().token).not.toBe(token);
    });

    it('creates a new family id per sign-in', () => {
      const service = makeService();

      expect(service.newFamilyId()).not.toBe(service.newFamilyId());
    });

    it('compares hashes in constant time and fails on different or empty input', () => {
      const service = makeService();
      const hash = service.hashRefreshToken('a');

      expect(service.hashesEqual(hash, hash)).toBe(true);
      expect(service.hashesEqual(hash, service.hashRefreshToken('b'))).toBe(false);
      expect(service.hashesEqual(hash, 'abcd')).toBe(false);
      expect(service.hashesEqual('', '')).toBe(false);
    });
  });
});
