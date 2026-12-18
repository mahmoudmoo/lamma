import { Inject, Injectable, Logger, type OnModuleDestroy } from '@nestjs/common';

import {
  PRESENCE_GRACE_MS,
  PresenceServerEvent,
  PresenceStatus,
  type PresenceSnapshotPayload,
} from '@lamma/shared';

import { PresenceRepository, type Activity } from './presence.repository';

import type { Namespace, Socket } from 'socket.io';

/** Injection token for the grace period, so tests can shorten it. */
export const PRESENCE_GRACE = Symbol('PRESENCE_GRACE');
export const DEFAULT_PRESENCE_GRACE = { provide: PRESENCE_GRACE, useValue: PRESENCE_GRACE_MS };

/** Socket.IO room that holds every main-namespace connection of one player. */
export function presenceChannel(userId: string): string {
  return `user:${userId}`;
}

/**
 * Who is online, and what they are doing (LAM-52). Held in memory: v1 runs a single API instance
 * (Standards §9), and every player reconnects after a restart, which rebuilds it.
 *
 * - A player is present while at least one connection is open, and for the grace period after the
 *   last one drops, so a reconnect does not flash "offline" to their friends.
 * - Their activity (IN_ROOM / IN_MATCH) is read from the database on connect and whenever the
 *   rooms service says it changed, so presence never disagrees with the lobby.
 * - Friends hear `presence:update` only when the status they see actually changes. Only friends:
 *   the friend list is read at the moment of the change, so a removed friend stops hearing.
 */
@Injectable()
export class PresenceService implements OnModuleDestroy {
  private readonly logger = new Logger(PresenceService.name);
  private server: Namespace | null = null;
  private readonly connections = new Map<string, number>();
  private readonly activities = new Map<string, Activity>();
  private readonly graceTimers = new Map<string, NodeJS.Timeout>();
  /** The last status friends were told, for players who are not offline. */
  private readonly published = new Map<string, PresenceStatus>();
  /** Set on shutdown: Nest closes the sockets after the module is destroyed. */
  private closing = false;

  constructor(
    private readonly repository: PresenceRepository,
    @Inject(PRESENCE_GRACE) private readonly graceMs: number,
  ) {}

  attach(server: Namespace): void {
    this.server = server;
  }

  /** What friends see for `userId` right now. */
  statusOf(userId: string): PresenceStatus {
    if (!this.isPresent(userId)) {
      return PresenceStatus.OFFLINE;
    }
    return this.activities.get(userId) ?? PresenceStatus.ONLINE;
  }

  /**
   * A new authenticated connection: it joins the player's channel, the player comes online if
   * they were not, and this connection gets a snapshot of every friend's status.
   */
  async connected(socket: Socket, userId: string): Promise<void> {
    // Counted before the first await, so a disconnect can never be handled before its connect.
    this.connections.set(userId, (this.connections.get(userId) ?? 0) + 1);
    this.cancelGrace(userId);
    await socket.join(presenceChannel(userId));
    try {
      if (!this.published.has(userId)) {
        this.setActivity(userId, await this.repository.activityOf(userId));
        await this.publish(userId);
      }
      const friendIds = await this.repository.friendIdsOf(userId);
      const snapshot: PresenceSnapshotPayload = {
        friends: friendIds.map((id) => ({ userId: id, status: this.statusOf(id) })),
      };
      socket.emit(PresenceServerEvent.SNAPSHOT, snapshot);
    } catch (error) {
      this.logger.error({ err: error, userId }, 'Presence on connect failed');
    }
  }

  /** A connection closed; after the grace period with no new one the player goes offline. */
  disconnected(userId: string): void {
    if (this.closing) {
      // The database goes away with the app, so a grace timer started now would query it after.
      return;
    }
    const left = (this.connections.get(userId) ?? 1) - 1;
    if (left > 0) {
      this.connections.set(userId, left);
      return;
    }
    this.connections.delete(userId);
    this.cancelGrace(userId);
    const timer = setTimeout(() => {
      this.graceTimers.delete(userId);
      this.activities.delete(userId);
      void this.publishSafely(userId);
    }, this.graceMs);
    timer.unref();
    this.graceTimers.set(userId, timer);
  }

  /**
   * Re-reads what these players are doing (after they joined, left or started a match) and tells
   * their friends about any change. Never throws: presence must not fail a room action.
   */
  async refresh(userIds: readonly string[]): Promise<void> {
    for (const userId of new Set(userIds)) {
      if (!this.isPresent(userId)) {
        continue;
      }
      try {
        this.setActivity(userId, await this.repository.activityOf(userId));
        await this.publish(userId);
      } catch (error) {
        this.logger.error({ err: error, userId }, 'Presence refresh failed');
      }
    }
  }

  /** Sends an event to every main-namespace connection of one player. */
  emitToUser(userId: string, event: string, payload: unknown): void {
    this.server?.to(presenceChannel(userId)).emit(event, payload);
  }

  onModuleDestroy(): void {
    this.closing = true;
    for (const timer of this.graceTimers.values()) {
      clearTimeout(timer);
    }
    this.graceTimers.clear();
  }

  private isPresent(userId: string): boolean {
    return this.connections.has(userId) || this.graceTimers.has(userId);
  }

  private setActivity(userId: string, activity: Activity | null): void {
    if (activity === null) {
      this.activities.delete(userId);
    } else {
      this.activities.set(userId, activity);
    }
  }

  private cancelGrace(userId: string): void {
    const timer = this.graceTimers.get(userId);
    if (timer !== undefined) {
      clearTimeout(timer);
      this.graceTimers.delete(userId);
    }
  }

  private async publishSafely(userId: string): Promise<void> {
    try {
      await this.publish(userId);
    } catch (error) {
      this.logger.error({ err: error, userId }, 'Presence update failed');
    }
  }

  /** Tells friends the player's status if it differs from what they were last told. */
  private async publish(userId: string): Promise<void> {
    const status = this.statusOf(userId);
    if ((this.published.get(userId) ?? PresenceStatus.OFFLINE) === status) {
      return;
    }
    if (status === PresenceStatus.OFFLINE) {
      this.published.delete(userId);
    } else {
      this.published.set(userId, status);
    }
    const friendIds = await this.repository.friendIdsOf(userId);
    // Re-read after the await: a later change may have overtaken this one, and friends must end
    // on the newest status whatever order the two sends finish in.
    const update = { userId, status: this.statusOf(userId) };
    for (const friendId of friendIds) {
      this.emitToUser(friendId, PresenceServerEvent.UPDATE, update);
    }
  }
}
