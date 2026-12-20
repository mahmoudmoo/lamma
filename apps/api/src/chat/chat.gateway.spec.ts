import { HttpException, Logger, NotFoundException } from '@nestjs/common';

import { ErrorCode } from '@lamma/shared';

import { ChatGateway } from './chat.gateway';

import type { ChatService } from './chat.service';
import type { Socket } from 'socket.io';

const ME = '11111111-1111-4111-8111-111111111111';
const ROOM = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const MESSAGE = {
  id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  roomId: ROOM,
  userId: ME,
  body: 'hi',
  createdAt: '2026-12-18T18:00:00.000Z',
};

function setup(userId: string | null = ME) {
  const service = {
    send: jest.fn().mockResolvedValue(MESSAGE),
    history: jest.fn().mockResolvedValue({ messages: [MESSAGE], hasMore: false }),
  };
  const emit = jest.fn();
  const to = jest.fn().mockReturnValue({ emit });
  const gateway = new ChatGateway(service as unknown as ChatService);
  (gateway as unknown as { server: unknown }).server = { to };
  const socket = { data: { userId: userId ?? undefined } } as unknown as Socket;
  return { service, gateway, socket, to, emit };
}

describe('ChatGateway', () => {
  it("sends a message to the room's channel and acks it to the sender", async () => {
    const { service, gateway, socket, to, emit } = setup();

    await expect(gateway.send(socket, { roomId: ROOM, body: '  hi ' })).resolves.toEqual({
      ok: true,
      message: MESSAGE,
    });
    expect(service.send).toHaveBeenCalledWith(ME, ROOM, 'hi');
    expect(to).toHaveBeenCalledWith(`room:${ROOM}`);
    expect(emit).toHaveBeenCalledWith('chat:message', MESSAGE);
  });

  it('returns a page of history', async () => {
    const { service, gateway, socket } = setup();
    await expect(gateway.history(socket, { roomId: ROOM, before: MESSAGE.id })).resolves.toEqual({
      ok: true,
      messages: [MESSAGE],
      hasMore: false,
    });
    expect(service.history).toHaveBeenCalledWith(ME, ROOM, MESSAGE.id);
  });

  it('refuses a bad payload or a socket with no player, and emits nothing', async () => {
    const { service, gateway, socket, emit } = setup();
    await expect(gateway.send(socket, { roomId: ROOM, body: '' })).resolves.toMatchObject({
      ok: false,
      error: { code: ErrorCode.VALIDATION_ERROR },
    });
    const anonymous = setup(null);
    await expect(anonymous.gateway.history(anonymous.socket, { roomId: ROOM })).resolves.toEqual({
      ok: false,
      error: { code: ErrorCode.UNAUTHORIZED, message: 'Sign in again' },
    });
    expect(service.send).not.toHaveBeenCalled();
    expect(emit).not.toHaveBeenCalled();
  });

  it('passes on a known error and hides an unknown one', async () => {
    const { service, gateway, socket, emit } = setup();
    const error = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    service.send
      .mockRejectedValueOnce(
        new HttpException({ code: ErrorCode.RATE_LIMITED, message: 'Too many messages' }, 429),
      )
      .mockRejectedValueOnce(new Error('db down'));
    service.history.mockRejectedValueOnce(
      new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'Room not found' }),
    );

    await expect(gateway.send(socket, { roomId: ROOM, body: 'hi' })).resolves.toEqual({
      ok: false,
      error: { code: ErrorCode.RATE_LIMITED, message: 'Too many messages' },
    });
    await expect(gateway.send(socket, { roomId: ROOM, body: 'hi' })).resolves.toEqual({
      ok: false,
      error: { code: ErrorCode.INTERNAL_ERROR, message: 'Something went wrong' },
    });
    await expect(gateway.history(socket, { roomId: ROOM })).resolves.toMatchObject({
      ok: false,
      error: { code: ErrorCode.NOT_FOUND },
    });
    expect(error).toHaveBeenCalledTimes(1);
    expect(emit).not.toHaveBeenCalled();
    error.mockRestore();
  });
});
