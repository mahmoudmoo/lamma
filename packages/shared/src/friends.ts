import { z } from 'zod';

import { USERNAME_MAX_LENGTH } from './username';

/** Shortest prefix `GET /users/search` accepts: one letter would list half the players. */
export const USER_SEARCH_MIN_LENGTH = 2;
/** Most results one search returns. */
export const USER_SEARCH_LIMIT = 20;
/** Most pending outgoing friend requests a player may have at once (anti-spam). */
export const MAX_PENDING_FRIEND_REQUESTS = 50;

/**
 * `GET /users/search?q=` query: a username prefix, trimmed and lower-cased like usernames are.
 * Only the username alphabet is allowed, so the prefix can never carry SQL `LIKE` wildcards other
 * than `_`, which the API escapes.
 */
export const UserSearchQuerySchema = z.object({
  q: z
    .string()
    .trim()
    .toLowerCase()
    .min(USER_SEARCH_MIN_LENGTH)
    .max(USERNAME_MAX_LENGTH)
    .regex(/^[a-z0-9_.]+$/, 'Use letters, digits, "_" and "."'),
});
export type UserSearchQuery = z.infer<typeof UserSearchQuerySchema>;

/**
 * The fields anyone signed in may see about another player (Standards §10: search returns public
 * profile fields only). Never an email.
 */
export const PublicUserSchema = z.object({
  id: z.uuid(),
  username: z.string(),
  displayName: z.string(),
  avatarUrl: z.string().nullable(),
});
export type PublicUser = z.infer<typeof PublicUserSchema>;

/** How a search result relates to the player who searched. */
export const UserRelation = {
  NONE: 'NONE',
  FRIEND: 'FRIEND',
  /** The searcher has a pending request to this player. */
  REQUEST_SENT: 'REQUEST_SENT',
  /** This player has a pending request to the searcher. */
  REQUEST_RECEIVED: 'REQUEST_RECEIVED',
} as const;
export type UserRelation = (typeof UserRelation)[keyof typeof UserRelation];

export const UserSearchResultSchema = PublicUserSchema.extend({
  relation: z.enum(['NONE', 'FRIEND', 'REQUEST_SENT', 'REQUEST_RECEIVED']),
});
export type UserSearchResult = z.infer<typeof UserSearchResultSchema>;

/** Where a friend is: connected, waiting in a lobby, playing a match, or away. */
export const PresenceStatus = {
  ONLINE: 'ONLINE',
  IN_ROOM: 'IN_ROOM',
  IN_MATCH: 'IN_MATCH',
  OFFLINE: 'OFFLINE',
} as const;
export type PresenceStatus = (typeof PresenceStatus)[keyof typeof PresenceStatus];

/** One entry of `GET /friends`. */
export const FriendSchema = PublicUserSchema.extend({
  /** When the friendship started (ISO 8601). */
  since: z.iso.datetime(),
  presence: z.enum(['ONLINE', 'IN_ROOM', 'IN_MATCH', 'OFFLINE']),
});
export type Friend = z.infer<typeof FriendSchema>;

/** `GET /friend-requests?box=` query. */
export const FriendRequestBoxQuerySchema = z.object({
  box: z.enum(['incoming', 'outgoing']),
});
export type FriendRequestBoxQuery = z.infer<typeof FriendRequestBoxQuerySchema>;

/** A pending friend request, seen by one of its two players. `user` is the other player. */
export const FriendRequestSchema = z.object({
  id: z.uuid(),
  direction: z.enum(['INCOMING', 'OUTGOING']),
  user: PublicUserSchema,
  createdAt: z.iso.datetime(),
});
export type FriendRequest = z.infer<typeof FriendRequestSchema>;

/** `POST /friend-requests` body. */
export const SendFriendRequestBodySchema = z.object({ toUserId: z.uuid() });
export type SendFriendRequestBody = z.infer<typeof SendFriendRequestBodySchema>;

/**
 * Answer of `POST /friend-requests`: 201 `PENDING` with the new request, or 200 `ACCEPTED` with
 * the new friend when the other player had already asked (the two requests meet and become a
 * friendship).
 */
export const SendFriendRequestResultSchema = z.discriminatedUnion('status', [
  z.object({ status: z.literal('PENDING'), request: FriendRequestSchema }),
  z.object({ status: z.literal('ACCEPTED'), friend: FriendSchema }),
]);
export type SendFriendRequestResult = z.infer<typeof SendFriendRequestResultSchema>;

/** A path id (`/friend-requests/:id`, `/friends/:userId`): malformed ids are a 400, not a 500. */
export const FriendRequestIdParamSchema = z.object({ id: z.uuid() });
export const FriendUserIdParamSchema = z.object({ userId: z.uuid() });

/**
 * Socket events the friends API sends to a player's own `user:<id>` room on the main namespace
 * (the presence gateway's connections).
 */
export const FriendEvent = {
  /** Payload {@link FriendRequest} (direction `INCOMING`): someone asked to be your friend. */
  REQUEST: 'friend:request',
  /** Payload {@link Friend}: a request of yours was accepted. */
  ACCEPTED: 'friend:accepted',
} as const;
export type FriendEvent = (typeof FriendEvent)[keyof typeof FriendEvent];
