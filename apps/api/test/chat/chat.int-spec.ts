import { randomUUID } from 'node:crypto';

import { Test } from '@nestjs/testing';
import { io, type Socket as ClientSocket } from 'socket.io-client';
import request from 'supertest';

import {
  CHAT_HISTORY_PAGE_SIZE,
  CHAT_RATE_LIMIT,
  ChatClientEvent,
  ChatHistoryAckSchema,
  ChatMessageSchema,
  ChatSendAckSchema,
  ChatServerEvent,
  CreateRoomResultSchema,
  ROOMS_NAMESPACE,
  RoomAckSchema,
  RoomClientEvent,
  BUILT_IN_STICKERS,
  STICKER_RATE_LIMIT,
  StickerClientEvent,
  StickerSendAckSchema,
  StickerServerEvent,
  StickerShownSchema,
  type ChatHistoryAck,
  type ChatSendAck,
  type StickerSendAck,
} from '@lamma/shared';

import { AppModule } from '../../src/app.module';
import { configureApp } from '../../src/app.setup';
import { TokenService } from '../../src/auth/token.service';
import { useTestDatabase } from '../db';
import {
  createChatMessage,
  createFriendship,
  createSticker,
  createUser,
  seedBuiltInStickers,
} from '../factories';

import type { INestApplication } from '@nestjs/common';
import type { Server } from 'node:http';
import type { AddressInfo } from 'node:net';
import type { App } from 'supertest/types';

/** How long a test waits to be sure an event did NOT arrive. */
const QUIET_MS = 150;

interface Player {
  id: string;
  auth: string;
  token: string;
}

function failCode(ack: ChatSendAck | ChatHistoryAck | StickerSendAck): string {
  if (ack.ok) {
    throw new Error(`expected the action to fail, got ${JSON.stringify(ack)}`);
  }
  return ack.error.code;
}

describe('Room chat (integration)', () => {
  const db = useTestDatabase(() => app);
  let app: INestApplication<App>;
  let url: string;
  const sockets: ClientSocket[] = [];

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({ imports: [AppModule] }).compile();
    app = moduleRef.createNestApplication<INestApplication<App>>();
    configureApp(app);
    await app.listen(0);
    const { port } = (app.getHttpServer() as Server).address() as AddressInfo;
    url = `http://127.0.0.1:${String(port)}${ROOMS_NAMESPACE}`;
  });

  afterEach(() => {
    for (const socket of sockets.splice(0)) {
      socket.disconnect();
    }
  });

  afterAll(async () => {
    await app.close();
  });

  const http = () => request(app.getHttpServer());
  const quiet = () => new Promise((resolve) => setTimeout(resolve, QUIET_MS));

  async function player(): Promise<Player> {
    const user = await createUser(db.prisma, { username: `p${randomUUID().slice(0, 8)}` });
    const token = app.get(TokenService).signAccessToken(user.id);
    return { id: user.id, auth: `Bearer ${token}`, token };
  }

  async function connect(who: Player): Promise<ClientSocket> {
    const socket = io(url, {
      transports: ['websocket'],
      reconnection: false,
      auth: { token: who.token },
    });
    sockets.push(socket);
    await new Promise<void>((resolve, reject) => {
      socket.once('connect', () => {
        resolve();
      });
      socket.once('connect_error', reject);
    });
    return socket;
  }

  async function roomAct(socket: ClientSocket, event: string, payload: unknown = {}) {
    const ack = RoomAckSchema.parse(await socket.emitWithAck(event, payload));
    if (!ack.ok) {
      throw new Error(`${event} failed: ${JSON.stringify(ack)}`);
    }
    return ack;
  }

  async function send(socket: ClientSocket, payload: unknown): Promise<ChatSendAck> {
    return ChatSendAckSchema.parse(await socket.emitWithAck(ChatClientEvent.SEND, payload));
  }

  async function history(socket: ClientSocket, payload: unknown): Promise<ChatHistoryAck> {
    return ChatHistoryAckSchema.parse(await socket.emitWithAck(ChatClientEvent.HISTORY, payload));
  }

  async function sticker(socket: ClientSocket, payload: unknown): Promise<StickerSendAck> {
    return StickerSendAckSchema.parse(await socket.emitWithAck(StickerClientEvent.SEND, payload));
  }

  function recordStickers(socket: ClientSocket): unknown[] {
    const heard: unknown[] = [];
    socket.on(StickerServerEvent.SHOWN, (payload: unknown) => heard.push(payload));
    return heard;
  }

  function record(socket: ClientSocket): unknown[] {
    const heard: unknown[] = [];
    socket.on(ChatServerEvent.MESSAGE, (payload: unknown) => heard.push(payload));
    return heard;
  }

  /** A host and a guest, both subscribed to the same lobby, and a stranger who is connected. */
  async function table() {
    const host = await player();
    const created = await http().post('/rooms').set('Authorization', host.auth).expect(201);
    const room = CreateRoomResultSchema.parse(created.body);
    const hostSocket = await connect(host);
    await roomAct(hostSocket, RoomClientEvent.JOIN, { roomId: room.id });

    const guest = await player();
    await http().post('/rooms/join').set('Authorization', guest.auth).send({ code: room.code });
    const guestSocket = await connect(guest);
    await roomAct(guestSocket, RoomClientEvent.JOIN, { roomId: room.id });

    const stranger = await player();
    const strangerSocket = await connect(stranger);
    return { room, host, hostSocket, guest, guestSocket, stranger, strangerSocket };
  }

  it('members hear each other, and a stranger can neither write, read nor overhear', async () => {
    const { room, host, hostSocket, guestSocket, strangerSocket } = await table();
    const guestHeard = record(guestSocket);
    const strangerHeard = record(strangerSocket);

    const ack = await send(hostSocket, { roomId: room.id, body: '  يلا بسرعة  ' });
    if (!ack.ok) {
      throw new Error('send failed');
    }
    expect(ack.message).toMatchObject({ roomId: room.id, userId: host.id, body: 'يلا بسرعة' });

    expect(failCode(await send(strangerSocket, { roomId: room.id, body: 'hi' }))).toBe('NOT_FOUND');
    expect(failCode(await history(strangerSocket, { roomId: room.id }))).toBe('NOT_FOUND');
    expect(
      RoomAckSchema.parse(
        await strangerSocket.emitWithAck(RoomClientEvent.JOIN, { roomId: room.id }),
      ).ok,
    ).toBe(false);

    await quiet();
    expect(guestHeard.map((m) => ChatMessageSchema.parse(m))).toEqual([ack.message]);
    expect(strangerHeard).toEqual([]);
    await expect(db.prisma.chatMessage.count({ where: { roomId: room.id } })).resolves.toBe(1);
  });

  it('refuses bad payloads and stores nothing', async () => {
    const { room, hostSocket } = await table();
    for (const payload of [
      { roomId: room.id, body: '   ' },
      { roomId: room.id, body: 'x'.repeat(301) },
      { roomId: 'not-a-room', body: 'hi' },
      { roomId: room.id },
      'hi',
    ]) {
      expect(failCode(await send(hostSocket, payload))).toBe('VALIDATION_ERROR');
    }
    expect(failCode(await history(hostSocket, { roomId: room.id, before: 'x' }))).toBe(
      'VALIDATION_ERROR',
    );
    await expect(db.prisma.chatMessage.count({ where: { roomId: room.id } })).resolves.toBe(0);
  });

  it('lets a player send 10 messages in 10 s and refuses the 11th', async () => {
    const { room, guestSocket } = await table();
    for (let i = 0; i < CHAT_RATE_LIMIT; i++) {
      expect((await send(guestSocket, { roomId: room.id, body: `m${String(i)}` })).ok).toBe(true);
    }
    expect(failCode(await send(guestSocket, { roomId: room.id, body: 'one more' }))).toBe(
      'RATE_LIMITED',
    );
    await expect(db.prisma.chatMessage.count({ where: { roomId: room.id } })).resolves.toBe(
      CHAT_RATE_LIMIT,
    );
  });

  it('pages the history 50 at a time, oldest first', async () => {
    const { room, host, guest, hostSocket } = await table();
    const start = Date.parse('2026-12-18T18:00:00.000Z');
    for (let i = 1; i <= 60; i++) {
      await createChatMessage(db.prisma, room.id, i % 2 === 0 ? host.id : guest.id, {
        body: `m${String(i)}`,
        createdAt: new Date(start + i * 1000),
      });
    }

    const latest = await history(hostSocket, { roomId: room.id });
    if (!latest.ok) {
      throw new Error('history failed');
    }
    expect(latest.hasMore).toBe(true);
    expect(latest.messages).toHaveLength(CHAT_HISTORY_PAGE_SIZE);
    expect(latest.messages[0]?.body).toBe('m11');
    expect(latest.messages.at(-1)?.body).toBe('m60');

    const older = await history(hostSocket, { roomId: room.id, before: latest.messages[0]?.id });
    if (!older.ok) {
      throw new Error('history failed');
    }
    expect(older).toMatchObject({ hasMore: false });
    expect(older.messages.map((m) => m.body)).toEqual(
      Array.from({ length: 10 }, (_, i) => `m${String(i + 1)}`),
    );

    const elsewhere = await createChatMessage(db.prisma, (await table()).room.id, host.id);
    expect(failCode(await history(hostSocket, { roomId: room.id, before: elsewhere.id }))).toBe(
      'NOT_FOUND',
    );
  });

  it('works during the match, and stops for a player who left', async () => {
    const { room, hostSocket, guestSocket } = await table();
    await roomAct(guestSocket, RoomClientEvent.READY, { ready: true });
    await roomAct(hostSocket, RoomClientEvent.START);
    const guestHeard = record(guestSocket);

    expect((await send(hostSocket, { roomId: room.id, body: 'لعبة حلوة' })).ok).toBe(true);
    await roomAct(guestSocket, RoomClientEvent.LEAVE);
    expect(failCode(await send(guestSocket, { roomId: room.id, body: 'bye' }))).toBe('NOT_FOUND');
    expect((await send(hostSocket, { roomId: room.id, body: 'Nice!' })).ok).toBe(true);

    await quiet();
    expect(guestHeard.map((m) => ChatMessageSchema.parse(m).body)).toEqual(['لعبة حلوة']);
  });

  describe('stickers', () => {
    const BUILT_IN = BUILT_IN_STICKERS[0];

    beforeEach(async () => {
      await seedBuiltInStickers(db.prisma);
    });

    it('a built-in sticker is a chat message and pops over the sender at every seat', async () => {
      const { room, host, hostSocket, guestSocket, strangerSocket } = await table();
      const guestChat = record(guestSocket);
      const guestShown = recordStickers(guestSocket);
      const hostShown = recordStickers(hostSocket);
      const strangerShown = recordStickers(strangerSocket);

      const ack = await sticker(hostSocket, { roomId: room.id, stickerId: BUILT_IN.id });
      if (!ack.ok) {
        throw new Error(`sticker failed: ${JSON.stringify(ack)}`);
      }
      expect(ack.message).toMatchObject({
        userId: host.id,
        body: '',
        sticker: { id: BUILT_IN.id, key: BUILT_IN.key, url: null, animated: false },
        stickerSent: true,
      });

      await quiet();
      const shown = { roomId: room.id, userId: host.id, stickerId: BUILT_IN.id, key: BUILT_IN.key };
      expect(guestShown.map((p) => StickerShownSchema.parse(p))).toEqual([{ ...shown, url: null }]);
      expect(hostShown).toHaveLength(1);
      expect(strangerShown).toEqual([]);
      expect(guestChat.map((m) => ChatMessageSchema.parse(m))).toEqual([ack.message]);

      const page = await history(guestSocket, { roomId: room.id });
      expect(page.ok && page.messages.map((m) => m.sticker?.key)).toEqual([BUILT_IN.key]);
    });

    it("sends my own and my friends' stickers, never a stranger's, and only as a member", async () => {
      const { room, host, guest, hostSocket, stranger, strangerSocket } = await table();
      const mine = await createSticker(db.prisma, { ownerId: host.id });
      const friends = await createSticker(db.prisma, { ownerId: guest.id });
      const strangers = await createSticker(db.prisma, { ownerId: stranger.id });
      await createFriendship(db.prisma, host.id, guest.id);

      for (const stickerId of [mine.id, friends.id]) {
        expect((await sticker(hostSocket, { roomId: room.id, stickerId })).ok).toBe(true);
      }
      for (const stickerId of [strangers.id, randomUUID()]) {
        expect(failCode(await sticker(hostSocket, { roomId: room.id, stickerId }))).toBe(
          'NOT_FOUND',
        );
      }
      expect(
        failCode(await sticker(strangerSocket, { roomId: room.id, stickerId: BUILT_IN.id })),
      ).toBe('NOT_FOUND');
      expect(failCode(await sticker(hostSocket, { roomId: room.id, stickerId: 'x' }))).toBe(
        'VALIDATION_ERROR',
      );
      await expect(db.prisma.chatMessage.count({ where: { roomId: room.id } })).resolves.toBe(2);
    });

    it(`lets a player send ${String(STICKER_RATE_LIMIT)} stickers in 10 s and refuses the next`, async () => {
      const { room, guestSocket } = await table();
      for (let i = 0; i < STICKER_RATE_LIMIT; i++) {
        expect((await sticker(guestSocket, { roomId: room.id, stickerId: BUILT_IN.id })).ok).toBe(
          true,
        );
      }
      expect(
        failCode(await sticker(guestSocket, { roomId: room.id, stickerId: BUILT_IN.id })),
      ).toBe('RATE_LIMITED');
      expect((await send(guestSocket, { roomId: room.id, body: 'still talking' })).ok).toBe(true);
    });

    it('keeps the message when its sticker is deleted, marked as a sticker that was sent', async () => {
      const { room, host, hostSocket, guestSocket } = await table();
      const mine = await createSticker(db.prisma, { ownerId: host.id });
      expect((await sticker(hostSocket, { roomId: room.id, stickerId: mine.id })).ok).toBe(true);
      await db.prisma.sticker.delete({ where: { id: mine.id } });

      const page = await history(guestSocket, { roomId: room.id });
      expect(page.ok && page.messages).toEqual([
        expect.objectContaining({ body: '', sticker: null, stickerSent: true }),
      ]);
    });
  });
});
