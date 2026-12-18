import { BUILT_IN_STICKER_PACK, DEMO_USERS } from '../../prisma/seed/demo-data';
import { seedDemo } from '../../prisma/seed/seed-demo';
import { useTestDatabase } from '../db';

describe('seedDemo (integration)', () => {
  const db = useTestDatabase();

  const counts = (): Promise<number[]> =>
    Promise.all([
      db.prisma.user.count(),
      db.prisma.friendship.count(),
      db.prisma.stickerPack.count(),
    ]);

  it('seeds four demo users, their friendships and the built-in sticker pack', async () => {
    await expect(seedDemo(db.prisma)).resolves.toEqual({ users: 4, friendships: 4 });

    await expect(counts()).resolves.toEqual([4, 4, 1]);
    const users = await db.prisma.user.findMany({ orderBy: { username: 'asc' } });
    expect(users.map((u) => u.username)).toEqual(DEMO_USERS.map((u) => u.username).sort());
    // No password is ever seeded (see seed-demo.ts).
    expect(users.every((u) => u.passwordHash === null)).toBe(true);
    await expect(
      db.prisma.stickerPack.findUnique({ where: { key: BUILT_IN_STICKER_PACK.key } }),
    ).resolves.toMatchObject({ builtIn: true, nameEn: 'Classic' });
  });

  it('befriends Mahmoud with everyone', async () => {
    await seedDemo(db.prisma);
    const mahmoud = await db.prisma.user.findUniqueOrThrow({ where: { username: 'mahmoud_10' } });

    const friends = await db.prisma.friendship.count({
      where: { OR: [{ userAId: mahmoud.id }, { userBId: mahmoud.id }] },
    });

    expect(friends).toBe(3);
  });

  it('is idempotent', async () => {
    await seedDemo(db.prisma);
    await seedDemo(db.prisma);

    await expect(counts()).resolves.toEqual([4, 4, 1]);
  });
});
