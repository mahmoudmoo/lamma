import { Module } from '@nestjs/common';
import { APP_FILTER, APP_GUARD, APP_PIPE } from '@nestjs/core';
import { ThrottlerModule } from '@nestjs/throttler';
import { LoggerModule } from 'nestjs-pino';

import { authThrottler } from './auth/auth-rate-limit';
import { AuthModule } from './auth/auth.module';
import { ChatModule } from './chat/chat.module';
import { AllExceptionsFilter } from './common/filters/all-exceptions.filter';
import { buildPinoParams } from './common/logging/pino.config';
import { ZodValidationPipe } from './common/pipes/zod-validation.pipe';
import { HttpThrottlerGuard } from './common/throttler/http-throttler.guard';
import { AppConfigService } from './config/app-config.service';
import { AppConfigModule } from './config/config.module';
import { DatabaseModule } from './database/database.module';
import { FriendsModule } from './friends/friends.module';
import { HealthModule } from './health/health.module';
import { HistoryModule } from './history/history.module';
import { RoomsModule } from './rooms/rooms.module';
import { StickersModule } from './stickers/stickers.module';
import { UsersModule } from './users/users.module';
import { VoiceModule } from './voice/voice.module';
import { WalletModule } from './wallet/wallet.module';

@Module({
  imports: [
    AppConfigModule,
    DatabaseModule,
    LoggerModule.forRootAsync({
      inject: [AppConfigService],
      useFactory: (config: AppConfigService) =>
        buildPinoParams({ LOG_LEVEL: config.get('LOG_LEVEL'), NODE_ENV: config.get('NODE_ENV') }),
    }),
    // Threat: request floods and brute force. A global per-IP budget on every HTTP route, plus the
    // strict `auth` budget (Standards §10: 5/min/IP) on routes marked @AuthRateLimited(); search
    // and upload limits come with their features. In-memory storage is enough for the single v1
    // instance (Standards §9).
    ThrottlerModule.forRootAsync({
      inject: [AppConfigService],
      useFactory: (config: AppConfigService) => ({
        throttlers: [
          { name: 'global', ttl: 60_000, limit: config.get('RATE_LIMIT_PER_MINUTE') },
          authThrottler(config.get('AUTH_RATE_LIMIT_PER_MINUTE')),
        ],
      }),
    }),
    HealthModule,
    AuthModule,
    UsersModule,
    FriendsModule,
    HistoryModule,
    RoomsModule,
    ChatModule,
    StickersModule,
    VoiceModule,
    WalletModule,
  ],
  providers: [
    { provide: APP_GUARD, useClass: HttpThrottlerGuard },
    { provide: APP_FILTER, useClass: AllExceptionsFilter },
    // Validates every Zod-DTO body/query/param; unknown keys are stripped (Standards §10).
    { provide: APP_PIPE, useClass: ZodValidationPipe },
  ],
})
export class AppModule {}
