import { assert, integer, property } from 'fast-check';

import { DECK_SIZE, HAND_SIZE, SEAT_COUNT } from './index';

describe('GAME_RULES §1–§2 table constants', () => {
  it('deals the whole deck: four seats of 13 cards', () => {
    expect(SEAT_COUNT).toBe(4);
    expect(HAND_SIZE).toBe(13);
    expect(SEAT_COUNT * HAND_SIZE).toBe(DECK_SIZE);
  });

  // Wires fast-check into the engine suite; real property tests arrive with LAM-54.
  it('maps every deck position to exactly one seat', () => {
    assert(
      property(integer({ min: 0, max: DECK_SIZE - 1 }), (position) => {
        const seat = Math.floor(position / HAND_SIZE);
        return seat >= 0 && seat < SEAT_COUNT;
      }),
    );
  });
});
