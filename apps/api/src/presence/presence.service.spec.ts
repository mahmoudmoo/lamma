import { Logger } from '@nestjs/common';

import { PresenceServerEvent } from '@lamma/shared';

import { PresenceService, presenceChannel } from './presence.service';

import type { Activity, PresenceRepository } from './presence.repository';
import type { Namespace, Socket } from 'socket.io';

const GRACE = 20_000;
const ME = 'me';
const NOUR = 'nour';
const SAM = 'sam';

interface Sent {
  channel: string;
  event: string;
  payload: unknown;
}

function setup(
  friends = new Map<string, string[]>([
    [ME, [NOUR, SAM]],
    [NOUR, [ME]],
  ]),
) {
  const activities = new Map<string, Activity>();
  const repository = {
    friendIdsOf: jest.fn((id: string) => Promise.resolve(friends.get(id) ?? [])),
    activityOf: jest.fn((id: string) => Promise.resolve(activities.get(id) ?? null)),
  };
  const sent: Sent[] = [];
  const server = {
    to: (channel: string) => ({
      emit: (event: string, payload: unknown) => {
        sent.push({ channel, event, payload });
      },
    }),
  };
  const service = new PresenceService(repository as unknown as PresenceRepository, GRACE);
  service.attach(server as unknown as Namespace);
  return { repository, activities, sent, service };
}

function socket() {
  const joined: string[] = [];
  const emitted: { event: string; payload: unknown }[] = [];
  const client = {
    join: (channel: string) => {
      joined.push(channel);
      return Promise.resolve();
    },
    emit: (event: string, payload: unknown) => {
      emitted.push({ event, payload });
      return true;
    },
  };
  return { client: client as unknown as Socket, joined, emitted };
}

const update = (channel: string, userId: string, status: string): Sent => ({
  channel: presenceChannel(channel),
  event: PresenceServerEvent.UPDATE,
  payload: { userId, status },
});

describe('PresenceService', () => {
  beforeEach(() => {
    jest.useFakeTimers();
  });

  afterEach(() => {
    jest.useRealTimers();
    jest.restoreAllMocks();
  });

  it('reads OFFLINE for a player it has never seen', () => {
    const { service } = setup();
    expect(service.statusOf(ME)).toBe('OFFLINE');
  });

  it('on connect: joins the player channel, tells friends, and snapshots their statuses', async () => {
    const { sent, service } = setup();
    await service.connected(socket().client, NOUR);
    sent.length = 0;
    const { client, joined, emitted } = socket();

    await service.connected(client, ME);

    expect(joined).toEqual(['user:me']);
    expect(service.statusOf(ME)).toBe('ONLINE');
    expect(sent).toEqual([update(NOUR, ME, 'ONLINE'), update(SAM, ME, 'ONLINE')]);
    expect(emitted).toEqual([
      {
        event: PresenceServerEvent.SNAPSHOT,
        payload: {
          friends: [
            { userId: NOUR, status: 'ONLINE' },
            { userId: SAM, status: 'OFFLINE' },
          ],
        },
      },
    ]);
  });

  it('comes online already IN_ROOM when the player sits in a lobby', async () => {
    const { activities, sent, service } = setup();
    activities.set(ME, 'IN_ROOM');

    await service.connected(socket().client, ME);

    expect(service.statusOf(ME)).toBe('IN_ROOM');
    expect(sent[0]).toEqual(update(NOUR, ME, 'IN_ROOM'));
  });

  it('counts every connection: a second one changes nothing for friends', async () => {
    const { repository, sent, service } = setup();
    await service.connected(socket().client, ME);
    sent.length = 0;

    await service.connected(socket().client, ME);
    service.disconnected(ME);
    jest.advanceTimersByTime(GRACE * 2);

    expect(sent).toEqual([]);
    expect(service.statusOf(ME)).toBe('ONLINE');
    expect(repository.activityOf).toHaveBeenCalledTimes(1);
  });

  it('keeps a dropped player present for the grace period, then tells friends OFFLINE', async () => {
    const { sent, service } = setup();
    await service.connected(socket().client, ME);
    sent.length = 0;

    service.disconnected(ME);
    jest.advanceTimersByTime(GRACE - 1);
    expect(service.statusOf(ME)).toBe('ONLINE');
    expect(sent).toEqual([]);

    await jest.advanceTimersByTimeAsync(1);
    expect(service.statusOf(ME)).toBe('OFFLINE');
    expect(sent).toEqual([update(NOUR, ME, 'OFFLINE'), update(SAM, ME, 'OFFLINE')]);
  });

  it('a reconnect inside the grace period is invisible to friends', async () => {
    const { sent, service } = setup();
    await service.connected(socket().client, ME);
    sent.length = 0;

    service.disconnected(ME);
    jest.advanceTimersByTime(GRACE / 2);
    await service.connected(socket().client, ME);
    await jest.advanceTimersByTimeAsync(GRACE * 2);

    expect(sent).toEqual([]);
    expect(service.statusOf(ME)).toBe('ONLINE');
  });

  it('forgets the activity once the player is offline', async () => {
    const { activities, service } = setup();
    activities.set(ME, 'IN_MATCH');
    await service.connected(socket().client, ME);
    activities.delete(ME);

    service.disconnected(ME);
    await jest.advanceTimersByTimeAsync(GRACE);
    await service.connected(socket().client, ME);

    expect(service.statusOf(ME)).toBe('ONLINE');
  });

  it('a disconnect it never saw connect just ends offline, silently', async () => {
    const { sent, service } = setup();

    service.disconnected(ME);
    await jest.advanceTimersByTimeAsync(GRACE);

    expect(service.statusOf(ME)).toBe('OFFLINE');
    expect(sent).toEqual([]);
  });

  it('refresh tells friends only when the status they see changes', async () => {
    const { activities, repository, sent, service } = setup();
    await service.connected(socket().client, ME);
    sent.length = 0;

    activities.set(ME, 'IN_ROOM');
    await service.refresh([ME, ME]);
    await service.refresh([ME]);
    activities.set(ME, 'IN_MATCH');
    await service.refresh([ME]);
    activities.delete(ME);
    await service.refresh([ME]);

    expect(sent).toEqual([
      update(NOUR, ME, 'IN_ROOM'),
      update(SAM, ME, 'IN_ROOM'),
      update(NOUR, ME, 'IN_MATCH'),
      update(SAM, ME, 'IN_MATCH'),
      update(NOUR, ME, 'ONLINE'),
      update(SAM, ME, 'ONLINE'),
    ]);
    expect(repository.activityOf).toHaveBeenCalledTimes(5);
  });

  it('refresh skips players who are not connected', async () => {
    const { repository, sent, service } = setup();

    await service.refresh([ME]);

    expect(repository.activityOf).not.toHaveBeenCalled();
    expect(sent).toEqual([]);
  });

  it('friends end on the newest status when two changes overlap', async () => {
    const { activities, repository, sent, service } = setup(new Map([[ME, [NOUR]]]));
    await service.connected(socket().client, ME);
    sent.length = 0;
    let release: (ids: string[]) => void = () => undefined;
    repository.friendIdsOf.mockImplementationOnce(
      () =>
        new Promise<string[]>((resolve) => {
          release = resolve;
        }),
    );

    activities.set(ME, 'IN_ROOM');
    const first = service.refresh([ME]);
    await Promise.resolve();
    await Promise.resolve();
    activities.set(ME, 'IN_MATCH');
    await service.refresh([ME]);
    release([NOUR]);
    await first;

    expect(sent.at(-1)).toEqual(update(NOUR, ME, 'IN_MATCH'));
  });

  it('never throws when the database fails; it logs instead', async () => {
    const error = jest.spyOn(Logger.prototype, 'error').mockImplementation(() => undefined);
    const { repository, service } = setup();
    await service.connected(socket().client, NOUR);
    repository.activityOf.mockRejectedValue(new Error('db down'));
    repository.friendIdsOf.mockRejectedValue(new Error('db down'));

    await expect(service.connected(socket().client, ME)).resolves.toBeUndefined();
    await expect(service.refresh([ME])).resolves.toBeUndefined();
    service.disconnected(NOUR);
    await jest.advanceTimersByTimeAsync(GRACE);

    expect(error).toHaveBeenCalledTimes(3);
    expect(service.statusOf(NOUR)).toBe('OFFLINE');
  });

  it('sends to one player only, and nothing before the gateway attaches', () => {
    const { sent, service } = setup();
    service.emitToUser(NOUR, 'friend:request', { id: 'r1' });
    expect(sent).toEqual([
      { channel: 'user:nour', event: 'friend:request', payload: { id: 'r1' } },
    ]);

    const detached = new PresenceService(Object.create(null) as PresenceRepository, GRACE);
    expect(() => {
      detached.emitToUser(NOUR, 'friend:request', {});
    }).not.toThrow();
  });

  it('clears pending grace timers on shutdown', async () => {
    const { sent, service } = setup();
    await service.connected(socket().client, ME);
    sent.length = 0;

    service.disconnected(ME);
    service.onModuleDestroy();
    await jest.advanceTimersByTimeAsync(GRACE);

    expect(sent).toEqual([]);
  });

  it('ignores connections that close while the app shuts down', async () => {
    const { repository, sent, service } = setup();
    await service.connected(socket().client, ME);
    sent.length = 0;
    repository.friendIdsOf.mockClear();

    service.onModuleDestroy();
    service.disconnected(ME);
    await jest.advanceTimersByTimeAsync(GRACE * 2);

    expect(jest.getTimerCount()).toBe(0);
    expect(repository.friendIdsOf).not.toHaveBeenCalled();
    expect(sent).toEqual([]);
  });
});
