import { friendshipPair } from '../../src/friends/friendship-pair';

import type {
  FriendRequest,
  Friendship,
  Prisma,
  PrismaClient,
} from '../../src/generated/prisma/client';

export function createFriendRequest(
  prisma: PrismaClient,
  fromId: string,
  toId: string,
  overrides: Partial<Prisma.FriendRequestUncheckedCreateInput> = {},
): Promise<FriendRequest> {
  return prisma.friendRequest.create({ data: { fromId, toId, ...overrides } });
}

/** Befriends two users in either argument order (the row is stored smaller id first). */
export function createFriendship(
  prisma: PrismaClient,
  userId: string,
  otherUserId: string,
): Promise<Friendship> {
  return prisma.friendship.create({ data: friendshipPair(userId, otherUserId) });
}
