import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  HttpException,
  HttpStatus,
  Injectable,
  NotFoundException,
} from '@nestjs/common';

import {
  ErrorCode,
  type Friend,
  type FriendRequest,
  MAX_PENDING_FRIEND_REQUESTS,
  type SendFriendRequestResult,
  USER_SEARCH_LIMIT,
  UserRelation,
  type UserSearchResult,
} from '@lamma/shared';

import { FriendRequestStatus } from '../generated/prisma/client';
import { PresenceService } from '../presence/presence.service';
import { FriendsNotifier } from './friends.notifier';
import { FriendsRepository, type PublicUserRecord, type Relations } from './friends.repository';
import { UserSearchLimiter } from './user-search.limiter';

import type { AuthPrincipal } from '../auth/principal';

/** An explicit field list, so a column added to the record never leaks into a response. */
function publicUser(user: PublicUserRecord) {
  return {
    id: user.id,
    username: user.username,
    displayName: user.displayName,
    avatarUrl: user.avatarUrl,
  };
}

function relationOf(userId: string, relations: Relations): UserRelation {
  if (relations.friends.has(userId)) {
    return UserRelation.FRIEND;
  }
  if (relations.requestSent.has(userId)) {
    return UserRelation.REQUEST_SENT;
  }
  if (relations.requestReceived.has(userId)) {
    return UserRelation.REQUEST_RECEIVED;
  }
  return UserRelation.NONE;
}

function requestNotFound(): NotFoundException {
  return new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Friend request not found' });
}

function playerNotFound(): NotFoundException {
  return new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Player not found' });
}

/**
 * Username search, friend requests and friendships (LAM-51). The acting player always comes from
 * the access token; ids in paths and bodies only name the other side.
 */
@Injectable()
export class FriendsService {
  constructor(
    private readonly friends: FriendsRepository,
    private readonly notifier: FriendsNotifier,
    private readonly searchLimiter: UserSearchLimiter,
    private readonly presence: PresenceService,
  ) {}

  /**
   * Up to {@link USER_SEARCH_LIMIT} players whose username starts with `prefix`, without the
   * searcher, each with how they relate to the searcher. Public fields only (Standards §10).
   *
   * @throws HttpException 429 `RATE_LIMITED` past the per-player search budget.
   */
  async search(principal: AuthPrincipal, prefix: string): Promise<UserSearchResult[]> {
    if (!this.searchLimiter.tryAcquire(principal.userId)) {
      throw new HttpException(
        { code: ErrorCode.RATE_LIMITED, message: 'Too many searches, try again in a minute' },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }
    const users = await this.friends.searchByUsernamePrefix(
      prefix,
      principal.userId,
      USER_SEARCH_LIMIT,
    );
    const relations = await this.friends.relationsWith(
      principal.userId,
      users.map((user) => user.id),
    );
    return users.map((user) => ({ ...publicUser(user), relation: relationOf(user.id, relations) }));
  }

  /**
   * Asks `toUserId` to be friends. If they had already asked the caller, the two requests meet:
   * theirs is accepted and the friendship starts at once (`ACCEPTED`).
   *
   * Rules: not yourself (400); the other player must exist and have a username, which is all
   * search can find (404); the caller must have a username too, or the other side would see a
   * nameless request (403); not when already friends or already asked (409); at most
   * {@link MAX_PENDING_FRIEND_REQUESTS} pending outgoing requests (409, anti-spam). A declined
   * request may be sent again.
   */
  async sendRequest(principal: AuthPrincipal, toUserId: string): Promise<SendFriendRequestResult> {
    const me = principal.userId;
    if (me === toUserId.toLowerCase()) {
      throw new BadRequestException({
        code: ErrorCode.CANNOT_BEFRIEND_SELF,
        message: 'You cannot add yourself',
      });
    }
    const [self, target] = await Promise.all([
      this.friends.findPublicUser(me),
      this.friends.findPublicUser(toUserId),
    ]);
    if (!target) {
      throw playerNotFound();
    }
    if (!self) {
      throw new ForbiddenException({
        code: ErrorCode.FORBIDDEN,
        message: 'Pick a username before adding friends',
      });
    }

    const outcome = await this.friends.inPairLock(me, target.id, async (tx) => {
      if ((await tx.friendshipSince(me, target.id)) !== null) {
        throw new ConflictException({
          code: ErrorCode.ALREADY_FRIENDS,
          message: 'You are already friends',
        });
      }
      const theirs = await tx.findRequest(target.id, me);
      if (theirs?.status === FriendRequestStatus.PENDING) {
        await tx.setStatus(theirs.id, FriendRequestStatus.ACCEPTED);
        return { accepted: true as const, since: await tx.createFriendship(me, target.id) };
      }
      const mine = await tx.findRequest(me, target.id);
      if (mine?.status === FriendRequestStatus.PENDING) {
        throw new ConflictException({
          code: ErrorCode.REQUEST_EXISTS,
          message: 'You already sent this player a request',
        });
      }
      if ((await tx.countPendingFrom(me)) >= MAX_PENDING_FRIEND_REQUESTS) {
        throw new ConflictException({
          code: ErrorCode.TOO_MANY_PENDING_REQUESTS,
          message: 'Too many pending requests; cancel some first',
        });
      }
      return { accepted: false as const, request: await tx.openRequest(me, target.id) };
    });

    if (outcome.accepted) {
      this.notifier.requestAccepted(target.id, this.toFriend(self, outcome.since));
      return { status: 'ACCEPTED', friend: this.toFriend(target, outcome.since) };
    }
    const createdAt = outcome.request.createdAt.toISOString();
    this.notifier.requestReceived(target.id, {
      id: outcome.request.id,
      direction: 'INCOMING',
      user: publicUser(self),
      createdAt,
    });
    return {
      status: 'PENDING',
      request: {
        id: outcome.request.id,
        direction: 'OUTGOING',
        user: publicUser(target),
        createdAt,
      },
    };
  }

  /** The caller's pending requests: sent to them (`incoming`) or by them (`outgoing`). */
  async listRequests(
    principal: AuthPrincipal,
    box: 'incoming' | 'outgoing',
  ): Promise<FriendRequest[]> {
    const rows = await this.friends.listPending(principal.userId, box);
    return rows.map((row) => ({
      id: row.id,
      direction: box === 'incoming' ? 'INCOMING' : 'OUTGOING',
      user: publicUser(row.user),
      createdAt: row.createdAt.toISOString(),
    }));
  }

  /**
   * Accepts a pending request sent to the caller and returns the new friend.
   *
   * @throws NotFoundException for an unknown request, one addressed to someone else (so ids of
   * other players' requests cannot be probed), or one no longer pending.
   */
  async accept(principal: AuthPrincipal, requestId: string): Promise<Friend> {
    const me = principal.userId;
    const request = await this.friends.findRequestById(requestId);
    if (request?.toId !== me || request.status !== FriendRequestStatus.PENDING) {
      throw requestNotFound();
    }
    const [self, sender] = await Promise.all([
      this.friends.findPublicUser(me),
      this.friends.findPublicUser(request.fromId),
    ]);
    if (!self || !sender) {
      throw requestNotFound();
    }

    const since = await this.friends.inPairLock(me, sender.id, async (tx) => {
      // Re-read under the lock: the sender may have cancelled it in the meantime.
      const current = await tx.findRequest(sender.id, me);
      if (current?.id !== request.id || current.status !== FriendRequestStatus.PENDING) {
        throw requestNotFound();
      }
      await tx.setStatus(request.id, FriendRequestStatus.ACCEPTED);
      return (await tx.friendshipSince(me, sender.id)) ?? tx.createFriendship(me, sender.id);
    });

    this.notifier.requestAccepted(sender.id, this.toFriend(self, since));
    return this.toFriend(sender, since);
  }

  /** Declines a pending request sent to the caller (404 rules as {@link accept}). */
  async decline(principal: AuthPrincipal, requestId: string): Promise<void> {
    if (!(await this.friends.declineIncoming(requestId, principal.userId))) {
      throw requestNotFound();
    }
  }

  /** Withdraws a pending request the caller sent (404 for anyone else's or an answered one). */
  async cancel(principal: AuthPrincipal, requestId: string): Promise<void> {
    if (!(await this.friends.cancelOutgoing(requestId, principal.userId))) {
      throw requestNotFound();
    }
  }

  /** The caller's friends, alphabetically. */
  async listFriends(principal: AuthPrincipal): Promise<Friend[]> {
    const rows = await this.friends.listFriends(principal.userId);
    return rows.map((row) => this.toFriend(row.user, row.since));
  }

  /**
   * Ends a friendship. Either player may do it; the other is not notified.
   *
   * @throws NotFoundException when the two are not friends.
   */
  async removeFriend(principal: AuthPrincipal, friendId: string): Promise<void> {
    if (principal.userId === friendId.toLowerCase()) {
      throw playerNotFound();
    }
    const removed = await this.friends.inPairLock(principal.userId, friendId, (tx) =>
      tx.deleteFriendship(principal.userId, friendId),
    );
    if (!removed) {
      throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Not your friend' });
    }
  }

  private toFriend(user: PublicUserRecord, since: Date): Friend {
    return {
      ...publicUser(user),
      since: since.toISOString(),
      presence: this.presence.statusOf(user.id),
    };
  }
}
