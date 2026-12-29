import { randomUUID } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

import { Client } from 'pg';

import { createMatch, gameFor, resolveRuleConfig, toSnapshot } from '@lamma/engine';
import { SeededRng } from '@lamma/engine/testing';

import { createPrismaClient } from '../../src/database/prisma-client';
import { MatchRepository } from '../../src/match/match.repository';
import { toLobbyState } from '../../src/rooms/lobby-state';
import { RoomsRepository } from '../../src/rooms/rooms.repository';
import { testDatabaseUrl } from '../db';
import { DEFAULT_RULE_CONFIG } from '../factories';

import type { PrismaService } from '../../src/database/prisma.service';
import type { PrismaClient } from '../../src/generated/prisma/client';

const MIGRATIONS = join(__dirname, '../../prisma/migrations');
const GAME_TYPE = '20261229120000_game_type';

function sqlOf(migration: string): string {
  // eslint-disable-next-line security/detect-non-literal-fs-filename -- our own migrations folder
  return readFileSync(join(MIGRATIONS, migration, 'migration.sql'), 'utf8');
}

/** LAM-71: production already had rooms, matches and snapshots when `gameType` arrived. */
describe('game type migration on a database in use (integration)', () => {
  const name = `game_type_${randomUUID().replaceAll('-', '')}`;
  const url = new URL(testDatabaseUrl());
  url.pathname = `/${name}`;
  let admin: Client;
  let sql: Client;
  let prisma: PrismaClient;

  const user = randomUUID();
  const live = { room: randomUUID(), match: randomUUID() };
  const done = { room: randomUUID(), match: randomUUID() };
  const saved = toSnapshot(createMatch(resolveRuleConfig(), { rng: new SeededRng(71) }, 2).state);

  /** Writes a room and its match the way the API before LAM-71 does: no `gameType` anywhere. */
  async function insertAsOldApi(
    ids: { room: string; match: string },
    code: string,
    playing: boolean,
  ) {
    await sql.query(
      `INSERT INTO "Room" ("id", "code", "hostId", "status", "ruleConfig", "updatedAt")
       VALUES ($1, $2, $3, $4, $5, now())`,
      [ids.room, code, user, playing ? 'PLAYING' : 'LOBBY', DEFAULT_RULE_CONFIG],
    );
    for (const seat of [0, 1, 2, 3]) {
      await sql.query(
        `INSERT INTO "RoomSeat" ("id", "roomId", "seat", "isBot", "botLevel", "ready")
         VALUES ($1, $2, $3, true, 'NORMAL', true)`,
        [randomUUID(), ids.room, seat],
      );
    }
    await sql.query(
      `INSERT INTO "Match" ("id", "roomId", "endedAt", "finalScores") VALUES ($1, $2, $3, $4)`,
      [ids.match, ids.room, playing ? null : new Date(), playing ? null : { totals: [1, 2, 3, 4] }],
    );
    await sql.query(
      `INSERT INTO "GameSnapshot" ("id", "matchId", "state", "version", "updatedAt")
       VALUES ($1, $2, $3, 5, now())`,
      [randomUUID(), ids.match, saved],
    );
  }

  beforeAll(async () => {
    admin = new Client({ connectionString: testDatabaseUrl() });
    await admin.connect();
    // The name is generated above, not input.
    await admin.query(`CREATE DATABASE "${name}"`);
    sql = new Client({ connectionString: url.toString() });
    await sql.connect();

    const before = readdirSync(MIGRATIONS)
      .filter((entry) => /^\d/.test(entry) && entry < GAME_TYPE)
      .sort();
    expect(before.length).toBeGreaterThan(0);
    for (const migration of before) await sql.query(sqlOf(migration));

    await sql.query(
      `INSERT INTO "User" ("id", "displayName", "defaultRuleConfig")
       VALUES ($1, 'Ali', $2)`,
      [user, { ...DEFAULT_RULE_CONFIG, rounds: 9 }],
    );
    await insertAsOldApi(live, 'LIVE22', true);
    await insertAsOldApi(done, 'DONE22', false);

    await sql.query(sqlOf(GAME_TYPE));
    prisma = createPrismaClient(url.toString());
  });

  afterAll(async () => {
    await prisma.$disconnect();
    await sql.end();
    await admin.query(`DROP DATABASE "${name}"`);
    await admin.end();
  });

  it('makes every existing room and match an Estimation one, and changes nothing else', async () => {
    const rooms = await prisma.room.findMany({ select: { gameType: true, ruleConfig: true } });
    const matches = await prisma.match.findMany({ select: { gameType: true } });

    expect(rooms).toEqual(
      Array.from({ length: 2 }, () => ({
        gameType: 'ESTIMATION',
        ruleConfig: DEFAULT_RULE_CONFIG,
      })),
    );
    expect(matches).toEqual([{ gameType: 'ESTIMATION' }, { gameType: 'ESTIMATION' }]);
    await expect(
      prisma.user.findUniqueOrThrow({ where: { id: user }, select: { defaultRuleConfig: true } }),
    ).resolves.toEqual({ defaultRuleConfig: { ...DEFAULT_RULE_CONFIG, rounds: 9 } });
  });

  it('a match saved before it is picked up by its game, and its lobby still reads', async () => {
    const matches = new MatchRepository(prisma as unknown as PrismaService);
    await expect(matches.liveMatchIds()).resolves.toEqual([live.match]);
    const record = await matches.findLive(live.match);
    if (record?.snapshot == null) throw new Error('expected a live match');

    expect(record.gameType).toBe('ESTIMATION');
    const game = gameFor(record.gameType);
    const state = game.fromSnapshot(record.snapshot.state);
    expect(game.toSnapshot(state)).toEqual(saved);

    const room = await new RoomsRepository(prisma as unknown as PrismaService).findRoom(done.room);
    if (room === null) throw new Error('expected a room');
    expect(toLobbyState(room)).toMatchObject({
      gameType: 'ESTIMATION',
      rules: DEFAULT_RULE_CONFIG,
    });
  });

  it('the previous API version can still write while both run (deploy overlap)', async () => {
    const ids = { room: randomUUID(), match: randomUUID() };
    await insertAsOldApi(ids, 'LATE22', false);

    await expect(
      prisma.match.findUniqueOrThrow({
        where: { id: ids.match },
        select: { gameType: true, room: { select: { gameType: true } } },
      }),
    ).resolves.toEqual({ gameType: 'ESTIMATION', room: { gameType: 'ESTIMATION' } });
  });

  it('refuses a game the database does not know', async () => {
    await expect(
      sql.query(`UPDATE "Room" SET "gameType" = 'TRIX' WHERE "id" = $1`, [live.room]),
    ).rejects.toThrow('invalid input value for enum');
  });
});
