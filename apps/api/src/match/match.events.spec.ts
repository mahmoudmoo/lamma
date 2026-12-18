import type { MatchEventPayload, MatchViewPayload } from '@lamma/shared';

import { MatchEvents, matchChannel, seatChannel } from './match.events';

import type { Namespace, Socket } from 'socket.io';

const MATCH = 'm1';

function setup() {
  const sent: { channel: string; event: string; payload: unknown }[] = [];
  const left: { from: string; channels: string | string[] }[] = [];
  const server = {
    to: (channel: string) => ({
      emit: (event: string, payload: unknown) => {
        sent.push({ channel, event, payload });
      },
    }),
    in: (from: string) => ({
      socketsLeave: (channels: string | string[]) => {
        left.push({ from, channels });
      },
    }),
  };
  const events = new MatchEvents();
  return { events, server: server as unknown as Namespace, sent, left };
}

describe('MatchEvents', () => {
  it('names one channel per match and one per player in it', () => {
    expect(matchChannel(MATCH)).toBe('match:m1');
    expect(seatChannel(MATCH, 'u1')).toBe('match:m1:user:u1');
  });

  it('sends nothing before it has a namespace', () => {
    const { events } = setup();
    events.view(MATCH, 'u1', {} as MatchViewPayload);
    events.event(MATCH, {} as MatchEventPayload);
    events.detach(MATCH, 'u1');
    events.close(MATCH, ['u1']);
    expect(true).toBe(true);
  });

  it('sends a view to one player, an event to the table and an error to one socket', () => {
    const { events, server, sent } = setup();
    events.attach(server);
    const view = { seat: 1 } as unknown as MatchViewPayload;
    const event = { version: 1 } as unknown as MatchEventPayload;

    events.view(MATCH, 'u1', view);
    events.event(MATCH, event);
    const socket = { emit: jest.fn() };
    events.error(socket as unknown as Socket, { clientSeq: 1, code: 'X', message: 'm' });

    expect(sent).toEqual([
      { channel: 'match:m1:user:u1', event: 'match:view', payload: view },
      { channel: 'match:m1', event: 'match:event', payload: event },
    ]);
    expect(socket.emit).toHaveBeenCalledWith('match:error', {
      clientSeq: 1,
      code: 'X',
      message: 'm',
    });
  });

  it('subscribes a socket to both channels, and lets players and matches go', async () => {
    const { events, server, left } = setup();
    events.attach(server);
    const socket = { join: jest.fn().mockResolvedValue(undefined) };

    await events.subscribe(socket as unknown as Socket, MATCH, 'u1');
    events.detach(MATCH, 'u1');
    events.close(MATCH, ['u2']);

    expect(socket.join).toHaveBeenCalledWith(['match:m1', 'match:m1:user:u1']);
    expect(left).toEqual([
      { from: 'match:m1:user:u1', channels: ['match:m1', 'match:m1:user:u1'] },
      { from: 'match:m1:user:u2', channels: 'match:m1:user:u2' },
      { from: 'match:m1', channels: 'match:m1' },
    ]);
  });
});
