import { SeededRng } from '../testing/seeded-rng';
import { cardLabel, cardOf, createDeck } from './cards';
import { shuffle } from './shuffle';
import { DISPLAY_SUIT_ORDER, sortHand } from './sort';

const hand = [
  cardOf('hearts', 5),
  cardOf('clubs', 14),
  cardOf('spades', 2),
  cardOf('diamonds', 11),
  cardOf('hearts', 13),
  cardOf('spades', 12),
  cardOf('clubs', 3),
];

const labels = (cards: number[]): string[] => cards.map(cardLabel);

describe('GAME_RULES §1 — hand sorting for display', () => {
  it('groups by suit (♠ ♥ ♣ ♦) and sorts high → low inside a suit', () => {
    expect(labels(sortHand(hand))).toEqual(['Q♠', '2♠', 'K♥', '5♥', 'A♣', '3♣', 'J♦']);
  });

  it('keeps the display order in a Sans round', () => {
    expect(sortHand(hand, 'sans')).toEqual(sortHand(hand));
  });

  it('puts the trump suit first once it is known (§3.5)', () => {
    expect(labels(sortHand(hand, 'diamonds'))).toEqual(['J♦', 'Q♠', '2♠', 'K♥', '5♥', 'A♣', '3♣']);
    expect(labels(sortHand(hand, 'clubs'))).toEqual(['A♣', '3♣', 'Q♠', '2♠', 'K♥', '5♥', 'J♦']);
  });

  it('returns a new array and is independent of the input order', () => {
    const copy = [...hand];
    const sorted = sortHand(hand, 'hearts');
    expect(hand).toEqual(copy);
    expect(sortHand(shuffle(hand, new SeededRng(3)), 'hearts')).toEqual(sorted);
  });

  it('sorts a full deck into the 4 display groups of 13', () => {
    const sorted = sortHand(shuffle(createDeck(), new SeededRng(8)));
    expect(labels(sorted.slice(0, 2))).toEqual(['A♠', 'K♠']);
    expect(labels(sorted.slice(-2))).toEqual(['3♦', '2♦']);
    expect(DISPLAY_SUIT_ORDER).toHaveLength(4);
  });
});
