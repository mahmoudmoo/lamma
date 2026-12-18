import { z } from 'zod';

import { PresenceStatus } from './friends';

/**
 * How long a player still counts as present after their last connection drops, so a phone that
 * switches networks or briefly loses signal does not flash "offline" to every friend.
 */
export const PRESENCE_GRACE_MS = 20_000;

export const PresenceStatusSchema = z.enum([
  PresenceStatus.ONLINE,
  PresenceStatus.IN_ROOM,
  PresenceStatus.IN_MATCH,
  PresenceStatus.OFFLINE,
]);

/** `presence:update`: one friend's status changed. */
export const PresenceUpdatePayloadSchema = z.object({
  userId: z.uuid(),
  status: PresenceStatusSchema,
});
export type PresenceUpdatePayload = z.infer<typeof PresenceUpdatePayloadSchema>;

/** `presence:snapshot`: the status of every friend, sent once to each new connection. */
export const PresenceSnapshotPayloadSchema = z.object({
  friends: z.array(PresenceUpdatePayloadSchema),
});
export type PresenceSnapshotPayload = z.infer<typeof PresenceSnapshotPayloadSchema>;

/**
 * Events the presence gateway (main namespace `/`) sends to a player's own connections. The
 * friend events ({@link FriendEvent}) travel on the same connections.
 */
export const PresenceServerEvent = {
  UPDATE: 'presence:update',
  SNAPSHOT: 'presence:snapshot',
} as const;
export type PresenceServerEvent = (typeof PresenceServerEvent)[keyof typeof PresenceServerEvent];
