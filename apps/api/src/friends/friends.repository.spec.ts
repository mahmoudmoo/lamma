import { FriendRequestStatus, type Prisma } from '../generated/prisma/client';
import { escapeLikePattern, FriendsRepository, FriendsTx } from './friends.repository';

import type { PrismaService } from '../database/prisma.service';

const A = '11111111-1111-4111-8111-111111111111';
const B = '22222222-2222-4222-8222-222222222222';
const C = '33333333-3333-4333-8333-333333333333';
const pub = (id: string, username: string | null) => ({
  id,
  username,
  displayName: 'x',
  avatarUrl: null,
});

function client() {
  return {
    user: { findFirst: jest.fn() },
    friendship: {
      findUnique: jest.fn(),
      findMany: jest.fn().mockResolvedValue([]),
      create: jest.fn(),
      deleteMany: jest.fn(),
    },
    friendRequest: {
      findUnique: jest.fn(),
      findMany: jest.fn().mockResolvedValue([]),
      count: jest.fn(),
      upsert: jest.fn(),
      update: jest.fn(),
      updateMany: jest.fn(),
      deleteMany: jest.fn(),
    },
    $queryRaw: jest.fn().mockResolvedValue([]),
    $executeRaw: jest.fn().mockResolvedValue(1),
    $transaction: jest.fn(),
  };
}

function setup() {
  const prisma = client();
  prisma.$transaction.mockImplementation((work: (tx: unknown) => Promise<unknown>) => work(prisma));
  return { prisma, repository: new FriendsRepository(prisma as unknown as PrismaService) };
}

describe('escapeLikePattern', () => {
  it('escapes LIKE wildcards and the escape character', () => {
    expect(escapeLikePattern('a_b%c\\d')).toBe('a\\_b\\%c\\\\d');
  });
});

describe('FriendsRepository (unit)', () => {
  it('takes the pair lock inside the transaction before doing the work', async () => {
    const { prisma, repository } = setup();

    const result = await repository.inPairLock(B, A, (tx) => {
      expect(tx).toBeInstanceOf(FriendsTx);
      return Promise.resolve('done');
    });

    expect(result).toBe('done');
    const [strings, key] = prisma.$executeRaw.mock.calls[0] as [TemplateStringsArray, string];
    expect(strings.join('?')).toContain('pg_advisory_xact_lock');
    // Same key whichever player acts: the ids are ordered first.
    expect(key).toBe(`friends:${A}:${B}`);
  });

  it('finds only players with a username', async () => {
    const { prisma, repository } = setup();
    prisma.user.findFirst.mockResolvedValueOnce(pub(A, 'nour')).mockResolvedValueOnce(null);

    await expect(repository.findPublicUser(A)).resolves.toEqual(pub(A, 'nour'));
    await expect(repository.findPublicUser(B)).resolves.toBeNull();
    expect(prisma.user.findFirst).toHaveBeenCalledWith(
      expect.objectContaining({ where: { id: A, username: { not: null } } }),
    );
  });

  it('refuses to expose a user without a username if a filter is ever lost', async () => {
    const { prisma, repository } = setup();
    prisma.user.findFirst.mockResolvedValue(pub(A, null));

    await expect(repository.findPublicUser(A)).rejects.toThrow('has no username');
  });

  it('searches with an escaped prefix pattern', async () => {
    const { prisma, repository } = setup();

    await repository.searchByUsernamePrefix('a_b', A, 20);

    const values = (prisma.$queryRaw.mock.calls[0] as unknown[]).slice(1);
    expect(values).toEqual(['a\\_b%', A, 20]);
  });

  it('maps relations in both directions', async () => {
    const { prisma, repository } = setup();
    prisma.friendship.findMany.mockResolvedValue([
      { userAId: A, userBId: B },
      { userAId: '00000000-0000-4000-8000-000000000000', userBId: A },
    ]);
    prisma.friendRequest.findMany.mockResolvedValue([
      { fromId: A, toId: C },
      { fromId: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd', toId: A },
    ]);

    const relations = await repository.relationsWith(A, [B, C]);

    expect([...relations.friends]).toEqual([B, '00000000-0000-4000-8000-000000000000']);
    expect([...relations.requestSent]).toEqual([C]);
    expect([...relations.requestReceived]).toEqual(['dddddddd-dddd-4ddd-8ddd-dddddddddddd']);
  });

  it('skips the queries when there is nobody to relate to', async () => {
    const { prisma, repository } = setup();

    const relations = await repository.relationsWith(A, []);

    expect(relations.friends.size).toBe(0);
    expect(prisma.friendship.findMany).not.toHaveBeenCalled();
  });

  it('lists pending requests with the other player', async () => {
    const { prisma, repository } = setup();
    const createdAt = new Date();
    prisma.friendRequest.findMany.mockResolvedValue([
      { id: 'r1', createdAt, from: pub(B, 'b'), to: pub(A, 'a') },
    ]);

    await expect(repository.listPending(A, 'incoming')).resolves.toEqual([
      { id: 'r1', createdAt, user: pub(B, 'b') },
    ]);
    await expect(repository.listPending(B, 'outgoing')).resolves.toEqual([
      { id: 'r1', createdAt, user: pub(A, 'a') },
    ]);
    const [firstCall] = prisma.friendRequest.findMany.mock.calls as [[{ where: unknown }]];
    expect(firstCall[0].where).toMatchObject({ toId: A, status: FriendRequestStatus.PENDING });
  });

  it('declines and cancels only matching pending requests', async () => {
    const { prisma, repository } = setup();
    prisma.friendRequest.updateMany.mockResolvedValue({ count: 1 });
    prisma.friendRequest.deleteMany.mockResolvedValue({ count: 0 });

    await expect(repository.declineIncoming('r1', A)).resolves.toBe(true);
    await expect(repository.cancelOutgoing('r1', A)).resolves.toBe(false);
    expect(prisma.friendRequest.updateMany).toHaveBeenCalledWith({
      where: { id: 'r1', toId: A, status: FriendRequestStatus.PENDING },
      data: { status: FriendRequestStatus.DECLINED },
    });
    expect(prisma.friendRequest.deleteMany).toHaveBeenCalledWith({
      where: { id: 'r1', fromId: A, status: FriendRequestStatus.PENDING },
    });
  });

  it('lists friends alphabetically, whichever side of the pair they are on', async () => {
    const { prisma, repository } = setup();
    const since = new Date();
    prisma.friendship.findMany.mockResolvedValue([
      { userAId: A, createdAt: since, userA: pub(A, 'me'), userB: pub(C, 'zed') },
      {
        userAId: '00000000-0000-4000-8000-000000000000',
        createdAt: since,
        userA: pub(B, 'amy'),
        userB: pub(A, 'me'),
      },
    ]);

    const friends = await repository.listFriends(A);

    expect(friends.map((f) => f.user.username)).toEqual(['amy', 'zed']);
  });

  it('sorts friends in plain code-point order, like the search, whatever the server locale', async () => {
    const { prisma, repository } = setup();
    const since = new Date();
    const row = (id: string, name: string) => ({
      userAId: A,
      createdAt: since,
      userA: pub(A, 'me'),
      userB: pub(id, name),
    });
    // '.' (46) sorts before '_' (95); a tie (only possible in a broken row) keeps both.
    prisma.friendship.findMany.mockResolvedValue([
      row(B, 'nour_b'),
      row(C, 'Nour.a'),
      row('00000000-0000-4000-8000-000000000000', 'nour.a'),
    ]);

    const friends = await repository.listFriends(A);

    expect(friends.map((f) => f.user.username.toLowerCase())).toEqual([
      'nour.a',
      'nour.a',
      'nour_b',
    ]);
  });

  it('reads a request by id', async () => {
    const { prisma, repository } = setup();
    prisma.friendRequest.findUnique.mockResolvedValue({ id: 'r1' });

    await expect(repository.findRequestById('r1')).resolves.toEqual({ id: 'r1' });
  });
});

describe('FriendsTx (unit)', () => {
  function tx() {
    const prisma = client();
    return { prisma, tx: new FriendsTx(prisma as unknown as Prisma.TransactionClient) };
  }

  it('reads the friendship through the ordered pair', async () => {
    const { prisma, tx: friends } = tx();
    const since = new Date();
    prisma.friendship.findUnique
      .mockResolvedValueOnce({ createdAt: since })
      .mockResolvedValueOnce(null);

    await expect(friends.friendshipSince(B, A)).resolves.toBe(since);
    await expect(friends.friendshipSince(A, B)).resolves.toBeNull();
    expect(prisma.friendship.findUnique).toHaveBeenCalledWith(
      expect.objectContaining({ where: { userAId_userBId: { userAId: A, userBId: B } } }),
    );
  });

  it('re-opens an old request with a fresh date', async () => {
    const { prisma, tx: friends } = tx();
    prisma.friendRequest.upsert.mockResolvedValue({ id: 'r1', createdAt: new Date() });

    await friends.openRequest(A, B);

    const [[args]] = prisma.friendRequest.upsert.mock.calls as [[Record<string, unknown>]];
    expect(args).toMatchObject({
      where: { fromId_toId: { fromId: A, toId: B } },
      create: { fromId: A, toId: B },
      update: { status: FriendRequestStatus.PENDING },
    });
  });

  it('wraps the remaining reads and writes', async () => {
    const { prisma, tx: friends } = tx();
    const since = new Date();
    prisma.friendRequest.findUnique.mockResolvedValue({ id: 'r1', status: 'PENDING' });
    prisma.friendRequest.count.mockResolvedValue(3);
    prisma.friendship.create.mockResolvedValue({ createdAt: since });
    prisma.friendship.deleteMany.mockResolvedValue({ count: 1 });

    await expect(friends.findRequest(A, B)).resolves.toEqual({ id: 'r1', status: 'PENDING' });
    await expect(friends.countPendingFrom(A)).resolves.toBe(3);
    await friends.setStatus('r1', FriendRequestStatus.ACCEPTED);
    await expect(friends.createFriendship(B, A)).resolves.toBe(since);
    await expect(friends.deleteFriendship(B, A)).resolves.toBe(true);

    expect(prisma.friendRequest.update).toHaveBeenCalledWith({
      where: { id: 'r1' },
      data: { status: FriendRequestStatus.ACCEPTED },
    });
    expect(prisma.friendship.create).toHaveBeenCalledWith(
      expect.objectContaining({ data: { userAId: A, userBId: B } }),
    );
    expect(prisma.friendship.deleteMany).toHaveBeenCalledWith({
      where: { userAId: A, userBId: B },
    });
  });
});
