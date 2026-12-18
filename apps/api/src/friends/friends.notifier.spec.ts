import { Logger } from '@nestjs/common';

import { FriendsNotifier } from './friends.notifier';

describe('FriendsNotifier (unit)', () => {
  it('only logs ids until the presence gateway delivers the events', () => {
    const debug = jest.spyOn(Logger.prototype, 'debug').mockImplementation(() => undefined);
    const notifier = new FriendsNotifier();
    const user = { id: 'u2', username: 'nour', displayName: 'Nour', avatarUrl: null };

    notifier.requestReceived('u1', {
      id: 'r1',
      direction: 'INCOMING',
      user,
      createdAt: '2026-12-18T15:00:00.000Z',
    });
    notifier.requestAccepted('u1', {
      ...user,
      since: '2026-12-18T15:00:00.000Z',
      presence: 'OFFLINE',
    });

    expect(debug.mock.calls.map((call) => String(call[0]))).toEqual([
      'friend:request r1 for u1 (not delivered yet)',
      'friend:accepted by u2 for u1 (not delivered yet)',
    ]);
    debug.mockRestore();
  });
});
