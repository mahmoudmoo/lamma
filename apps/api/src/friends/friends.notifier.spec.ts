import { FriendEvent } from '@lamma/shared';

import { FriendsNotifier } from './friends.notifier';

import type { PresenceService } from '../presence/presence.service';

describe('FriendsNotifier (unit)', () => {
  it('sends each event to the one player it is for, on their own connections', () => {
    const presence = { emitToUser: jest.fn() };
    const notifier = new FriendsNotifier(presence as unknown as PresenceService);
    const user = { id: 'u2', username: 'nour', displayName: 'Nour', avatarUrl: null };
    const request = {
      id: 'r1',
      direction: 'INCOMING' as const,
      user,
      createdAt: '2026-12-18T15:00:00.000Z',
    };
    const friend = { ...user, since: '2026-12-18T15:00:00.000Z', presence: 'ONLINE' as const };

    notifier.requestReceived('u1', request);
    notifier.requestAccepted('u3', friend);

    expect(presence.emitToUser.mock.calls).toEqual([
      ['u1', FriendEvent.REQUEST, request],
      ['u3', FriendEvent.ACCEPTED, friend],
    ]);
  });
});
