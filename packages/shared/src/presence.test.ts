import {
  PRESENCE_GRACE_MS,
  PresenceServerEvent,
  PresenceSnapshotPayloadSchema,
  PresenceStatusSchema,
  PresenceUpdatePayloadSchema,
} from './presence';

const ID = '7d1b2c64-34a8-4c5e-9a2f-3f2a9b8c1d10';

describe('presence', () => {
  it('waits 20 seconds before a dropped player reads offline', () => {
    expect(PRESENCE_GRACE_MS).toBe(20_000);
  });

  it('knows the four statuses', () => {
    expect(PresenceStatusSchema.options).toEqual(['ONLINE', 'IN_ROOM', 'IN_MATCH', 'OFFLINE']);
    expect(PresenceStatusSchema.safeParse('AWAY').success).toBe(false);
  });

  it('parses an update and drops unknown keys', () => {
    expect(PresenceUpdatePayloadSchema.parse({ userId: ID, status: 'IN_MATCH', x: 1 })).toEqual({
      userId: ID,
      status: 'IN_MATCH',
    });
    expect(PresenceUpdatePayloadSchema.safeParse({ userId: 'me', status: 'ONLINE' }).success).toBe(
      false,
    );
  });

  it('parses a snapshot', () => {
    expect(
      PresenceSnapshotPayloadSchema.parse({ friends: [{ userId: ID, status: 'OFFLINE' }] }),
    ).toEqual({ friends: [{ userId: ID, status: 'OFFLINE' }] });
    expect(PresenceSnapshotPayloadSchema.safeParse({}).success).toBe(false);
  });

  it('names its events', () => {
    expect(PresenceServerEvent).toEqual({
      UPDATE: 'presence:update',
      SNAPSHOT: 'presence:snapshot',
    });
  });
});
