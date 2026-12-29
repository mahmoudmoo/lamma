import { c } from '../test-utils';
import { isMaster, suitIsOut, unseenAbove, unseenCards } from './card-counting';
import { createDeck, DECK_SIZE } from './cards';

const nothingPlayed = { currentTrick: [], completedTricks: [] };

describe('card counting (public information and the own hand only)', () => {
  const hand = [c('spades', 13), c('hearts', 2)];
  const trick = [{ seat: 1 as const, card: c('spades', 14) }];

  it('leaves out the own hand, the cards on the table and the finished tricks', () => {
    const plays = [3, 4, 5, 6].map((rank, seat) => ({
      seat: seat as 0 | 1 | 2 | 3,
      card: c('clubs', rank),
    }));
    const unseen = unseenCards({
      hand,
      currentTrick: trick,
      completedTricks: [{ plays, winner: 3 }],
    });
    const seen = [...hand, ...trick.map(({ card }) => card), ...plays.map(({ card }) => card)];
    expect(unseen).toHaveLength(DECK_SIZE);
    for (const card of createDeck()) expect(unseen.at(card)).toBe(seen.includes(card) ? 0 : 1);
  });

  it('counts the higher cards still out, and knows when there are none', () => {
    const before = unseenCards({ hand, ...nothingPlayed });
    expect(unseenAbove(c('spades', 13), before)).toBe(1);
    expect(isMaster(c('spades', 13), before)).toBe(false);
    const after = unseenCards({ hand, ...nothingPlayed, currentTrick: trick });
    expect(unseenAbove(c('spades', 13), after)).toBe(0);
    expect(isMaster(c('spades', 13), after)).toBe(true);
    expect(unseenAbove(c('hearts', 2), after)).toBe(12);
  });

  it('knows when no card of a suit is left outside the hand, its lowest card included', () => {
    const clubs = createDeck().slice(0, 13);
    const out = (own: readonly number[]) =>
      suitIsOut('clubs', unseenCards({ hand: own, ...nothingPlayed }));
    expect(out(clubs)).toBe(false);
    expect(out(clubs.slice(1))).toBe(true);
    expect(out(clubs.slice(0, 12))).toBe(true);
  });
});
