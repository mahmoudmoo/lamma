import { AuthController } from './auth.controller';
import { GoogleSignInDto, LoginDto, RefreshDto, RegisterDto } from './dto/auth.dto';

import type { AuthService } from './auth.service';
import type { GoogleAuthService } from './google-auth.service';

const RESPONSE = {
  accessToken: 'access.jwt',
  refreshToken: 'raw-refresh',
  user: {
    id: 'u1',
    email: 'nour.s@lamma.example',
    username: null,
    displayName: 'nour.s',
    avatarUrl: null,
    needsOnboarding: true,
  },
};

function setup() {
  const auth = {
    register: jest.fn().mockResolvedValue(RESPONSE),
    login: jest.fn().mockResolvedValue(RESPONSE),
    refresh: jest.fn().mockResolvedValue(RESPONSE),
    logout: jest.fn().mockResolvedValue(undefined),
  };
  const google = { signIn: jest.fn().mockResolvedValue(RESPONSE) };
  return {
    auth,
    google,
    controller: new AuthController(
      auth as unknown as AuthService,
      google as unknown as GoogleAuthService,
    ),
  };
}

describe('AuthController', () => {
  const fields = { email: 'nour.s@lamma.example', password: 'correct horse' };
  const registerBody = Object.assign(new RegisterDto(), fields);
  const credentials = Object.assign(new LoginDto(), fields);
  const refreshBody = Object.assign(new RefreshDto(), { refreshToken: 'raw' });

  it('registers with the validated body', async () => {
    const { auth, controller } = setup();

    await expect(controller.register(registerBody)).resolves.toBe(RESPONSE);
    expect(auth.register).toHaveBeenCalledWith(registerBody);
  });

  it('logs in with the validated body', async () => {
    const { auth, controller } = setup();

    await expect(controller.login(credentials)).resolves.toBe(RESPONSE);
    expect(auth.login).toHaveBeenCalledWith(credentials);
  });

  it('signs in with Google using only the validated ID token', async () => {
    const { google, controller } = setup();
    const body = Object.assign(new GoogleSignInDto(), { idToken: 'google.id.token' });

    await expect(controller.googleSignIn(body)).resolves.toBe(RESPONSE);
    expect(google.signIn).toHaveBeenCalledWith(body);
  });

  it('refreshes with the token from the body', async () => {
    const { auth, controller } = setup();

    await expect(controller.refresh(refreshBody)).resolves.toBe(RESPONSE);
    expect(auth.refresh).toHaveBeenCalledWith('raw');
  });

  it('logs out with the token from the body and answers nothing', async () => {
    const { auth, controller } = setup();

    await expect(controller.logout(refreshBody)).resolves.toBeUndefined();
    expect(auth.logout).toHaveBeenCalledWith('raw');
  });

  it('propagates service errors (mapped to HTTP by the exception filter)', async () => {
    const { auth, controller } = setup();
    auth.login.mockRejectedValue(new Error('boom'));

    await expect(controller.login(credentials)).rejects.toThrow('boom');
  });
});
