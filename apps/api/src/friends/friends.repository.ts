import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';
import { FriendRequestStatus, type Prisma } from '../generated/prisma/client';
import { friendshipPair } from './friendship-pair';

/** The public profile fields of a player who has picked a username. */
export interface PublicUserRecord {
  id: string;
  username: string;
  displayName: string;
  avatarUrl: string | null;
}

export interface FriendRequestRecord {
  id: string;
  fromId: string;
  toId: string;
  status: FriendRequestStatus;
}

/** A pending request as one of its players sees it: `user` is the other player. */
export interface PendingRequestView {
  id: string;
  user: PublicUserRecord;
  createdAt: Date;
}

export interface FriendRecord {
  user: PublicUserRecord;
  since: Date;
}

/** Who among `otherIds` is a friend of, or has a pending request with, one player. */
export interface Relations {
  friends: Set<string>;
  requestSent: Set<string>;
  requestReceived: Set<string>;
}

export const PUBLIC_USER_SELECT = {
  id: true,
  username: true,
  displayName: true,
  avatarUrl: true,
} satisfies Prisma.UserSelect;

export type SelectedUser = Prisma.UserGetPayload<{ select: typeof PUBLIC_USER_SELECT }>;

/**
 * Narrows a selected user to a public one. Every query here filters out players without a
 * username, so this only fails if that filter is ever lost.
 */
export function toPublicUser(user: SelectedUser): PublicUserRecord {
  if (user.username === null) {
    throw new Error(`User ${user.id} has no username`);
  }
  return { ...user, username: user.username };
}

/** Escapes `LIKE` wildcards so a typed `_` matches an underscore, not any character. */
export function escapeLikePattern(text: string): string {
  return text.replace(/[\\%_]/g, (char) => `\\${char}`);
}

/**
 * The reads and writes one friend operation makes while it holds the lock on a pair of players
 * (see {@link FriendsRepository.inPairLock}).
 */
export class FriendsTx {
  constructor(private readonly tx: Prisma.TransactionClient) {}

  /** When the two players became friends, or null if they are not. */
  async friendshipSince(userId: string, otherUserId: string): Promise<Date | null> {
    const row = await this.tx.friendship.findUnique({
      where: { userAId_userBId: friendshipPair(userId, otherUserId) },
      select: { createdAt: true },
    });
    return row?.createdAt ?? null;
  }

  /** The request row from one player to the other, whatever its status. */
  findRequest(
    fromId: string,
    toId: string,
  ): Promise<{ id: string; status: FriendRequestStatus } | null> {
    return this.tx.friendRequest.findUnique({
      where: { fromId_toId: { fromId, toId } },
      select: { id: true, status: true },
    });
  }

  countPendingFrom(userId: string): Promise<number> {
    return this.tx.friendRequest.count({
      where: { fromId: userId, status: FriendRequestStatus.PENDING },
    });
  }

  /**
   * Makes the request from `fromId` to `toId` pending: a new row, or the old one (declined, or
   * accepted before an unfriend) re-opened with a fresh date, since the pair is unique.
   */
  openRequest(fromId: string, toId: string): Promise<{ id: string; createdAt: Date }> {
    return this.tx.friendRequest.upsert({
      where: { fromId_toId: { fromId, toId } },
      create: { fromId, toId },
      update: { status: FriendRequestStatus.PENDING, createdAt: new Date() },
      select: { id: true, createdAt: true },
    });
  }

  async setStatus(requestId: string, status: FriendRequestStatus): Promise<void> {
    await this.tx.friendRequest.update({ where: { id: requestId }, data: { status } });
  }

  /** Creates the friendship and returns when it started. */
  async createFriendship(userId: string, otherUserId: string): Promise<Date> {
    const row = await this.tx.friendship.create({
      data: friendshipPair(userId, otherUserId),
      select: { createdAt: true },
    });
    return row.createdAt;
  }

  /** True if there was a friendship to delete. */
  async deleteFriendship(userId: string, otherUserId: string): Promise<boolean> {
    const { count } = await this.tx.friendship.deleteMany({
      where: friendshipPair(userId, otherUserId),
    });
    return count > 0;
  }
}

/** Database access for friend requests and friendships (the only friends layer touching Prisma). */
@Injectable()
export class FriendsRepository {
  constructor(private readonly prisma: PrismaService) {}

  /**
   * Runs `work` in one transaction that first takes a Postgres advisory lock on the (unordered)
   * pair of players. Threat: two players asking each other at the same moment, or a request
   * accepted while it is cancelled, would otherwise race past each other's checks and leave two
   * crossed pending requests or a friendship without a request. The lock serializes every friend
   * operation on the same pair and is released at commit or rollback.
   */
  inPairLock<T>(
    userId: string,
    otherUserId: string,
    work: (tx: FriendsTx) => Promise<T>,
  ): Promise<T> {
    const { userAId, userBId } = friendshipPair(userId, otherUserId);
    return this.prisma.$transaction(async (tx) => {
      await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${`friends:${userAId}:${userBId}`}, 0))`;
      return work(new FriendsTx(tx));
    });
  }

  /** A player's public profile, or null if they do not exist or have no username yet. */
  async findPublicUser(userId: string): Promise<PublicUserRecord | null> {
    const user = await this.prisma.user.findFirst({
      where: { id: userId, username: { not: null } },
      select: PUBLIC_USER_SELECT,
    });
    return user ? toPublicUser(user) : null;
  }

  /**
   * Players whose username starts with `prefix` (already lower-cased), alphabetically, without
   * `excludeUserId`. The `lower(username) LIKE 'prefix%'` form matches the
   * `User_username_prefix_idx` expression index (text_pattern_ops), so it stays an index scan.
   */
  searchByUsernamePrefix(
    prefix: string,
    excludeUserId: string,
    limit: number,
  ): Promise<PublicUserRecord[]> {
    const pattern = `${escapeLikePattern(prefix)}%`;
    return this.prisma.$queryRaw<PublicUserRecord[]>`
      SELECT "id", "username"::text AS "username", "displayName", "avatarUrl"
      FROM "User"
      WHERE lower("username"::text) LIKE ${pattern} ESCAPE '\\'
        AND "id" <> ${excludeUserId}::uuid
      ORDER BY lower("username"::text) COLLATE "C"
      LIMIT ${limit}`;
  }

  /** How `userId` relates to each of `otherIds` (for search results). */
  async relationsWith(userId: string, otherIds: readonly string[]): Promise<Relations> {
    const relations: Relations = {
      friends: new Set(),
      requestSent: new Set(),
      requestReceived: new Set(),
    };
    if (otherIds.length === 0) {
      return relations;
    }
    const ids = [...otherIds];
    const [friendships, requests] = await Promise.all([
      this.prisma.friendship.findMany({
        where: {
          OR: [
            { userAId: userId, userBId: { in: ids } },
            { userBId: userId, userAId: { in: ids } },
          ],
        },
        select: { userAId: true, userBId: true },
      }),
      this.prisma.friendRequest.findMany({
        where: {
          status: FriendRequestStatus.PENDING,
          OR: [
            { fromId: userId, toId: { in: ids } },
            { toId: userId, fromId: { in: ids } },
          ],
        },
        select: { fromId: true, toId: true },
      }),
    ]);
    for (const { userAId, userBId } of friendships) {
      relations.friends.add(userAId === userId ? userBId : userAId);
    }
    for (const { fromId, toId } of requests) {
      if (fromId === userId) {
        relations.requestSent.add(toId);
      } else {
        relations.requestReceived.add(fromId);
      }
    }
    return relations;
  }

  findRequestById(requestId: string): Promise<FriendRequestRecord | null> {
    return this.prisma.friendRequest.findUnique({
      where: { id: requestId },
      select: { id: true, fromId: true, toId: true, status: true },
    });
  }

  /** A player's pending requests, newest first: those sent to them, or those they sent. */
  async listPending(userId: string, box: 'incoming' | 'outgoing'): Promise<PendingRequestView[]> {
    const incoming = box === 'incoming';
    const rows = await this.prisma.friendRequest.findMany({
      where: {
        status: FriendRequestStatus.PENDING,
        ...(incoming
          ? { toId: userId, from: { username: { not: null } } }
          : { fromId: userId, to: { username: { not: null } } }),
      },
      select: {
        id: true,
        createdAt: true,
        from: { select: PUBLIC_USER_SELECT },
        to: { select: PUBLIC_USER_SELECT },
      },
      orderBy: [{ createdAt: 'desc' }, { id: 'asc' }],
    });
    return rows.map((row) => ({
      id: row.id,
      createdAt: row.createdAt,
      user: toPublicUser(incoming ? row.from : row.to),
    }));
  }

  /**
   * Declines a pending request addressed to `userId`.
   *
   * @returns false when no such pending request exists (unknown, someone else's, or already
   * answered), which callers report as 404.
   */
  async declineIncoming(requestId: string, userId: string): Promise<boolean> {
    const { count } = await this.prisma.friendRequest.updateMany({
      where: { id: requestId, toId: userId, status: FriendRequestStatus.PENDING },
      data: { status: FriendRequestStatus.DECLINED },
    });
    return count > 0;
  }

  /**
   * Withdraws a pending request `userId` sent.
   *
   * @returns false when no such pending request exists.
   */
  async cancelOutgoing(requestId: string, userId: string): Promise<boolean> {
    const { count } = await this.prisma.friendRequest.deleteMany({
      where: { id: requestId, fromId: userId, status: FriendRequestStatus.PENDING },
    });
    return count > 0;
  }

  /** A player's friends, alphabetically by username. */
  async listFriends(userId: string): Promise<FriendRecord[]> {
    const rows = await this.prisma.friendship.findMany({
      where: { OR: [{ userAId: userId }, { userBId: userId }] },
      select: {
        userAId: true,
        createdAt: true,
        userA: { select: PUBLIC_USER_SELECT },
        userB: { select: PUBLIC_USER_SELECT },
      },
    });
    return rows
      .map((row) => ({
        user: toPublicUser(row.userAId === userId ? row.userB : row.userA),
        since: row.createdAt,
      }))
      .sort((a, b) => byteOrder(a.user.username.toLowerCase(), b.user.username.toLowerCase()));
  }
}

/** Plain code-point order, the same as Postgres `COLLATE "C"`, so lists sort alike everywhere. */
function byteOrder(a: string, b: string): number {
  return Number(a > b) - Number(a < b);
}
