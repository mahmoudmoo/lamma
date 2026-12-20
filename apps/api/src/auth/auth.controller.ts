import { Body, Controller, HttpCode, HttpStatus, Post } from '@nestjs/common';

import type { AuthResponse } from '@lamma/shared';

import { AuthRateLimited } from './auth-rate-limit';
import { AuthService } from './auth.service';
import { Public } from './decorators/public.decorator';
import { GoogleSignInDto, LoginDto, RefreshDto, RegisterDto } from './dto/auth.dto';
import { GoogleAuthService } from './google-auth.service';

/**
 * Session endpoints (email + password, Google) (bearer tokens in JSON bodies only, no cookies). HTTP only:
 * every decision lives in `AuthService`. Bodies are validated by the global `ZodValidationPipe`
 * (400 `VALIDATION_ERROR`); every route is under the strict per-IP auth rate limit.
 */
@Public()
@AuthRateLimited()
@Controller('auth')
export class AuthController {
  constructor(
    private readonly auth: AuthService,
    private readonly google: GoogleAuthService,
  ) {}

  /** 201 tokens + user · 409 `EMAIL_TAKEN`. */
  @Post('register')
  @HttpCode(HttpStatus.CREATED)
  register(@Body() body: RegisterDto): Promise<AuthResponse> {
    return this.auth.register(body);
  }

  /** 200 tokens + user · 401 `INVALID_CREDENTIALS` (same answer for an unknown email). */
  @Post('login')
  @HttpCode(HttpStatus.OK)
  login(@Body() body: LoginDto): Promise<AuthResponse> {
    return this.auth.login(body);
  }

  /**
   * 200 tokens + user (`needsOnboarding` for a new player) · 401 `GOOGLE_TOKEN_INVALID` ·
   * 403 `GOOGLE_EMAIL_UNVERIFIED` · 409 `GOOGLE_ACCOUNT_CONFLICT` · 503 `GOOGLE_SIGN_IN_DISABLED`.
   */
  @Post('google')
  @HttpCode(HttpStatus.OK)
  googleSignIn(@Body() body: GoogleSignInDto): Promise<AuthResponse> {
    return this.google.signIn(body);
  }

  /** 200 new pair · 401 `SESSION_EXPIRED` (unknown, expired, or reused: family revoked). */
  @Post('refresh')
  @HttpCode(HttpStatus.OK)
  refresh(@Body() body: RefreshDto): Promise<AuthResponse> {
    return this.auth.refresh(body.refreshToken);
  }

  /** 204, whether or not the token was live. */
  @Post('logout')
  @HttpCode(HttpStatus.NO_CONTENT)
  async logout(@Body() body: RefreshDto): Promise<void> {
    await this.auth.logout(body.refreshToken);
  }
}
