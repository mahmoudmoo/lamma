import { createHash, randomBytes } from 'node:crypto';

import type {
  GameSnapshot,
  Match,
  Prisma,
  PrismaClient,
  Round,
} from '../../src/generated/prisma/client';

export function createMatch(
  prisma: PrismaClient,
  roomId: string,
  overrides: Partial<Prisma.MatchUncheckedCreateInput> = {},
): Promise<Match> {
  return prisma.match.create({ data: { roomId, ...overrides } });
}

/** Round `number` of a match, dealt by seat 0, with a commitment over a random deck order. */
export function createRound(
  prisma: PrismaClient,
  matchId: string,
  number: number,
  overrides: Partial<Prisma.RoundUncheckedCreateInput> = {},
): Promise<Round> {
  const commitment = createHash('sha256').update(randomBytes(32)).digest('hex');
  return prisma.round.create({ data: { matchId, number, dealer: 0, commitment, ...overrides } });
}

export function createGameSnapshot(
  prisma: PrismaClient,
  matchId: string,
  overrides: Partial<Prisma.GameSnapshotUncheckedCreateInput> = {},
): Promise<GameSnapshot> {
  return prisma.gameSnapshot.create({
    data: { matchId, state: { phase: 'call', round: 1 }, ...overrides },
  });
}
