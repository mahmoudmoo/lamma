import { performance } from 'node:perf_hooks';

import { Test } from '@nestjs/testing';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { RoomStatus } from '../../src/generated/prisma/client';
import { MatchEvents } from '../../src/match/match.events';
import { MatchService } from '../../src/match/match.service';
import { MATCH_TIMING, type MatchTiming } from '../../src/match/match.tokens';
import { useTestDatabase } from '../db';
import {
  createBotSeat,
  createMatch,
  createRoom,
  createUser,
  DEFAULT_RULE_CONFIG,
} from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { App } from 'supertest/types';

/**
 * Load test for the match runtime (LAM-59), not part of CI: `pnpm --filter @lamma/api test:load`.
 * Plays LOAD_MATCHES (20) bot-only matches of LOAD_ROUNDS (3) rounds at once against the real
 * Postgres, with no bot delay, so the gap between two saved versions of a match is the server's
 * time for one move: the bot's choice, the engine, the save and the broadcast.
 */
const MATCHES = Number(process.env.LOAD_MATCHES ?? 20);
const ROUNDS = Number(process.env.LOAD_ROUNDS ?? 3);
const NO_DELAY: MatchTiming = { botDelayMinMs: 0, botDelayMaxMs: 0, betweenRoundsMs: 0 };

function percentile(sorted: readonly number[], p: number): number {
  const index = Math.min(sorted.length - 1, Math.ceil((p / 100) * sorted.length) - 1);
  return sorted.at(Math.max(0, index)) ?? Number.NaN;
}

describe('Match runtime load', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] })
      .overrideProvider(MATCH_TIMING)
      .useValue(NO_DELAY)
      .compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  it(`plays ${String(MATCHES)} bot-only matches at once`, async () => {
    const host = await createUser(db.prisma, { username: 'loadhost' });
    const matchIds: string[] = [];
    for (let i = 0; i < MATCHES; i += 1) {
      const room = await createRoom(db.prisma, host.id, {
        status: RoomStatus.PLAYING,
        ruleConfig: { ...DEFAULT_RULE_CONFIG, rounds: ROUNDS },
      });
      for (let seat = 0; seat < 4; seat += 1) {
        await createBotSeat(db.prisma, room.id, seat);
      }
      matchIds.push((await createMatch(db.prisma, room.id)).id);
    }

    // The first broadcast of each version, per match.
    const seen = new Map<string, Map<number, number>>(matchIds.map((id) => [id, new Map()]));
    const events = app.get(MatchEvents);
    const publish = events.event.bind(events);
    jest.spyOn(events, 'event').mockImplementation((matchId, payload) => {
      const versions = seen.get(matchId);
      if (versions !== undefined && !versions.has(payload.version)) {
        versions.set(payload.version, performance.now());
      }
      publish(matchId, payload);
    });

    const ended = new Set<string>();
    app.get(MatchService).onMatchEnded((roomId) => ended.add(roomId));
    const started = performance.now();
    await Promise.all(matchIds.map((id) => app.get(MatchService).start(id)));
    while (ended.size < MATCHES && performance.now() - started < 280_000) {
      await new Promise((resolve) => setTimeout(resolve, 50));
    }
    const elapsed = performance.now() - started;

    const gaps: number[] = [];
    for (const versions of seen.values()) {
      const times = [...versions.entries()].sort(([a], [b]) => a - b).map(([, time]) => time);
      for (let i = 1; i < times.length; i += 1) {
        gaps.push((times.at(i) ?? 0) - (times.at(i - 1) ?? 0));
      }
    }
    gaps.sort((a, b) => a - b);
    const ms = (value: number) => `${value.toFixed(1)} ms`;
    process.stdout.write(
      [
        `matches ${String(MATCHES)} (${String(ended.size)} ended), rounds ${String(ROUNDS)}`,
        `moves ${String(gaps.length)} in ${ms(elapsed)} (${(gaps.length / (elapsed / 1000)).toFixed(0)}/s)`,
        `move latency p50 ${ms(percentile(gaps, 50))}, p95 ${ms(percentile(gaps, 95))}, p99 ${ms(percentile(gaps, 99))}, max ${ms(gaps.at(-1) ?? 0)}`,
        '',
      ].join('\n'),
    );
    expect(ended.size).toBe(MATCHES);
  }, 300_000);
});
