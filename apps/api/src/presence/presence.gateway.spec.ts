import { PresenceGateway } from './presence.gateway';

import type { PresenceService } from './presence.service';
import type { Server, Socket } from 'socket.io';

function setup() {
  const presence = {
    attach: jest.fn(),
    connected: jest.fn().mockResolvedValue(undefined),
    disconnected: jest.fn(),
  };
  return { presence, gateway: new PresenceGateway(presence as unknown as PresenceService) };
}

function socket(userId: string | null) {
  return {
    data: userId === null ? {} : { userId },
    disconnect: jest.fn(),
  };
}

describe('PresenceGateway', () => {
  it('hands the main namespace to the presence service', () => {
    const { presence, gateway } = setup();
    const main = { name: '/' };
    const server = { of: jest.fn().mockReturnValue(main) };

    gateway.afterInit(server as unknown as Server);

    expect(server.of).toHaveBeenCalledWith('/');
    expect(presence.attach).toHaveBeenCalledWith(main);
  });

  it('counts authenticated connections in and out', async () => {
    const { presence, gateway } = setup();
    const client = socket('u1');

    await gateway.handleConnection(client as unknown as Socket);
    gateway.handleDisconnect(client as unknown as Socket);

    expect(presence.connected).toHaveBeenCalledWith(client, 'u1');
    expect(presence.disconnected).toHaveBeenCalledWith('u1');
    expect(client.disconnect).not.toHaveBeenCalled();
  });

  it('drops a connection without a user and never counts it', async () => {
    const { presence, gateway } = setup();
    const client = socket(null);

    await gateway.handleConnection(client as unknown as Socket);
    gateway.handleDisconnect(client as unknown as Socket);

    expect(client.disconnect).toHaveBeenCalledWith(true);
    expect(presence.connected).not.toHaveBeenCalled();
    expect(presence.disconnected).not.toHaveBeenCalled();
  });
});
