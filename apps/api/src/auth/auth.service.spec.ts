import { ConflictException, Logger, type UnauthorizedException } from '@nestjs/common';

import { EmailTakenError, type UserRecord, type UsersRepository } from '../users/users.repository';
import { AuthService, defaultDisplayName } from './auth.service';

import type { PasswordHasher } from './password-hasher';
import type { RefreshTokenRepository, StoredRefreshToken } from './refresh-token.repository';
import type { TokenService } from './token.service';

const NOW = new Date('2026-12-18T10:00:00Z');
const DAY_MS = 86_400_000;

const player: UserRecord = {
  id: 'u1',
  email: 'nour.s@lamma.example',
  passwordHash: '$argon2id$stored',
  username: null,
  displayName: 'nour.s',
  avatarUrl: null,
  usernameChangedAt: null,
};

const storedToken: StoredRefreshToken = {
  id: 'rt1',
  userId: 'u1',
  familyId: 'fam1',
  tokenHash: 'aa',
  expiresAt: new Date(NOW.getTime() + DAY_MS),
  revokedAt: null,
};

const ME = {
  id: 'u1',
  email: 'nour.s@lamma.example',
  username: null,
  displayName: 'nour.s',
  avatarUrl: null,
  needsOnboarding: true,
};

function setup() {
  const users = {
    findByEmail: jest.fn().mockResolvedValue(player),
    findById: jest.fn().mockResolvedValue(player),
    createWithPassword: jest.fn().mockResolvedValue(player),
  };
  const refreshTokens = {
    create: jest.fn().mockResolvedValue(storedToken),
    findByHash: jest.fn().mockResolvedValue(storedToken),
    rotate: jest.fn().mockResolvedValue({ ...storedToken, id: 'rt2' }),
    revoke: jest.fn().mockResolvedValue(undefined),
    revokeFamily: jest.fn().mockResolvedValue(3),
  };
  const passwords = {
    hash: jest.fn().mockResolvedValue('$argon2id$new'),
    verify: jest.fn().mockResolvedValue(true),
    verifyDummy: jest.fn().mockResolvedValue(false),
  };
  const tokens = {
    signAccessToken: jest.fn().mockReturnValue('access.jwt'),
    generateRefreshToken: jest.fn().mockReturnValue({ token: 'raw-refresh', hash: 'bb' }),
    newFamilyId: jest.fn().mockReturnValue('fam-new'),
    hashRefreshToken: jest.fn().mockReturnValue('aa'),
    hashesEqual: jest.fn((a: string, b: string) => a === b),
    refreshTokenTtlMs: 30 * DAY_MS,
  };
  const service = new AuthService(
    users as unknown as UsersRepository,
    refreshTokens as unknown as RefreshTokenRepository,
    passwords as unknown as PasswordHasher,
    tokens as unknown as TokenService,
  );
  return { service, users, refreshTokens, passwords, tokens };
}

async function errorCodeOf(promise: Promise<unknown>): Promise<unknown> {
  try {
    await promise;
  } catch (error) {
    return ((error as UnauthorizedException).getResponse() as { code: string }).code;
  }
  throw new Error('expected a rejection');
}

describe('AuthService', () => {
  beforeEach(() => {
    jest.useFakeTimers({ now: NOW });
    jest.spyOn(Logger.prototype, 'warn').mockImplementation(() => undefined);
  });

  afterEach(() => {
    jest.useRealTimers();
    jest.restoreAllMocks();
  });

  describe('register', () => {
    it('hashes the password, creates the account without a username and starts a session', async () => {
      const { service, users, refreshTokens, passwords } = setup();

      const result = await service.register({
        email: 'nour.s@lamma.example',
        password: 'correct horse',
      });

      expect(passwords.hash).toHaveBeenCalledWith('correct horse');
      expect(users.createWithPassword).toHaveBeenCalledWith({
        email: 'nour.s@lamma.example',
        passwordHash: '$argon2id$new',
        displayName: 'nour.s',
      });
      expect(refreshTokens.create).toHaveBeenCalledWith({
        userId: 'u1',
        familyId: 'fam-new',
        tokenHash: 'bb',
        expiresAt: new Date(NOW.getTime() + 30 * DAY_MS),
      });
      expect(result).toEqual({ accessToken: 'access.jwt', refreshToken: 'raw-refresh', user: ME });
    });

    it('answers 409 EMAIL_TAKEN for a registered email', async () => {
      const { service, users } = setup();
      users.createWithPassword.mockRejectedValue(new EmailTakenError());

      const promise = service.register({ email: 'nour.s@lamma.example', password: '12345678' });

      await expect(promise).rejects.toThrow(ConflictException);
      await expect(errorCodeOf(promise)).resolves.toBe('EMAIL_TAKEN');
    });

    it('rethrows unexpected database errors', async () => {
      const { service, users } = setup();
      users.createWithPassword.mockRejectedValue(new Error('db down'));

      await expect(
        service.register({ email: 'nour.s@lamma.example', password: '12345678' }),
      ).rejects.toThrow('db down');
    });
  });

  describe('login', () => {
    it('starts a session for the right password', async () => {
      const { service, passwords } = setup();

      const result = await service.login({ email: 'nour.s@lamma.example', password: 'pw' });

      expect(passwords.verify).toHaveBeenCalledWith('$argon2id$stored', 'pw');
      expect(result.accessToken).toBe('access.jwt');
    });

    it('answers INVALID_CREDENTIALS for a wrong password and logs a masked email only', async () => {
      const { service, passwords } = setup();
      passwords.verify.mockResolvedValue(false);
      const warn = jest.spyOn(Logger.prototype, 'warn');

      await expect(
        errorCodeOf(service.login({ email: 'nour.s@lamma.example', password: 'nope' })),
      ).resolves.toBe('INVALID_CREDENTIALS');
      expect(JSON.stringify(warn.mock.calls)).not.toContain('nour.s@');
      expect(JSON.stringify(warn.mock.calls)).toContain('n***@lamma.example');
    });

    it('runs a dummy verification for an unknown email (no timing oracle)', async () => {
      const { service, users, passwords } = setup();
      users.findByEmail.mockResolvedValue(null);

      await expect(
        errorCodeOf(service.login({ email: 'ghost@lamma.example', password: 'pw' })),
      ).resolves.toBe('INVALID_CREDENTIALS');
      expect(passwords.verifyDummy).toHaveBeenCalledWith('pw');
      expect(passwords.verify).not.toHaveBeenCalled();
    });

    it('treats a Google-only account (no password) like an unknown email', async () => {
      const { service, users, passwords } = setup();
      users.findByEmail.mockResolvedValue({ ...player, passwordHash: null });

      await expect(
        errorCodeOf(service.login({ email: 'nour.s@lamma.example', password: 'pw' })),
      ).resolves.toBe('INVALID_CREDENTIALS');
      expect(passwords.verifyDummy).toHaveBeenCalled();
    });
  });

  describe('refresh', () => {
    it('rotates the token within its family and issues a new pair', async () => {
      const { service, refreshTokens } = setup();

      const result = await service.refresh('raw-old');

      expect(refreshTokens.rotate).toHaveBeenCalledWith('rt1', {
        userId: 'u1',
        familyId: 'fam1',
        tokenHash: 'bb',
        expiresAt: new Date(NOW.getTime() + 30 * DAY_MS),
      });
      expect(result).toEqual({ accessToken: 'access.jwt', refreshToken: 'raw-refresh', user: ME });
    });

    it('rejects an unknown token', async () => {
      const { service, refreshTokens } = setup();
      refreshTokens.findByHash.mockResolvedValue(null);

      await expect(errorCodeOf(service.refresh('raw'))).resolves.toBe('SESSION_EXPIRED');
    });

    it('rejects a stored token whose hash does not match exactly', async () => {
      const { service, tokens } = setup();
      tokens.hashesEqual.mockReturnValue(false);

      await expect(errorCodeOf(service.refresh('raw'))).resolves.toBe('SESSION_EXPIRED');
    });

    it('revokes the whole family when a rotated token is reused', async () => {
      const { service, refreshTokens } = setup();
      refreshTokens.findByHash.mockResolvedValue({ ...storedToken, revokedAt: NOW });

      await expect(errorCodeOf(service.refresh('raw'))).resolves.toBe('SESSION_EXPIRED');
      expect(refreshTokens.revokeFamily).toHaveBeenCalledWith('fam1');
      expect(refreshTokens.rotate).not.toHaveBeenCalled();
    });

    it('rejects an expired token', async () => {
      const { service, refreshTokens } = setup();
      refreshTokens.findByHash.mockResolvedValue({ ...storedToken, expiresAt: NOW });

      await expect(errorCodeOf(service.refresh('raw'))).resolves.toBe('SESSION_EXPIRED');
      expect(refreshTokens.revokeFamily).not.toHaveBeenCalled();
    });

    it('rejects a token whose user no longer exists', async () => {
      const { service, users } = setup();
      users.findById.mockResolvedValue(null);

      await expect(errorCodeOf(service.refresh('raw'))).resolves.toBe('SESSION_EXPIRED');
    });

    it('treats a lost rotation race as reuse and revokes the family', async () => {
      const { service, refreshTokens } = setup();
      refreshTokens.rotate.mockResolvedValue(null);

      await expect(errorCodeOf(service.refresh('raw'))).resolves.toBe('SESSION_EXPIRED');
      expect(refreshTokens.revokeFamily).toHaveBeenCalledWith('fam1');
    });
  });

  describe('logout', () => {
    it('revokes the family of a known token', async () => {
      const { service, refreshTokens } = setup();

      await service.logout('raw');

      expect(refreshTokens.revokeFamily).toHaveBeenCalledWith('fam1');
    });

    it('does nothing for an unknown token', async () => {
      const { service, refreshTokens } = setup();
      refreshTokens.findByHash.mockResolvedValue(null);

      await expect(service.logout('raw')).resolves.toBeUndefined();
      expect(refreshTokens.revokeFamily).not.toHaveBeenCalled();
    });

    it('does nothing when the stored hash does not match exactly', async () => {
      const { service, refreshTokens, tokens } = setup();
      tokens.hashesEqual.mockReturnValue(false);

      await service.logout('raw');

      expect(refreshTokens.revokeFamily).not.toHaveBeenCalled();
    });
  });
});

describe('defaultDisplayName', () => {
  it.each([
    ['nour.s@lamma.example', 'nour.s'],
    ['@lamma.example', 'Player'],
    ['no-at-sign', 'Player'],
    [`${'k'.repeat(40)}@lamma.example`, 'k'.repeat(30)],
  ])('%s → %s', (email, expected) => {
    expect(defaultDisplayName(email)).toBe(expected);
  });
});
