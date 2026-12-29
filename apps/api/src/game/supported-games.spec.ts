import { HttpException, type ExecutionContext } from '@nestjs/common';

import { gamesOfRequest, gamesOfSocket, requireGame } from './supported-games';

import type { Socket } from 'socket.io';

function contextWith(headers: Record<string, string>): ExecutionContext {
  return {
    switchToHttp: () => ({
      getRequest: () => ({ header: (name: string) => new Headers(headers).get(name) ?? undefined }),
    }),
  } as unknown as ExecutionContext;
}

const socketWith = (auth: unknown) => ({ handshake: { auth } }) as unknown as Socket;

describe('supported games (LAM-74)', () => {
  it('an app that says nothing can show Estimation only: every app installed before', () => {
    expect(gamesOfRequest(undefined, contextWith({}))).toEqual(['ESTIMATION']);
    for (const auth of [undefined, null, {}, { token: 'a.b.c' }, { games: 7 }]) {
      expect(gamesOfSocket(socketWith(auth))).toEqual(['ESTIMATION']);
    }
  });

  it('reads the header and the handshake', () => {
    const header = contextWith({ 'x-lamma-games': 'ESTIMATION, TARNEEB' });
    expect(gamesOfRequest(undefined, header)).toEqual(['ESTIMATION', 'TARNEEB']);
    expect(gamesOfSocket(socketWith({ token: 'a.b.c', games: ['TARNEEB'] }))).toEqual([
      'ESTIMATION',
      'TARNEEB',
    ]);
  });

  it('refuses a game the app does not know with 409 APP_UPDATE_REQUIRED', () => {
    expect(() => {
      requireGame(['ESTIMATION', 'TARNEEB'], 'TARNEEB');
    }).not.toThrow();
    let refusal: unknown;
    try {
      requireGame(['ESTIMATION'], 'TARNEEB');
    } catch (error) {
      refusal = error;
    }
    expect(refusal).toBeInstanceOf(HttpException);
    expect((refusal as HttpException).getStatus()).toBe(409);
    expect((refusal as HttpException).getResponse()).toMatchObject({ code: 'APP_UPDATE_REQUIRED' });
  });
});
