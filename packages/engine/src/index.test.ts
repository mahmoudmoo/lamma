import * as engine from './index';
import * as testing from './testing';

describe('Engineering Standards §10 — fair-dealing guards', () => {
  afterEach(() => {
    jest.restoreAllMocks();
  });

  // The static guard is the `no-restricted-properties` rule in eslint.config.mjs (CI lint job).
  // This runtime guard proves no engine code path reaches the non-crypto PRNG, even indirectly.
  it('never calls the non-crypto Math PRNG while shuffling, dealing, committing or sorting', () => {
    const prng = jest.spyOn(Math, 'random');
    const rng = new engine.CryptoRng();
    let dealer: engine.Seat = 0;
    for (let round = 0; round < 8; round++) {
      const deck = engine.shuffle(engine.createDeck(), rng);
      const { commitment, salt } = engine.commitDeck(deck);
      const hands = engine.deal(deck, dealer);
      hands.forEach((hand) => engine.sortHand(hand, 'spades'));
      expect(engine.verifyDeck(deck, salt, commitment)).toBe(true);
      dealer = engine.nextDealer(dealer);
    }
    engine.resolveRuleConfig({ rounds: 13 });
    expect(prng).not.toHaveBeenCalled();
  });

  it('does not export the seeded RNG from the production entry', () => {
    expect(Object.keys(engine)).not.toContain('SeededRng');
    expect(Object.keys(testing).sort()).toEqual([
      'SeededRng',
      'simulateBots',
      'simulateTarneebBots',
    ]);
    expect(Object.keys(engine)).not.toContain('simulateBots');
    expect(Object.keys(engine)).not.toContain('simulateTarneebBots');
  });

  it('exports the production building blocks', () => {
    for (const name of [
      'CryptoRng',
      'shuffle',
      'deal',
      'commitDeck',
      'verifyDeck',
      'sortHand',
      'createRound',
      'apply',
      'legalActions',
      'viewFor',
      'HeuristicBot',
      'assertSeatViewOnly',
      'fairDeal',
      'gameFor',
      'estimationGame',
      'tarneebGame',
    ]) {
      expect(Object.keys(engine)).toContain(name);
    }
  });
});
