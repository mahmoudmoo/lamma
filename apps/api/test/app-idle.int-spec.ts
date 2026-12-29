import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';

import { AppModule } from '../src/app.module';
import { configureApp } from '../src/app.setup';
import { MatchService } from '../src/match/match.service';
import { MATCH_TIMING, type MatchTiming } from '../src/match/match.tokens';
import { RoomsService } from '../src/rooms/rooms.service';
import { appIdle } from './app-idle';
import { truncateAll, useTestDatabase } from './db';
import { createUser } from './factories';

import type { INestApplication } from '@nestjs/common';

/** Bots that move all the time, so a match left running is writing whenever it is looked at. */
const BUSY_TIMING: MatchTiming = {
  botDelayMinMs: 1,
  botDelayMaxMs: 5,
  betweenRoundsMs: 5,
  turnTimeoutMs: 5,
};

describe('appIdle (test cleanup)', () => {
  let app: INestApplication;
  const db = useTestDatabase(() => app);

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(MATCH_TIMING)
      .useValue(BUSY_TIMING)
      .compile();
    app = moduleRef.createNestApplication();
    configureApp(app);
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  // A match starts after `room:start` has answered, so a test can end while it is still starting.
  // Emptying the tables then deadlocked with it (CI, LAM-74) and its later moves hit the next test.
  it('leaves no match starting or playing, so the tables can be emptied', async () => {
    const rooms = app.get(RoomsService);
    for (let i = 0; i < 10; i++) {
      const host = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
      await rooms.create(host.id, 'ESTIMATION', ['ESTIMATION']);
      const state = await rooms.start(host.id);

      await appIdle(app, db.prisma);

      expect(app.get(MatchService).matchOfRoom(state.id)).toBeNull();
      const before = await db.prisma.gameSnapshot.findMany({ select: { version: true } });
      await new Promise((resolve) => setTimeout(resolve, 50));
      await expect(db.prisma.gameSnapshot.findMany({ select: { version: true } })).resolves.toEqual(
        before,
      );
      await truncateAll(db.prisma);
    }
  });
});
