import { useTestDatabase } from '../db';

describe('migrations (integration)', () => {
  const db = useTestDatabase();

  it('create every model table on an empty database', async () => {
    const rows = await db.prisma.$queryRaw<{ tablename: string }[]>`
      SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename`;

    expect(rows.map((row) => row.tablename)).toEqual([
      'AuthIdentity',
      'ChatMessage',
      'FriendRequest',
      'Friendship',
      'GameSnapshot',
      'Match',
      'MatchPlayer',
      'OwnedLook',
      'RefreshToken',
      'Room',
      'RoomInvite',
      'RoomSeat',
      'Round',
      'Sticker',
      'StickerPack',
      'User',
      '_prisma_migrations',
    ]);
  });

  it('enable citext for case-insensitive usernames and emails', async () => {
    const rows = await db.prisma.$queryRaw<{ column_name: string; udt_name: string }[]>`
      SELECT column_name, udt_name FROM information_schema.columns
      WHERE table_name = 'User' AND column_name IN ('username', 'email') ORDER BY column_name`;

    expect(rows).toEqual([
      { column_name: 'email', udt_name: 'citext' },
      { column_name: 'username', udt_name: 'citext' },
    ]);
  });

  it('index friendships, active rooms per user and username prefix search', async () => {
    const rows = await db.prisma.$queryRaw<{ indexname: string }[]>`
      SELECT indexname FROM pg_indexes WHERE schemaname = 'public'`;

    expect(rows.map((row) => row.indexname)).toEqual(
      expect.arrayContaining([
        'User_username_prefix_idx',
        'Friendship_pkey',
        'Friendship_userBId_idx',
        'FriendRequest_toId_status_idx',
        'RoomSeat_userId_idx',
        'RoomSeat_roomId_userId_key',
        'RoomInvite_roomId_toId_key',
        'RoomInvite_toId_idx',
        'Room_hostId_status_idx',
        'GameSnapshot_matchId_key',
      ]),
    );
  });
});
