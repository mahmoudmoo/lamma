import { Injectable, type OnModuleDestroy } from '@nestjs/common';

import { AppConfigService } from '../config/app-config.service';
import { PrismaClient } from '../generated/prisma/client';
import { prismaClientOptions } from './prisma-client';

/**
 * The API's single Prisma client. Only repositories may inject it (module pattern, Standards §3).
 *
 * It connects lazily on the first query, so the API boots (and `/health` answers) while the
 * database is still starting. On shutdown (`enableShutdownHooks` in app.setup.ts) it closes the
 * pool, so in-flight queries finish and Postgres keeps no orphaned connections.
 */
@Injectable()
export class PrismaService extends PrismaClient implements OnModuleDestroy {
  constructor(config: AppConfigService) {
    super(prismaClientOptions(config.get('DATABASE_URL')));
  }

  async onModuleDestroy(): Promise<void> {
    await this.$disconnect();
  }
}
