import { SeededRng } from '../testing/seeded-rng';
import { assertFullDeck, createDeck } from './cards';
import { verifyDeck } from './commitment';
import { deal } from './deal';
import { fairDeal } from './fair-deal';
import { shuffle } from './shuffle';

describe('GAME_RULES §2 — fairDeal', () => {
  it('deals the committed order: 13 cards each, 52 in all, and the reveal checks out', () => {
    const { hands, reveal } = fairDeal(2, { rng: new SeededRng(1) });

    expect(hands.map((hand) => hand.length)).toEqual([13, 13, 13, 13]);
    expect(() => {
      assertFullDeck(hands.flat());
    }).not.toThrow();
    expect(hands).toEqual(deal(reveal.deckOrder, 2));
    expect(verifyDeck(reveal.deckOrder, reveal.salt, reveal.commitment)).toBe(true);
    expect(Object.isFrozen(reveal.deckOrder)).toBe(true);
  });

  it('shuffles with the injected RNG and salts with the injected source', () => {
    const saltSource = (size: number) => new Uint8Array(size).fill(7);
    const { reveal } = fairDeal(0, { rng: new SeededRng(5), saltSource });

    expect(reveal.deckOrder).toEqual(shuffle(createDeck(), new SeededRng(5)));
    expect(reveal.salt).toBe('07'.repeat(32));
  });

  it('salts every deal differently by default', () => {
    const salts = [1, 2].map(() => fairDeal(0, { rng: new SeededRng(5) }).reveal.salt);
    expect(salts[0]).not.toBe(salts[1]);
  });
});
