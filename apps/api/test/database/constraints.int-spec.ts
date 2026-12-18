import { friendshipPair } from '../../src/friends/friendship-pair';
import { useTestDatabase } from '../db';
import {
  createBotSeat,
  createFriendship,
  createHumanSeat,
  createMatch,
  createRoom,
  createUser,
} from '../factories';
import { CHECK_VIOLATION, UNIQUE_VIOLATION, rejectionSqlState } from './pg-error';

describe('database constraints (integration)', () => {
  const db = useTestDatabase();

  describe('User', () => {
    it('keeps usernames unique case-insensitively (Standards §10)', async () => {
      await createUser(db.prisma, { username: 'mahmoud_10' });

      await expect(
        rejectionSqlState(createUser(db.prisma, { username: 'Mahmoud_10' })),
      ).resolves.toBe(UNIQUE_VIOLATION);
      await expect(
        rejectionSqlState(createUser(db.prisma, { username: 'MAHMOUD_10' })),
      ).resolves.toBe(UNIQUE_VIOLATION);
    });

    it('finds a user by username whatever the case', async () => {
      const user = await createUser(db.prisma, { username: 'nour.s' });

      await expect(
        db.prisma.user.findUnique({ where: { username: 'NOUR.S' } }),
      ).resolves.toMatchObject({ id: user.id });
    });

    it('keeps emails unique case-insensitively, and allows many users without one', async () => {
      await createUser(db.prisma, { email: 'karim@test.example' });
      await createUser(db.prisma, { email: null });
      await createUser(db.prisma, { email: null });

      await expect(
        rejectionSqlState(createUser(db.prisma, { email: 'Karim@Test.Example' })),
      ).resolves.toBe(UNIQUE_VIOLATION);
    });

    it('serves username prefix search from the prefix index', async () => {
      await createUser(db.prisma, { username: 'karim_adel' });
      await createUser(db.prisma, { username: 'karma_22' });
      await createUser(db.prisma, { username: 'nour.s' });

      const [matches, plan] = await db.prisma
        .$transaction([
          db.prisma.$queryRaw<{ username: string }[]>`
          SELECT username FROM "User" WHERE lower(username::text) LIKE ${'kar%'} ORDER BY username`,
          // Planner hint for a 3-row table, which would otherwise always be scanned sequentially.
          db.prisma.$executeRaw`SET LOCAL enable_seqscan = off`,
          db.prisma.$queryRaw<{ 'QUERY PLAN': string }[]>`
          EXPLAIN SELECT id FROM "User" WHERE lower(username::text) LIKE 'kar%'`,
        ])
        .then(([rows, , explain]) => [rows, explain.map((row) => row['QUERY PLAN']).join('\n')]);

      expect(matches).toEqual([{ username: 'karim_adel' }, { username: 'karma_22' }]);
      expect(plan).toContain('User_username_prefix_idx');
    });
  });

  describe('Friendship', () => {
    it('stores a pair once, so neither direction can be added twice', async () => {
      const a = await createUser(db.prisma);
      const b = await createUser(db.prisma);
      const { userAId: low, userBId: high } = friendshipPair(a.id, b.id);
      await createFriendship(db.prisma, a.id, b.id);

      // Same direction again: the primary key.
      await expect(
        rejectionSqlState(db.prisma.friendship.create({ data: { userAId: low, userBId: high } })),
      ).resolves.toBe(UNIQUE_VIOLATION);
      // Reverse direction: the ordered-pair CHECK, so (B, A) can never sit next to (A, B).
      await expect(
        rejectionSqlState(db.prisma.friendship.create({ data: { userAId: high, userBId: low } })),
      ).resolves.toBe(CHECK_VIOLATION);
      // Through the factory (which orders the pair) in the other argument order.
      await expect(rejectionSqlState(createFriendship(db.prisma, b.id, a.id))).resolves.toBe(
        UNIQUE_VIOLATION,
      );
      await expect(db.prisma.friendship.count()).resolves.toBe(1);
    });

    it('rejects befriending yourself', async () => {
      const a = await createUser(db.prisma);

      await expect(
        rejectionSqlState(db.prisma.friendship.create({ data: { userAId: a.id, userBId: a.id } })),
      ).resolves.toBe(CHECK_VIOLATION);
    });
  });

  describe('FriendRequest', () => {
    it('allows one request per sender and receiver, and none to yourself', async () => {
      const a = await createUser(db.prisma);
      const b = await createUser(db.prisma);
      await db.prisma.friendRequest.create({ data: { fromId: a.id, toId: b.id } });

      await expect(
        rejectionSqlState(db.prisma.friendRequest.create({ data: { fromId: a.id, toId: b.id } })),
      ).resolves.toBe(UNIQUE_VIOLATION);
      await expect(
        rejectionSqlState(db.prisma.friendRequest.create({ data: { fromId: a.id, toId: a.id } })),
      ).resolves.toBe(CHECK_VIOLATION);
    });
  });

  describe('RoomSeat', () => {
    it('gives a user at most one seat per room', async () => {
      const host = await createUser(db.prisma);
      const room = await createRoom(db.prisma, host.id);
      await createHumanSeat(db.prisma, room.id, 0, host.id);

      await expect(
        rejectionSqlState(createHumanSeat(db.prisma, room.id, 1, host.id)),
      ).resolves.toBe(UNIQUE_VIOLATION);

      // ...but the same user may sit in another room.
      const other = await createRoom(db.prisma, host.id);
      await expect(createHumanSeat(db.prisma, other.id, 0, host.id)).resolves.toMatchObject({
        seat: 0,
      });
    });

    it('holds one occupant per seat, and any number of bots per room', async () => {
      const host = await createUser(db.prisma);
      const guest = await createUser(db.prisma);
      const room = await createRoom(db.prisma, host.id);
      await createHumanSeat(db.prisma, room.id, 0, host.id);
      await createBotSeat(db.prisma, room.id, 1);
      await createBotSeat(db.prisma, room.id, 2);

      await expect(
        rejectionSqlState(createHumanSeat(db.prisma, room.id, 0, guest.id)),
      ).resolves.toBe(UNIQUE_VIOLATION);
    });

    it.each([-1, 4])('rejects seat number %i (four seats, 0-3)', async (seat) => {
      const host = await createUser(db.prisma);
      const room = await createRoom(db.prisma, host.id);

      await expect(rejectionSqlState(createBotSeat(db.prisma, room.id, seat))).resolves.toBe(
        CHECK_VIOLATION,
      );
    });

    it('rejects a seat that is both a human and a bot, or a bot without a level', async () => {
      const host = await createUser(db.prisma);
      const room = await createRoom(db.prisma, host.id);

      await expect(
        rejectionSqlState(createBotSeat(db.prisma, room.id, 0, { userId: host.id })),
      ).resolves.toBe(CHECK_VIOLATION);
      await expect(
        rejectionSqlState(createBotSeat(db.prisma, room.id, 0, { botLevel: null })),
      ).resolves.toBe(CHECK_VIOLATION);
      await expect(
        rejectionSqlState(createHumanSeat(db.prisma, room.id, 0, host.id, { botLevel: 'EASY' })),
      ).resolves.toBe(CHECK_VIOLATION);
    });
  });

  describe('MatchPlayer', () => {
    it('keeps one player per seat, seats 0 to 3, each a human or a bot but not both', async () => {
      const host = await createUser(db.prisma);
      const room = await createRoom(db.prisma, host.id);
      const match = await createMatch(db.prisma, room.id);
      const seat = (data: { seat: number; userId?: string; botLevel?: 'NORMAL' }) =>
        db.prisma.matchPlayer.create({ data: { matchId: match.id, ...data } });

      await seat({ seat: 0, userId: host.id });
      await expect(rejectionSqlState(seat({ seat: 0, botLevel: 'NORMAL' }))).resolves.toBe(
        UNIQUE_VIOLATION,
      );
      await expect(rejectionSqlState(seat({ seat: 4, botLevel: 'NORMAL' }))).resolves.toBe(
        CHECK_VIOLATION,
      );
      await expect(
        rejectionSqlState(seat({ seat: 1, userId: host.id, botLevel: 'NORMAL' })),
      ).resolves.toBe(CHECK_VIOLATION);
    });
  });

  describe('Round and GameSnapshot', () => {
    it('rejects an out-of-range round number or dealer seat, and a negative version', async () => {
      const host = await createUser(db.prisma);
      const room = await createRoom(db.prisma, host.id);
      const match = await createMatch(db.prisma, room.id);
      const round = (number: number, dealer: number): Promise<unknown> =>
        db.prisma.round.create({ data: { matchId: match.id, number, dealer, commitment: 'c' } });

      await expect(rejectionSqlState(round(0, 0))).resolves.toBe(CHECK_VIOLATION);
      await expect(rejectionSqlState(round(1, 4))).resolves.toBe(CHECK_VIOLATION);
      await expect(
        rejectionSqlState(
          db.prisma.gameSnapshot.create({ data: { matchId: match.id, state: {}, version: -1 } }),
        ),
      ).resolves.toBe(CHECK_VIOLATION);
    });
  });

  describe('Sticker', () => {
    it('belongs to a pack or to an owner, exactly one', async () => {
      const owner = await createUser(db.prisma);
      const pack = await db.prisma.stickerPack.create({
        data: { key: 'k', nameEn: 'K', nameAr: 'ك' },
      });
      const url = 'https://blob.test.example/s.webp';

      await expect(rejectionSqlState(db.prisma.sticker.create({ data: { url } }))).resolves.toBe(
        CHECK_VIOLATION,
      );
      await expect(
        rejectionSqlState(
          db.prisma.sticker.create({ data: { url, packId: pack.id, ownerId: owner.id } }),
        ),
      ).resolves.toBe(CHECK_VIOLATION);
    });
  });
});
