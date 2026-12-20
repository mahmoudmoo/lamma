import { Module } from '@nestjs/common';
import { APP_GUARD } from '@nestjs/core';

import { UsersModule } from '../users/users.module';
import { AuthIdentityRepository } from './auth-identity.repository';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';
import { googleTokenVerifierProvider } from './google/google-verifier.provider';
import { GoogleAuthService } from './google-auth.service';
import { JwtAuthGuard } from './guards/jwt-auth.guard';
import { WsAuthGuard } from './guards/ws-auth.guard';
import { PasswordHasher } from './password-hasher';
import { RefreshTokenRepository } from './refresh-token.repository';
import { TokenService } from './token.service';
import { SocketAuthenticator } from './ws/socket-auth';

@Module({
  imports: [UsersModule],
  controllers: [AuthController],
  providers: [
    AuthService,
    GoogleAuthService,
    AuthIdentityRepository,
    googleTokenVerifierProvider,
    PasswordHasher,
    TokenService,
    RefreshTokenRepository,
    SocketAuthenticator,
    WsAuthGuard,
    // Every HTTP route is private unless marked @Public().
    { provide: APP_GUARD, useClass: JwtAuthGuard },
  ],
  exports: [AuthService, TokenService, SocketAuthenticator, WsAuthGuard],
})
export class AuthModule {}
