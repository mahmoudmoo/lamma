import { randomUUID } from 'node:crypto';
import { readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';

import { Client } from 'pg';

import { createPrismaClient } from '../../src/database/prisma-client';
import { testDatabaseUrl } from '../db';
import { DEFAULT_RULE_CONFIG } from '../factories';

import type { PrismaClient } from '../../src/generated/prisma/client';

const MIGRATIONS = join(__dirname, '../../prisma/migrations');
const TARNEEB = '20261229200000_tarneeb';

function sqlOf(migration: string): string {
  // eslint-disable-next-line security/detect-non-literal-fs-filename -- our own migrations folder
  return readFileSync(join(MIGRATIONS, migration, 'migration.sql'), 'utf8');
}

/** LAM-74: production has Estimation rooms and saved default rules when Tarneeb arrives. */
describe('Tarneeb migration on a database in use (integration)', () => {
  const name = `tarneeb_${randomUUID().replaceAll('-', '')}`;
  const url = new URL(testDatabaseUrl());
  url.pathname = `/${name}`;
  let admin: Client;
  let sql: Client;
  let prisma: PrismaClient;
  const user = randomUUID();
  const mine = { ...DEFAULT_RULE_CONFIG, rounds: 9 };

  /** What the API before LAM-74 writes when a room opens. */
  const openRoomAsOldApi = (code: string) =>
    sql.query(
      `INSERT INTO "Room" ("id", "code", "hostId", "gameType", "ruleConfig", "updatedAt")
       VALUES ($1, $2, $3, 'ESTIMATION', $4, now())`,
      [randomUUID(), code, user, DEFAULT_RULE_CONFIG],
    );

  beforeAll(async () => {
    admin = new Client({ connectionString: testDatabaseUrl() });
    await admin.connect();
    // The name is generated above, not input.
    await admin.query(`CREATE DATABASE "${name}"`);
    sql = new Client({ connectionString: url.toString() });
    await sql.connect();
    const before = readdirSync(MIGRATIONS)
      .filter((entry) => /^\d/.test(entry) && entry < TARNEEB)
      .sort();
    for (const migration of before) await sql.query(sqlOf(migration));
    await sql.query(
      `INSERT INTO "User" ("id", "displayName", "defaultRuleConfig") VALUES ($1, 'Ali', $2)`,
      [user, mine],
    );
    await openRoomAsOldApi('OLD222');

    // One query, so one transaction: the strictest way it can run (a new enum value can't be used in
    // the transaction that adds it).
    await sql.query(sqlOf(TARNEEB));
    prisma = createPrismaClient(url.toString());
  });

  afterAll(async () => {
    await prisma.$disconnect();
    await sql.end();
    await admin.query(`DROP DATABASE "${name}"`);
    await admin.end();
  });

  it('changes no room and no saved default rules', async () => {
    await expect(
      prisma.room.findMany({ select: { gameType: true, ruleConfig: true } }),
    ).resolves.toEqual([{ gameType: 'ESTIMATION', ruleConfig: DEFAULT_RULE_CONFIG }]);
    await expect(
      prisma.user.findUniqueOrThrow({
        where: { id: user },
        select: { defaultRuleConfig: true, defaultTarneebRules: true },
      }),
    ).resolves.toEqual({ defaultRuleConfig: mine, defaultTarneebRules: null });
  });

  it('the previous API still opens rooms while both run, and a Tarneeb room can be stored', async () => {
    await openRoomAsOldApi('OLD333');
    await prisma.room.create({
      data: { code: 'NEW222', hostId: user, gameType: 'TARNEEB', ruleConfig: {} },
    });
    const rooms = await prisma.room.groupBy({ by: ['gameType'], _count: true });
    expect(new Map(rooms.map((row) => [row.gameType, row._count]))).toEqual(
      new Map([
        ['ESTIMATION', 2],
        ['TARNEEB', 1],
      ]),
    );
  });
});
