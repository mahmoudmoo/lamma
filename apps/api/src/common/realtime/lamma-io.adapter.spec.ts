import { IncomingMessage } from 'node:http';
import { Socket } from 'node:net';

import { IoAdapter } from '@nestjs/platform-socket.io';

import { LammaIoAdapter } from './lamma-io.adapter';

import type { SocketMiddleware } from '../../auth/ws/socket-auth';
import type { INestApplicationContext } from '@nestjs/common';
import type { Namespace, Server, ServerOptions } from 'socket.io';

interface CapturedOptions {
  path?: string;
  cors: { origin: (origin: string | undefined, done: jest.Mock) => void; credentials: boolean };
  allowRequest: (req: IncomingMessage, done: jest.Mock) => void;
}

function request(origin?: string): IncomingMessage {
  const req = new IncomingMessage(new Socket());
  if (origin !== undefined) {
    req.headers.origin = origin;
  }
  return req;
}

describe('LammaIoAdapter', () => {
  const authenticate: SocketMiddleware = jest.fn();
  let server: Server;
  let use: jest.Mock;
  let on: jest.Mock;
  let captured: CapturedOptions;

  beforeEach(() => {
    use = jest.fn();
    on = jest.fn();
    server = { use, on } as unknown as Server;
    jest
      .spyOn(IoAdapter.prototype, 'createIOServer')
      .mockImplementation((_port: number | undefined, options?: ServerOptions) => {
        captured = options as unknown as CapturedOptions;
        return server;
      });
    const isAllowed = (origin: string | undefined): boolean =>
      origin === undefined || origin === 'https://lamma-app.vercel.app';
    const adapter = new LammaIoAdapter({} as INestApplicationContext, isAllowed, authenticate);

    expect(adapter.createIOServer(0, { path: '/socket.io' } as ServerOptions)).toBe(server);
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  it('keeps the options Nest passes in', () => {
    expect(captured.path).toBe('/socket.io');
    expect(captured.cors.credentials).toBe(true);
  });

  it('applies the allow-list to the polling transport (CORS)', () => {
    const allowed = jest.fn();
    const denied = jest.fn();
    captured.cors.origin('https://lamma-app.vercel.app', allowed);
    captured.cors.origin('https://evil.example', denied);

    expect(allowed).toHaveBeenCalledWith(null, true);
    expect(denied).toHaveBeenCalledWith(null, false);
  });

  it('rejects a handshake from a foreign browser origin on every transport', () => {
    const foreign = jest.fn();
    const native = jest.fn();
    captured.allowRequest(request('https://evil.example'), foreign);
    captured.allowRequest(request(), native);

    expect(foreign).toHaveBeenCalledWith(null, false);
    expect(native).toHaveBeenCalledWith(null, true);
  });

  it('authenticates the handshake of the main namespace and of every later namespace', () => {
    expect(use).toHaveBeenCalledWith(authenticate);
    expect(on).toHaveBeenCalledWith('new_namespace', expect.any(Function));

    const namespaceUse = jest.fn();
    const [[, onNewNamespace]] = on.mock.calls as [[string, (namespace: Namespace) => void]];
    onNewNamespace({ use: namespaceUse } as unknown as Namespace);

    expect(namespaceUse).toHaveBeenCalledWith(authenticate);
  });
});
