import {
  createAuthIdentity,
  createBotSeat,
  createChatMessage,
  createFriendRequest,
  createFriendship,
  createGameSnapshot,
  createHumanSeat,
  createMatch,
  createRefreshToken,
  createRoom,
  createRound,
  createSticker,
  createStickerPack,
  createUser,
} from '.';
import { useTestDatabase } from '../db';

describe('test factories (integration)', () => {
  const db = useTestDatabase();

  it('create valid, related rows for every model', async () => {
    const host = await createUser(db.prisma);
    const friend = await createUser(db.prisma);
    await createAuthIdentity(db.prisma, host.id);
    await createRefreshToken(db.prisma, host.id);
    await createFriendRequest(db.prisma, host.id, friend.id);
    const friendship = await createFriendship(db.prisma, friend.id, host.id);
    const room = await createRoom(db.prisma, host.id);
    await createHumanSeat(db.prisma, room.id, 0, host.id);
    await createHumanSeat(db.prisma, room.id, 1, friend.id);
    await createBotSeat(db.prisma, room.id, 2);
    await createBotSeat(db.prisma, room.id, 3, { botLevel: 'HARD' });
    const match = await createMatch(db.prisma, room.id);
    await createRound(db.prisma, match.id, 1);
    await createGameSnapshot(db.prisma, match.id);
    await createChatMessage(db.prisma, room.id, friend.id);
    const pack = await createStickerPack(db.prisma);
    await createSticker(db.prisma, { packId: pack.id });
    await createSticker(db.prisma, { ownerId: host.id }, { groupRoomId: room.id });

    expect(friendship.userAId < friendship.userBId).toBe(true);
    const counts = await Promise.all([
      db.prisma.user.count(),
      db.prisma.authIdentity.count(),
      db.prisma.refreshToken.count(),
      db.prisma.friendRequest.count(),
      db.prisma.friendship.count(),
      db.prisma.room.count(),
      db.prisma.roomSeat.count(),
      db.prisma.match.count(),
      db.prisma.round.count(),
      db.prisma.gameSnapshot.count(),
      db.prisma.chatMessage.count(),
      db.prisma.stickerPack.count(),
      db.prisma.sticker.count(),
    ]);
    expect(counts).toEqual([2, 1, 1, 1, 1, 1, 4, 1, 1, 1, 1, 1, 2]);
  });

  it('give every user a unique username and email', async () => {
    const [a, b] = await Promise.all([createUser(db.prisma), createUser(db.prisma)]);

    expect(a.username).not.toBe(b.username);
    expect(a.email).not.toBe(b.email);
  });
});
