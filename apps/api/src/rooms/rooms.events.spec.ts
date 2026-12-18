import { RoomServerEvent, type LobbyState, type RoomInvite } from '@lamma/shared';

import { RoomsEvents, roomChannel, userChannel } from './rooms.events';

import type { VoiceService } from '../voice/voice.service';
import type { Namespace, Socket } from 'socket.io';

function fakeServer() {
  const emitted: { channel: string; event: string; payload: unknown }[] = [];
  const left: { channel: string; leaves: string }[] = [];
  const server = {
    to: (channel: string) => ({
      emit: (event: string, payload: unknown) => {
        emitted.push({ channel, event, payload });
      },
    }),
    in: (channel: string) => ({
      socketsLeave: (leaves: string) => {
        left.push({ channel, leaves });
      },
    }),
  };
  return { server: server as unknown as Namespace, emitted, left };
}

const STATE = { id: 'r1' } as LobbyState;
const INVITE = { roomId: 'r1' } as RoomInvite;

function voice() {
  return { drop: jest.fn() } as unknown as VoiceService & { drop: jest.Mock };
}

describe('RoomsEvents', () => {
  it('names one channel per room and one per player', () => {
    expect(roomChannel('r1')).toBe('room:r1');
    expect(userChannel('u1')).toBe('user:u1');
  });

  it('sends nothing before the gateway has attached its namespace', () => {
    const events = new RoomsEvents(voice());
    expect(() => {
      events.state(STATE);
      events.invite('u1', INVITE);
      events.kicked('u1', 'r1');
      events.replaced('u1', 'r1');
      events.closed('r1');
      events.matchStarting('r1', 'm1');
    }).not.toThrow();
  });

  it('sends each event only to its channel', () => {
    const calls = voice();
    const events = new RoomsEvents(calls);
    const { server, emitted, left } = fakeServer();
    events.attach(server);

    events.state(STATE);
    events.invite('u2', INVITE);
    events.kicked('u3', 'r1');
    events.replaced('u4', 'r1');
    events.matchStarting('r1', 'm1');
    events.closed('r1');

    expect(emitted).toEqual([
      { channel: 'room:r1', event: RoomServerEvent.STATE, payload: STATE },
      { channel: 'user:u2', event: RoomServerEvent.INVITE_RECEIVED, payload: INVITE },
      { channel: 'user:u3', event: RoomServerEvent.KICKED, payload: { roomId: 'r1' } },
      { channel: 'user:u4', event: RoomServerEvent.REPLACED, payload: { roomId: 'r1' } },
      {
        channel: 'room:r1',
        event: RoomServerEvent.MATCH_STARTING,
        payload: { roomId: 'r1', matchId: 'm1' },
      },
      { channel: 'room:r1', event: RoomServerEvent.CLOSED, payload: { roomId: 'r1' } },
    ]);
    // A kicked player stops hearing the room; a closed room empties its channel.
    expect(left).toEqual([
      { channel: 'user:u3', leaves: 'room:r1' },
      { channel: 'user:u4', leaves: 'room:r1' },
      { channel: 'room:r1', leaves: 'room:r1' },
    ]);
    // ...and leaves its voice call.
    expect(calls.drop.mock.calls).toEqual([
      ['u3', 'r1'],
      ['u4', 'r1'],
    ]);
  });

  it('subscribes a socket to a room channel', async () => {
    const socket = { join: jest.fn().mockResolvedValue(undefined) };

    await new RoomsEvents(voice()).subscribe(socket as unknown as Socket, 'r1');

    expect(socket.join).toHaveBeenCalledWith('room:r1');
  });
});
