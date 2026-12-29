import { assert, integer, property } from 'fast-check';

import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { createDeck, DECK_SIZE, HAND_SIZE, type Seat } from './cards';
import { deal, nextDealer, seatAfter } from './deal';
import { shuffle } from './shuffle';

const SEATS: Seat[] = [0, 1, 2, 3];

describe('GAME_RULES §1 — seats and dealer rotation', () => {
  it('rotates the dealer clockwise and wraps after seat 3', () => {
    expect(SEATS.map(nextDealer)).toEqual([1, 2, 3, 0]);
  });

  it('visits every seat once in four rounds', () => {
    let dealer: Seat = 2;
    const dealers: Seat[] = [];
    for (let round = 0; round < 4; round++) {
      dealers.push(dealer);
      dealer = nextDealer(dealer);
    }
    expect(dealers).toEqual([2, 3, 0, 1]);
    expect(dealer).toBe(2);
  });

  it('counts seats clockwise in both directions', () => {
    expect(seatAfter(3)).toBe(0);
    expect(seatAfter(1, 2)).toBe(3);
    expect(seatAfter(0, -1)).toBe(3);
    expect(seatAfter(2, 4)).toBe(2);
  });

  it('rejects an invalid seat', () => {
    expectEngineError(() => nextDealer(4 as Seat), 'INVALID_SEAT');
  });
});

describe('GAME_RULES §2.3 — deal', () => {
  it('gives the first card to the player after the dealer, then one card each clockwise', () => {
    const deck = createDeck();
    const hands = deal(deck, 1);
    expect(hands[2].slice(0, 2)).toEqual([0, 4]);
    expect(hands[3].slice(0, 2)).toEqual([1, 5]);
    expect(hands[0].slice(0, 2)).toEqual([2, 6]);
    expect(hands[1].slice(0, 2)).toEqual([3, 7]);
    expect(hands[1][12]).toBe(51);
  });

  it.each(SEATS)('deals 13 cards to every seat when seat %i deals', (dealer) => {
    const hands = deal(shuffle(createDeck(), new SeededRng(dealer)), dealer);
    expect(hands).toHaveLength(4);
    for (const hand of hands) expect(hand).toHaveLength(HAND_SIZE);
    // The seat after the dealer always receives the top card.
    expect(hands[nextDealer(dealer)][0]).toBe(shuffle(createDeck(), new SeededRng(dealer))[0]);
  });

  it('property: every deal partitions the deck into 4 × 13 disjoint hands', () => {
    assert(
      property(integer(), integer({ min: 0, max: 3 }), (seed, dealerNumber) => {
        const deck = shuffle(createDeck(), new SeededRng(seed));
        const hands = deal(deck, dealerNumber as Seat);
        const all = hands.flat();
        return (
          hands.every((hand) => hand.length === HAND_SIZE) &&
          all.length === DECK_SIZE &&
          new Set(all).size === DECK_SIZE
        );
      }),
    );
  });

  it('refuses a deck that is not exactly the 52 distinct cards', () => {
    const broken = [...createDeck().slice(0, 51), 0];
    expectEngineError(() => deal(broken, 0), 'INVALID_DECK');
  });

  it('refuses an invalid dealer', () => {
    expectEngineError(() => deal(createDeck(), 7 as Seat), 'INVALID_SEAT');
  });
});
