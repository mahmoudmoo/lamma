import { assert, constantFrom, integer, property, tuple } from 'fast-check';

import { type Seat } from '../../core/cards';
import { fairDeal } from '../../core/fair-deal';
import { SECRET_FIELDS } from '../../core/secrets';
import { expectEngineError } from '../../test-utils';
import { SeededRng } from '../../testing/seeded-rng';
import { DEFAULT_TARNEEB_RULE_CONFIG } from '../config';
import {
  applyTarneebRound,
  createTarneebRound,
  legalTarneebRoundActions,
  type TarneebRoundState,
  tarneebRoundViewFor,
} from '../round';
import { legalStep, SEATS, seededSource } from '../test-helpers';
import { decideTarneebBot } from './bot';

import type { BotDifficulty } from '../../contract/game';
import type { Rng } from '../../core/rng';

const freshRound = (seed: number, dealer: Seat = 3): TarneebRoundState =>
  createTarneebRound(
    dealer,
    fairDeal(dealer, seededSource(seed)).hands,
    DEFAULT_TARNEEB_RULE_CONFIG,
  );

const decide = (state: TarneebRoundState, seat: Seat, level: BotDifficulty, rng: Rng) =>
  decideTarneebBot(
    tarneebRoundViewFor(state, seat),
    legalTarneebRoundActions(state, seat),
    level,
    rng,
  );

/** Fails the test if the bot draws a random number. */
const NO_RNG: Rng = {
  randomInt: () => {
    throw new Error('The bot used the RNG');
  },
};

describe('TARNEEB_RULES §8 — the bot’s input (Engineering Standards §10)', () => {
  it.each(SECRET_FIELDS)('refuses an input that carries "%s"', (field) => {
    const state = freshRound(1);
    const leaky = { ...tarneebRoundViewFor(state, 0), [field]: state.hands };
    expectEngineError(
      () => decideTarneebBot(leaky, legalTarneebRoundActions(state, 0), 'normal', NO_RNG),
      'INVALID_BOT_INPUT',
    );
  });

  it('refuses the server’s round state passed as a view', () => {
    const state = freshRound(1);
    const cast = { ...state, seat: 0 as const, hand: state.hands[0] };
    expectEngineError(
      () => decideTarneebBot(cast, legalTarneebRoundActions(state, 0), 'normal', NO_RNG),
      'INVALID_BOT_INPUT',
    );
  });

  it('refuses a seat with no legal move', () => {
    const view = tarneebRoundViewFor(freshRound(1), 0);
    expectEngineError(() => decideTarneebBot(view, [], 'normal', NO_RNG), 'INVALID_BOT_INPUT');
  });

  it('decides the same whatever the hidden hands are, the partner’s included', () => {
    for (let seed = 0; seed < 50; seed++) {
      const state = freshRound(seed);
      const [own, right, partner, left] = state.hands;
      const swapped = createTarneebRound(
        3,
        [own, partner, left, right],
        DEFAULT_TARNEEB_RULE_CONFIG,
      );
      expect(decide(swapped, 0, 'normal', NO_RNG)).toEqual(decide(state, 0, 'normal', NO_RNG));
    }
  });
});

describe('TARNEEB_RULES §8 — the bot’s moves', () => {
  it('are always legal, at any level, in every phase of a round (property)', () => {
    const level = constantFrom<BotDifficulty>('easy', 'normal');
    assert(
      property(
        integer({ min: 0, max: 2 ** 31 }),
        constantFrom(...SEATS),
        tuple(level, level, level, level),
        (seed, dealer, levels) => {
          const rng = new SeededRng(seed);
          let state = freshRound(seed, dealer);
          while (state.turn !== null) {
            const seat = state.turn;
            const action = decide(state, seat, levels.at(seat) ?? 'normal', rng);
            expect(legalTarneebRoundActions(state, seat)).toContainEqual(action);
            state = legalStep(applyTarneebRound(state, seat, action)).state;
          }
          expect(['ENDED', 'REDEAL']).toContain(state.phase);
        },
      ),
      { numRuns: 100 },
    );
  });

  it('normal never uses randomness; easy does, in trick play only', () => {
    let easyMistakes = 0;
    for (let seed = 0; seed < 20; seed++) {
      const rng = new SeededRng(seed);
      let state = freshRound(seed);
      while (state.turn !== null) {
        const seat = state.turn;
        const best = decide(state, seat, 'normal', NO_RNG);
        if (state.phase === 'BIDDING') {
          expect(decide(state, seat, 'easy', NO_RNG)).toEqual(best);
        } else if (JSON.stringify(decide(state, seat, 'easy', rng)) !== JSON.stringify(best)) {
          easyMistakes++;
        }
        state = legalStep(applyTarneebRound(state, seat, best)).state;
      }
    }
    expect(easyMistakes).toBeGreaterThan(0);
  });
});
