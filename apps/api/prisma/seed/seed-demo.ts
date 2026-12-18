import { friendshipPair } from '../../src/friends/friendship-pair';
import { BUILT_IN_STICKER_PACK, DEMO_FRIENDSHIPS, DEMO_USERS } from './demo-data';

import type { PrismaClient } from '../../src/generated/prisma/client';

export interface SeedDemoResult {
  users: number;
  friendships: number;
}

/**
 * Writes the demo users, their friendships and the built-in sticker pack placeholder.
 *
 * Idempotent: every row is upserted by its natural key, so running it twice (or on a database
 * that already has the demo) changes nothing. Demo users have no password: sign-in arrives with
 * the auth feature, and a password written in the repository would be an open door on any
 * deployed database seeded with it.
 */
export async function seedDemo(prisma: PrismaClient): Promise<SeedDemoResult> {
  return prisma.$transaction(async (tx) => {
    const ids = new Map<string, string>();
    for (const user of DEMO_USERS) {
      const { id } = await tx.user.upsert({
        where: { username: user.username },
        create: user,
        update: {},
        select: { id: true },
      });
      ids.set(user.username, id);
    }

    for (const [a, b] of DEMO_FRIENDSHIPS) {
      const pair = friendshipPair(idOf(ids, a), idOf(ids, b));
      await tx.friendship.upsert({ where: { userAId_userBId: pair }, create: pair, update: {} });
    }

    await tx.stickerPack.upsert({
      where: { key: BUILT_IN_STICKER_PACK.key },
      create: BUILT_IN_STICKER_PACK,
      update: {},
    });

    return { users: DEMO_USERS.length, friendships: DEMO_FRIENDSHIPS.length };
  });
}

function idOf(ids: ReadonlyMap<string, string>, username: string): string {
  const id = ids.get(username);
  if (id === undefined) {
    throw new Error(`Demo friendship names unknown user ${username}`);
  }
  return id;
}
