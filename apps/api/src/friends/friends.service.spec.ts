import { HttpException } from '@nestjs/common';

import { MAX_PENDING_FRIEND_REQUESTS, type PresenceStatus } from '@lamma/shared';

import { FriendRequestStatus } from '../generated/prisma/client';
import { FriendsService } from './friends.service';

import type { PresenceService } from '../presence/presence.service';
import type { FriendsNotifier } from './friends.notifier';
import type { FriendsRepository, FriendsTx, PublicUserRecord } from './friends.repository';
import type { UserSearchLimiter } from './user-search.limiter';

const ME = '11111111-1111-4111-8111-111111111111';
const NOUR = '22222222-2222-4222-8222-222222222222';
const SAM = '33333333-3333-4333-8333-333333333333';
const SINCE = new Date('2026-12-18T15:00:00.000Z');

function user(id: string, username: string): PublicUserRecord {
  return { id, username, displayName: username.toUpperCase(), avatarUrl: null };
}

const USERS = new Map([
  [ME, user(ME, 'mahmoud')],
  [NOUR, user(NOUR, 'nour')],
  [SAM, user(SAM, 'sam')],
]);

function setup() {
  const tx = {
    friendshipSince: jest.fn<Promise<Date | null>, [string, string]>().mockResolvedValue(null),
    findRequest: jest
      .fn<Promise<{ id: string; status: FriendRequestStatus } | null>, [string, string]>()
      .mockResolvedValue(null),
    countPendingFrom: jest.fn<Promise<number>, [string]>().mockResolvedValue(0),
    openRequest: jest.fn().mockResolvedValue({ id: 'req-new', createdAt: SINCE }),
    setStatus: jest.fn().mockResolvedValue(undefined),
    createFriendship: jest.fn().mockResolvedValue(SINCE),
    deleteFriendship: jest.fn().mockResolvedValue(true),
  };
  const repository = {
    inPairLock: jest.fn((_a: string, _b: string, work: (t: FriendsTx) => Promise<unknown>) =>
      work(tx as unknown as FriendsTx),
    ),
    findPublicUser: jest.fn((id: string) => Promise.resolve(USERS.get(id) ?? null)),
    searchByUsernamePrefix: jest.fn().mockResolvedValue([USERS.get(NOUR), USERS.get(SAM)]),
    relationsWith: jest.fn().mockResolvedValue({
      friends: new Set(),
      requestSent: new Set(),
      requestReceived: new Set(),
    }),
    findRequestById: jest.fn().mockResolvedValue(null),
    listPending: jest.fn().mockResolvedValue([]),
    declineIncoming: jest.fn().mockResolvedValue(true),
    cancelOutgoing: jest.fn().mockResolvedValue(true),
    listFriends: jest.fn().mockResolvedValue([]),
  };
  const notifier = { requestReceived: jest.fn(), requestAccepted: jest.fn() };
  const limiter = { tryAcquire: jest.fn().mockReturnValue(true) };
  const presence = { statusOf: jest.fn<PresenceStatus, [string]>().mockReturnValue('OFFLINE') };
  const service = new FriendsService(
    repository as unknown as FriendsRepository,
    notifier as unknown as FriendsNotifier,
    limiter as unknown as UserSearchLimiter,
    presence as unknown as PresenceService,
  );
  return { tx, repository, notifier, limiter, presence, service, principal: { userId: ME } };
}

async function rejection(promise: Promise<unknown>): Promise<{ status: number; code: string }> {
  try {
    await promise;
  } catch (error) {
    if (error instanceof HttpException) {
      const body = error.getResponse() as { code: string };
      return { status: error.getStatus(), code: body.code };
    }
    throw error;
  }
  throw new Error('Expected a rejection');
}

describe('FriendsService (unit)', () => {
  describe('search', () => {
    it('returns public fields and each relation to the searcher', async () => {
      const { service, repository, principal } = setup();
      repository.searchByUsernamePrefix.mockResolvedValue([
        { ...user(NOUR, 'nour'), email: 'leak@x.y' },
        user(SAM, 'sam'),
        user('44444444-4444-4444-8444-444444444444', 'nada'),
        user('55555555-5555-4555-8555-555555555555', 'nabil'),
      ]);
      repository.relationsWith.mockResolvedValue({
        friends: new Set([NOUR]),
        requestSent: new Set([SAM]),
        requestReceived: new Set(['44444444-4444-4444-8444-444444444444']),
      });

      const results = await service.search(principal, 'n');

      expect(repository.searchByUsernamePrefix).toHaveBeenCalledWith('n', ME, 20);
      expect(results.map((r) => r.relation)).toEqual([
        'FRIEND',
        'REQUEST_SENT',
        'REQUEST_RECEIVED',
        'NONE',
      ]);
      expect(results[0]).toEqual({ ...user(NOUR, 'nour'), relation: 'FRIEND' });
    });

    it('429 past the per-player budget, without touching the database', async () => {
      const { service, repository, limiter, principal } = setup();
      limiter.tryAcquire.mockReturnValue(false);

      expect(await rejection(service.search(principal, 'no'))).toEqual({
        status: 429,
        code: 'RATE_LIMITED',
      });
      expect(limiter.tryAcquire).toHaveBeenCalledWith(ME);
      expect(repository.searchByUsernamePrefix).not.toHaveBeenCalled();
    });
  });

  describe('sendRequest', () => {
    it('creates a pending request and tells the other player', async () => {
      const { service, tx, notifier, principal } = setup();

      const result = await service.sendRequest(principal, NOUR);

      expect(tx.openRequest).toHaveBeenCalledWith(ME, NOUR);
      expect(result).toEqual({
        status: 'PENDING',
        request: {
          id: 'req-new',
          direction: 'OUTGOING',
          user: user(NOUR, 'nour'),
          createdAt: SINCE.toISOString(),
        },
      });
      expect(notifier.requestReceived).toHaveBeenCalledWith(NOUR, {
        id: 'req-new',
        direction: 'INCOMING',
        user: user(ME, 'mahmoud'),
        createdAt: SINCE.toISOString(),
      });
    });

    it('400 for yourself, whatever the case of the id', async () => {
      const { service, principal } = setup();

      expect(await rejection(service.sendRequest(principal, ME.toUpperCase()))).toEqual({
        status: 400,
        code: 'CANNOT_BEFRIEND_SELF',
      });
    });

    it('404 for an unknown player or one without a username', async () => {
      const { service, principal } = setup();

      expect(
        await rejection(service.sendRequest(principal, '99999999-9999-4999-8999-999999999999')),
      ).toEqual({ status: 404, code: 'NOT_FOUND' });
    });

    it('403 while the sender has not picked a username', async () => {
      const { service, repository, principal } = setup();
      repository.findPublicUser.mockImplementation((id: string) =>
        Promise.resolve(id === ME ? null : (USERS.get(id) ?? null)),
      );

      expect(await rejection(service.sendRequest(principal, NOUR))).toEqual({
        status: 403,
        code: 'FORBIDDEN',
      });
    });

    it('409 ALREADY_FRIENDS', async () => {
      const { service, tx, principal } = setup();
      tx.friendshipSince.mockResolvedValue(SINCE);

      expect(await rejection(service.sendRequest(principal, NOUR))).toEqual({
        status: 409,
        code: 'ALREADY_FRIENDS',
      });
      expect(tx.openRequest).not.toHaveBeenCalled();
    });

    it('409 REQUEST_EXISTS when a request of yours is still pending', async () => {
      const { service, tx, principal } = setup();
      tx.findRequest.mockImplementation((from: string) =>
        Promise.resolve(from === ME ? { id: 'r1', status: FriendRequestStatus.PENDING } : null),
      );

      expect(await rejection(service.sendRequest(principal, NOUR))).toEqual({
        status: 409,
        code: 'REQUEST_EXISTS',
      });
    });

    it('re-sends after a decline (the old row is re-opened)', async () => {
      const { service, tx, principal } = setup();
      tx.findRequest.mockImplementation((from: string) =>
        Promise.resolve(from === ME ? { id: 'r1', status: FriendRequestStatus.DECLINED } : null),
      );

      await expect(service.sendRequest(principal, NOUR)).resolves.toMatchObject({
        status: 'PENDING',
      });
      expect(tx.openRequest).toHaveBeenCalledWith(ME, NOUR);
    });

    it(`409 TOO_MANY_PENDING_REQUESTS at ${MAX_PENDING_FRIEND_REQUESTS} pending`, async () => {
      const { service, tx, principal } = setup();
      tx.countPendingFrom.mockResolvedValue(MAX_PENDING_FRIEND_REQUESTS);

      expect(await rejection(service.sendRequest(principal, NOUR))).toEqual({
        status: 409,
        code: 'TOO_MANY_PENDING_REQUESTS',
      });
    });

    it('accepts their pending request instead when they had already asked', async () => {
      const { service, tx, notifier, principal } = setup();
      tx.findRequest.mockImplementation((from: string) =>
        Promise.resolve(
          from === NOUR ? { id: 'theirs', status: FriendRequestStatus.PENDING } : null,
        ),
      );

      const result = await service.sendRequest(principal, NOUR);

      expect(tx.setStatus).toHaveBeenCalledWith('theirs', FriendRequestStatus.ACCEPTED);
      expect(tx.createFriendship).toHaveBeenCalledWith(ME, NOUR);
      expect(tx.openRequest).not.toHaveBeenCalled();
      expect(result).toEqual({
        status: 'ACCEPTED',
        friend: { ...user(NOUR, 'nour'), since: SINCE.toISOString(), presence: 'OFFLINE' },
      });
      expect(notifier.requestAccepted).toHaveBeenCalledWith(NOUR, {
        ...user(ME, 'mahmoud'),
        since: SINCE.toISOString(),
        presence: 'OFFLINE',
      });
    });

    it('ignores their old declined request and sends a new one', async () => {
      const { service, tx, principal } = setup();
      tx.findRequest.mockImplementation((from: string) =>
        Promise.resolve(from === NOUR ? { id: 'old', status: FriendRequestStatus.DECLINED } : null),
      );

      await expect(service.sendRequest(principal, NOUR)).resolves.toMatchObject({
        status: 'PENDING',
      });
    });
  });

  describe('accept', () => {
    const pending = { id: 'r1', fromId: NOUR, toId: ME, status: FriendRequestStatus.PENDING };

    it('befriends the sender and tells them', async () => {
      const { service, repository, tx, notifier, principal } = setup();
      repository.findRequestById.mockResolvedValue(pending);
      tx.findRequest.mockResolvedValue({ id: 'r1', status: FriendRequestStatus.PENDING });

      const friend = await service.accept(principal, 'r1');

      expect(tx.setStatus).toHaveBeenCalledWith('r1', FriendRequestStatus.ACCEPTED);
      expect(tx.createFriendship).toHaveBeenCalledWith(ME, NOUR);
      expect(friend).toEqual({
        ...user(NOUR, 'nour'),
        since: SINCE.toISOString(),
        presence: 'OFFLINE',
      });
      expect(notifier.requestAccepted).toHaveBeenCalledWith(
        NOUR,
        expect.objectContaining({ id: ME }),
      );
    });

    it('keeps an existing friendship rather than creating a second one', async () => {
      const { service, repository, tx, principal } = setup();
      repository.findRequestById.mockResolvedValue(pending);
      tx.findRequest.mockResolvedValue({ id: 'r1', status: FriendRequestStatus.PENDING });
      tx.friendshipSince.mockResolvedValue(new Date('2026-01-01T00:00:00.000Z'));

      const friend = await service.accept(principal, 'r1');

      expect(tx.createFriendship).not.toHaveBeenCalled();
      expect(friend.since).toBe('2026-01-01T00:00:00.000Z');
    });

    it.each([
      ['unknown', null],
      ['addressed to someone else', { ...pending, toId: SAM }],
      ['sent by me', { ...pending, fromId: ME, toId: NOUR }],
      ['already declined', { ...pending, status: FriendRequestStatus.DECLINED }],
      ['from a player who no longer exists', { ...pending, fromId: SAM.replace('3', '9') }],
    ])('404 when the request is %s', async (_label, request) => {
      const { service, repository, principal } = setup();
      repository.findRequestById.mockResolvedValue(request);

      expect(await rejection(service.accept(principal, 'r1'))).toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
    });

    it('404 when the sender cancelled it before the lock was taken', async () => {
      const { service, repository, tx, principal } = setup();
      repository.findRequestById.mockResolvedValue(pending);
      tx.findRequest.mockResolvedValue(null);

      expect(await rejection(service.accept(principal, 'r1'))).toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
      expect(tx.createFriendship).not.toHaveBeenCalled();
    });
  });

  describe('decline and cancel', () => {
    it('decline: 204 for a pending request to me, else 404', async () => {
      const { service, repository, principal } = setup();

      await expect(service.decline(principal, 'r1')).resolves.toBeUndefined();
      expect(repository.declineIncoming).toHaveBeenCalledWith('r1', ME);

      repository.declineIncoming.mockResolvedValue(false);
      expect(await rejection(service.decline(principal, 'r1'))).toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
    });

    it('cancel: 204 for my pending request, else 404', async () => {
      const { service, repository, principal } = setup();

      await expect(service.cancel(principal, 'r1')).resolves.toBeUndefined();
      expect(repository.cancelOutgoing).toHaveBeenCalledWith('r1', ME);

      repository.cancelOutgoing.mockResolvedValue(false);
      expect(await rejection(service.cancel(principal, 'r1'))).toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
    });
  });

  describe('lists', () => {
    it('labels each box with its direction', async () => {
      const { service, repository, principal } = setup();
      repository.listPending.mockResolvedValue([
        { id: 'r1', user: user(NOUR, 'nour'), createdAt: SINCE },
      ]);

      const incoming = await service.listRequests(principal, 'incoming');
      const outgoing = await service.listRequests(principal, 'outgoing');

      expect(incoming).toEqual([
        {
          id: 'r1',
          direction: 'INCOMING',
          user: user(NOUR, 'nour'),
          createdAt: SINCE.toISOString(),
        },
      ]);
      expect(outgoing[0]?.direction).toBe('OUTGOING');
      expect(repository.listPending).toHaveBeenCalledWith(ME, 'outgoing');
    });

    it('lists friends with when the friendship started', async () => {
      const { service, repository, principal } = setup();
      repository.listFriends.mockResolvedValue([{ user: user(NOUR, 'nour'), since: SINCE }]);

      await expect(service.listFriends(principal)).resolves.toEqual([
        { ...user(NOUR, 'nour'), since: SINCE.toISOString(), presence: 'OFFLINE' },
      ]);
    });

    it("shows each friend's live presence", async () => {
      const { service, repository, presence, principal } = setup();
      repository.listFriends.mockResolvedValue([{ user: user(NOUR, 'nour'), since: SINCE }]);
      presence.statusOf.mockReturnValue('IN_MATCH');

      await expect(service.listFriends(principal)).resolves.toEqual([
        expect.objectContaining({ id: NOUR, presence: 'IN_MATCH' }),
      ]);
      expect(presence.statusOf).toHaveBeenCalledWith(NOUR);
    });
  });

  describe('removeFriend', () => {
    it('ends the friendship under the pair lock', async () => {
      const { service, repository, tx, principal } = setup();

      await expect(service.removeFriend(principal, NOUR)).resolves.toBeUndefined();
      expect(repository.inPairLock).toHaveBeenCalledWith(ME, NOUR, expect.any(Function));
      expect(tx.deleteFriendship).toHaveBeenCalledWith(ME, NOUR);
    });

    it('404 when not friends, or for yourself', async () => {
      const { service, tx, principal } = setup();
      tx.deleteFriendship.mockResolvedValue(false);

      expect(await rejection(service.removeFriend(principal, NOUR))).toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
      expect(await rejection(service.removeFriend(principal, ME))).toEqual({
        status: 404,
        code: 'NOT_FOUND',
      });
    });
  });
});
