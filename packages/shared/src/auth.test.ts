import {
  AUTH_EXPIRED_EVENT,
  AuthResponseSchema,
  EmailSchema,
  GoogleSignInBodySchema,
  LoginBodySchema,
  MeSchema,
  PASSWORD_MAX_LENGTH,
  PASSWORD_MIN_LENGTH,
  PasswordSchema,
  RefreshBodySchema,
  RefreshTokenSchema,
  RegisterBodySchema,
  SocketAuthError,
  SocketAuthSchema,
} from './auth';

const ME = {
  id: '0b8f5a52-4c1e-4d3e-9a51-2f6b5c7d8e9f',
  email: 'nour@example.com',
  username: null,
  displayName: 'nour',
  avatarUrl: null,
  needsOnboarding: true,
};

describe('RegisterBodySchema', () => {
  it('normalizes the email (trim + lower case)', () => {
    expect(
      RegisterBodySchema.parse({ email: '  Nour@Example.COM ', password: 'correct horse' }),
    ).toEqual({ email: 'nour@example.com', password: 'correct horse' });
  });

  it('strips unknown keys (no mass assignment)', () => {
    expect(
      RegisterBodySchema.parse({ email: 'a@b.co', password: '12345678', username: 'admin' }),
    ).toEqual({ email: 'a@b.co', password: '12345678' });
  });

  it.each([
    ['an invalid email', { email: 'not-an-email', password: '12345678' }],
    ['a too-short password', { email: 'a@b.co', password: 'x'.repeat(PASSWORD_MIN_LENGTH - 1) }],
    ['a too-long password', { email: 'a@b.co', password: 'x'.repeat(PASSWORD_MAX_LENGTH + 1) }],
    ['a missing password', { email: 'a@b.co' }],
  ])('rejects %s', (_label, body) => {
    expect(RegisterBodySchema.safeParse(body).success).toBe(false);
  });

  it('accepts the policy bounds', () => {
    for (const length of [PASSWORD_MIN_LENGTH, PASSWORD_MAX_LENGTH]) {
      expect(
        RegisterBodySchema.safeParse({ email: 'a@b.co', password: 'x'.repeat(length) }).success,
      ).toBe(true);
    }
  });
});

describe('LoginBodySchema', () => {
  it('does not enforce the password policy (a short password is just wrong)', () => {
    expect(LoginBodySchema.safeParse({ email: 'a@b.co', password: 'short' }).success).toBe(true);
  });

  it('rejects an empty password', () => {
    expect(LoginBodySchema.safeParse({ email: 'a@b.co', password: '' }).success).toBe(false);
  });
});

describe('RefreshBodySchema', () => {
  it.each([[{}], [{ refreshToken: '' }], [{ refreshToken: 'x'.repeat(257) }]])(
    'rejects %j',
    (body) => {
      expect(RefreshBodySchema.safeParse(body).success).toBe(false);
    },
  );
});

describe('GoogleSignInBodySchema', () => {
  it('keeps only the ID token: a client-sent email is never trusted', () => {
    expect(
      GoogleSignInBodySchema.parse({
        idToken: ' header.payload.sig ',
        email: 'boss@lamma.example',
      }),
    ).toEqual({ idToken: 'header.payload.sig' });
  });

  it.each([[{}], [{ idToken: '' }], [{ idToken: '   ' }], [{ idToken: 'x'.repeat(4097) }]])(
    'rejects %j',
    (body) => {
      expect(GoogleSignInBodySchema.safeParse(body).success).toBe(false);
    },
  );
});

describe('AuthResponseSchema / MeSchema', () => {
  it('accepts a session for a player who still needs onboarding', () => {
    const body = { accessToken: 'a.b.c', refreshToken: 'opaque', user: ME };
    expect(AuthResponseSchema.parse(body)).toEqual(body);
  });

  it('requires needsOnboarding', () => {
    expect(MeSchema.safeParse({ ...ME, needsOnboarding: undefined }).success).toBe(false);
  });
});

describe('SocketAuthSchema', () => {
  it('requires a non-empty token', () => {
    expect(SocketAuthSchema.safeParse({}).success).toBe(false);
    expect(SocketAuthSchema.safeParse({ token: 'a.b.c' }).success).toBe(true);
  });
});

describe('building blocks', () => {
  it('caps emails at 254 characters', () => {
    expect(EmailSchema.safeParse(`${'a'.repeat(250)}@b.co`).success).toBe(false);
  });

  it('enforces the password policy on its own schema', () => {
    expect(PasswordSchema.safeParse('x'.repeat(PASSWORD_MIN_LENGTH)).success).toBe(true);
    expect(PasswordSchema.safeParse('x'.repeat(PASSWORD_MAX_LENGTH + 1)).success).toBe(false);
  });

  it('bounds refresh tokens', () => {
    expect(RefreshTokenSchema.safeParse('x'.repeat(256)).success).toBe(true);
    expect(RefreshTokenSchema.safeParse('').success).toBe(false);
  });

  it('names the socket auth event and connect errors the client branches on', () => {
    expect(AUTH_EXPIRED_EVENT).toBe('auth:expired');
    expect(SocketAuthError).toEqual({ UNAUTHORIZED: 'UNAUTHORIZED', AUTH_EXPIRED: 'AUTH_EXPIRED' });
  });
});
