import { friendshipPair } from './friendship-pair';

const LOW = '1b9d6bcd-bbfd-4b2d-9b5d-ab8dfbbd4bed';
const HIGH = 'c4a760a8-dbcf-4e14-9f39-645a8e5c6b1f';

describe('friendshipPair', () => {
  it('puts the smaller id first whatever the argument order', () => {
    expect(friendshipPair(LOW, HIGH)).toEqual({ userAId: LOW, userBId: HIGH });
    expect(friendshipPair(HIGH, LOW)).toEqual({ userAId: LOW, userBId: HIGH });
  });

  it('compares ids in their canonical lower-case form', () => {
    expect(friendshipPair(HIGH.toUpperCase(), LOW)).toEqual({ userAId: LOW, userBId: HIGH });
  });

  it('rejects a friendship with yourself', () => {
    expect(() => friendshipPair(LOW, LOW.toUpperCase())).toThrow(/two different users/);
  });
});
