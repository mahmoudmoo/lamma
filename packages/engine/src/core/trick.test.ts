import { expectEngineError } from '../test-utils';
import { cardOf, type Card, type Seat, type Trump } from './cards';
import { playableCards, type TrickPlay, trickWinner } from './trick';

const c = cardOf;
const plays = (...cards: Card[]): TrickPlay[] =>
  cards.map((card, i) => ({ seat: ((2 + i) % 4) as Seat, card }));

describe('GAME_RULES §5.3 — trick winner matrix', () => {
  // Seats in `plays` are 2, 3, 0, 1 (seat 2 leads).
  it.each<[string, TrickPlay[], Trump, Seat]>([
    [
      'highest of the led suit, no trump played',
      plays(c('hearts', 9), c('hearts', 12), c('hearts', 2), c('hearts', 10)),
      'spades',
      3,
    ],
    [
      'an off-suit (non-trump) ace never wins',
      plays(c('hearts', 3), c('clubs', 14), c('diamonds', 14), c('hearts', 4)),
      'spades',
      1,
    ],
    [
      'any trump beats the led suit',
      plays(c('hearts', 14), c('hearts', 13), c('spades', 2), c('hearts', 12)),
      'spades',
      0,
    ],
    [
      'the highest of several trumps wins',
      plays(c('hearts', 14), c('spades', 5), c('spades', 11), c('spades', 3)),
      'spades',
      0,
    ],
    [
      'a trump lead is won by the highest trump',
      plays(c('diamonds', 4), c('diamonds', 14), c('clubs', 14), c('diamonds', 9)),
      'diamonds',
      3,
    ],
    [
      'Sans: the highest of the led suit, whatever else is played',
      plays(c('clubs', 5), c('spades', 14), c('clubs', 13), c('hearts', 14)),
      'sans',
      0,
    ],
    [
      'Sans: the leader keeps it when nobody follows',
      plays(c('clubs', 2), c('spades', 14), c('diamonds', 14), c('hearts', 14)),
      'sans',
      2,
    ],
  ])('%s', (_, trick, trump, winner) => {
    expect(trickWinner(trick, trump)).toBe(winner);
  });

  it('reports who is winning a partial trick', () => {
    expect(trickWinner(plays(c('hearts', 9)), 'clubs')).toBe(2);
    expect(trickWinner(plays(c('hearts', 9), c('clubs', 2)), 'clubs')).toBe(3);
  });

  it('rejects an empty or oversized trick', () => {
    expectEngineError(() => trickWinner([], 'sans'), 'INVALID_ACTION');
    const five = [...plays(1, 2, 3, 4), { seat: 2 as Seat, card: 5 }];
    expectEngineError(() => trickWinner(five, 'sans'), 'INVALID_ACTION');
  });
});

describe('GAME_RULES §5.2 — follow suit', () => {
  const hand = [c('hearts', 5), c('hearts', 14), c('spades', 3), c('clubs', 9)];

  it('allows any card when leading', () => {
    expect(playableCards(hand, [])).toEqual(hand);
  });

  it('only allows the led suit when the seat has it', () => {
    expect(playableCards(hand, plays(c('hearts', 2)))).toEqual([c('hearts', 5), c('hearts', 14)]);
  });

  it('allows any card when the seat is void in the led suit', () => {
    expect(playableCards(hand, plays(c('diamonds', 2)))).toEqual(hand);
  });
});
