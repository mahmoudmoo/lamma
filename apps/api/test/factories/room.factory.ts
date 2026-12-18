import { nextSequence } from './sequence';

import type { Prisma, PrismaClient, Room, RoomSeat } from '../../src/generated/prisma/client';

/** The GAME_RULES.md defaults (⚙️ options) as a room would store them. */
export const DEFAULT_RULE_CONFIG = {
  rounds: 18,
  minCall: 4,
  dashCall: true,
  maxDashCallsPerRound: 2,
  turnSeconds: 30,
} as const;

export function createRoom(
  prisma: PrismaClient,
  hostId: string,
  overrides: Partial<Prisma.RoomUncheckedCreateInput> = {},
): Promise<Room> {
  return prisma.room.create({
    data: {
      code: `R${String(nextSequence()).padStart(5, '0')}`,
      hostId,
      ruleConfig: DEFAULT_RULE_CONFIG,
      ...overrides,
    },
  });
}

/** `userId` sits at `seat` (0-3). */
export function createHumanSeat(
  prisma: PrismaClient,
  roomId: string,
  seat: number,
  userId: string,
  overrides: Partial<Prisma.RoomSeatUncheckedCreateInput> = {},
): Promise<RoomSeat> {
  return prisma.roomSeat.create({ data: { roomId, seat, userId, ...overrides } });
}

/** A bot fills `seat` (0-3). */
export function createBotSeat(
  prisma: PrismaClient,
  roomId: string,
  seat: number,
  overrides: Partial<Prisma.RoomSeatUncheckedCreateInput> = {},
): Promise<RoomSeat> {
  return prisma.roomSeat.create({
    data: { roomId, seat, isBot: true, botLevel: 'NORMAL', ready: true, ...overrides },
  });
}
