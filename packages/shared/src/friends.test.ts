import {
  FriendEvent,
  FriendRequestBoxQuerySchema,
  FriendSchema,
  SendFriendRequestBodySchema,
  SendFriendRequestResultSchema,
  UserSearchQuerySchema,
  UserSearchResultSchema,
} from './friends';

const ID = '7d1b2c64-34a8-4c5e-9a2f-3f2a9b8c1d10';
const PUBLIC_USER = { id: ID, username: 'nour.s', displayName: 'Nour', avatarUrl: null };

describe('UserSearchQuerySchema', () => {
  it('trims and lower-cases the prefix', () => {
    expect(UserSearchQuerySchema.parse({ q: '  NoU ' })).toEqual({ q: 'nou' });
  });

  it.each(['a', '', 'x'.repeat(21), 'a%', 'a b', "ab'--"])('rejects %j', (q) => {
    expect(UserSearchQuerySchema.safeParse({ q }).success).toBe(false);
  });

  it('accepts the username alphabet', () => {
    expect(UserSearchQuerySchema.safeParse({ q: 'a_b.1' }).success).toBe(true);
  });
});

describe('UserSearchResultSchema', () => {
  it('carries public fields and a relation, and drops anything else', () => {
    expect(
      UserSearchResultSchema.parse({ ...PUBLIC_USER, email: 'x@y.z', relation: 'FRIEND' }),
    ).toEqual({ ...PUBLIC_USER, relation: 'FRIEND' });
    expect(UserSearchResultSchema.safeParse({ ...PUBLIC_USER, relation: 'ENEMY' }).success).toBe(
      false,
    );
  });
});

describe('friend requests', () => {
  it('accepts only the two boxes', () => {
    expect(FriendRequestBoxQuerySchema.safeParse({ box: 'incoming' }).success).toBe(true);
    expect(FriendRequestBoxQuerySchema.safeParse({ box: 'all' }).success).toBe(false);
  });

  it('needs a uuid target', () => {
    expect(SendFriendRequestBodySchema.safeParse({ toUserId: ID }).success).toBe(true);
    expect(SendFriendRequestBodySchema.safeParse({ toUserId: 'me' }).success).toBe(false);
  });

  it('answers either a pending request or a new friend', () => {
    const friend = { ...PUBLIC_USER, since: '2026-12-18T15:00:00.000Z', presence: 'OFFLINE' };
    expect(FriendSchema.parse(friend)).toEqual(friend);
    expect(
      SendFriendRequestResultSchema.parse({
        status: 'PENDING',
        request: {
          id: ID,
          direction: 'OUTGOING',
          user: PUBLIC_USER,
          createdAt: '2026-12-18T15:00:00.000Z',
        },
      }).status,
    ).toBe('PENDING');
    expect(SendFriendRequestResultSchema.parse({ status: 'ACCEPTED', friend }).status).toBe(
      'ACCEPTED',
    );
    expect(SendFriendRequestResultSchema.safeParse({ status: 'ACCEPTED' }).success).toBe(false);
  });

  it('names the socket events', () => {
    expect(FriendEvent).toEqual({ REQUEST: 'friend:request', ACCEPTED: 'friend:accepted' });
  });
});

describe('limits and path params', () => {
  it('exposes the limits clients size their UI by', async () => {
    const friends = await import('./friends');
    expect(friends.USER_SEARCH_MIN_LENGTH).toBe(2);
    expect(friends.USER_SEARCH_LIMIT).toBe(20);
    expect(friends.MAX_PENDING_FRIEND_REQUESTS).toBe(50);
    expect(friends.UserRelation.REQUEST_RECEIVED).toBe('REQUEST_RECEIVED');
    expect(friends.PresenceStatus.OFFLINE).toBe('OFFLINE');
    expect(friends.PublicUserSchema.parse(PUBLIC_USER)).toEqual(PUBLIC_USER);
    expect(friends.FriendRequestSchema.safeParse({}).success).toBe(false);
  });

  it('rejects malformed path ids', async () => {
    const { FriendRequestIdParamSchema, FriendUserIdParamSchema } = await import('./friends');
    expect(FriendRequestIdParamSchema.safeParse({ id: 'nope' }).success).toBe(false);
    expect(FriendUserIdParamSchema.safeParse({ userId: ID }).success).toBe(true);
  });
});
