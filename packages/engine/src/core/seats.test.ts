import { expectEngineError } from '../test-utils';
import { type PerSeat, seatValue } from './seats';

import type { Seat } from './cards';

describe('seatValue', () => {
  const values: PerSeat<string> = ['a', 'b', 'c', 'd'];

  it('reads the value of a seat', () => {
    expect(([0, 1, 2, 3] as Seat[]).map((seat) => seatValue(values, seat))).toEqual(values);
  });

  it.each([-1, 4, 1.5])('rejects %s, which is not a seat', (seat) => {
    expectEngineError(() => seatValue(values, seat as Seat), 'INVALID_SEAT');
  });
});
