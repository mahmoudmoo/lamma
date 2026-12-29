import { expectEngineError } from '../test-utils';
import {
  assertFullDeck,
  cardLabel,
  cardOf,
  createDeck,
  DECK_SIZE,
  HAND_SIZE,
  isCard,
  isFullDeck,
  isSeat,
  type Rank,
  rankOf,
  SEAT_COUNT,
  SUITS,
  suitOf,
} from './cards';
import { EngineError } from './errors';

const ALL_RANKS: Rank[] = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14];

describe('GAME_RULES §1 — table and deck', () => {
  it('has four seats of 13 cards each that use the whole deck', () => {
    expect(SEAT_COUNT).toBe(4);
    expect(HAND_SIZE).toBe(13);
    expect(SEAT_COUNT * HAND_SIZE).toBe(DECK_SIZE);
  });

  it('builds 52 unique cards: every suit × rank exactly once', () => {
    const deck = createDeck();
    expect(deck).toHaveLength(52);
    expect(new Set(deck).size).toBe(52);
    const pairs = new Set(deck.map((card) => `${suitOf(card)}:${rankOf(card)}`));
    expect(pairs.size).toBe(52);
    for (const suit of SUITS) {
      for (const rank of ALL_RANKS) expect(pairs.has(`${suit}:${rank}`)).toBe(true);
    }
  });

  it('round-trips suit and rank through the compact id', () => {
    for (const suit of SUITS) {
      for (const rank of ALL_RANKS) {
        const card = cardOf(suit, rank);
        expect(isCard(card)).toBe(true);
        expect(suitOf(card)).toBe(suit);
        expect(rankOf(card)).toBe(rank);
      }
    }
  });

  it('uses the documented id encoding (suit index × 13 + rank − 2) that the commitment hashes', () => {
    expect(cardOf('clubs', 2)).toBe(0);
    expect(cardOf('clubs', 14)).toBe(12);
    expect(cardOf('diamonds', 2)).toBe(13);
    expect(cardOf('hearts', 10)).toBe(34);
    expect(cardOf('spades', 14)).toBe(51);
  });

  it('orders suits low → high as ♣ < ♦ < ♥ < ♠', () => {
    expect(SUITS).toEqual(['clubs', 'diamonds', 'hearts', 'spades']);
  });

  it('labels cards for logs', () => {
    expect(cardLabel(cardOf('spades', 14))).toBe('A♠');
    expect(cardLabel(cardOf('hearts', 10))).toBe('10♥');
    expect(cardLabel(cardOf('diamonds', 11))).toBe('J♦');
    expect(cardLabel(cardOf('clubs', 12))).toBe('Q♣');
    expect(cardLabel(cardOf('clubs', 13))).toBe('K♣');
  });

  it.each([-1, 52, 1.5, Number.NaN])('rejects the invalid card id %p', (id) => {
    expect(isCard(id)).toBe(false);
    expect(() => suitOf(id)).toThrow(EngineError);
    expectEngineError(() => rankOf(id), 'INVALID_CARD');
  });

  it('rejects a card that does not exist', () => {
    expect(() => cardOf('spades', 1 as Rank)).toThrow(EngineError);
    expect(() => cardOf('spades', 15 as Rank)).toThrow(EngineError);
    expect(() => cardOf('stars' as never, 2)).toThrow(EngineError);
  });

  it('accepts only seats 0–3', () => {
    expect([0, 1, 2, 3].every(isSeat)).toBe(true);
    expect([-1, 4, 0.5, '1'].some(isSeat)).toBe(false);
  });
});

describe('GAME_RULES §2 — full-deck validation', () => {
  it('accepts any permutation of the 52 cards', () => {
    const deck = createDeck().reverse();
    expect(() => {
      assertFullDeck(deck);
    }).not.toThrow();
    expect(isFullDeck(deck)).toBe(true);
  });

  it.each([
    ['a short deck', createDeck().slice(1)],
    ['a long deck', [...createDeck(), 0]],
    ['a duplicated card', [0, ...createDeck().slice(1, 51), 0]],
    ['an invalid id', [...createDeck().slice(0, 51), 52]],
  ])('rejects %s', (_name, deck) => {
    expectEngineError(() => {
      assertFullDeck(deck);
    }, 'INVALID_DECK');
    expect(isFullDeck(deck)).toBe(false);
  });
});
