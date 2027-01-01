import { verifyDeck } from '../core/commitment';
import { EngineError } from '../core/errors';
import { seatValue } from '../core/seats';
import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { decideTrixBot } from './bots';
import { SEVEN_OF_HEARTS } from './contracts';
import {
  applyTrixMatch,
  createTrixMatch,
  dealNextTrixRound,
  legalTrixActions,
  rankTrixSeats,
  type TrixMatchStep,
  trixMatchViewFor,
} from './match';
import { fromTrixSnapshot, toTrixSnapshot } from './snapshot';
import {
  choose,
  COMPLEX,
  expectRefused,
  legalStep,
  must,
  SEATS,
  seededSource,
  SOLO,
} from './test-helpers';

/** Plays a whole match with bots; every step is kept. */
function playMatch(config = SOLO, seed = 7): TrixMatchStep[] {
  const rng = new SeededRng(seed);
  let step = createTrixMatch(config, seededSource(seed), 3);
  const steps = [step];
  while (step.state.status !== 'ENDED') {
    if (steps.length > 5_000) throw new Error('stuck');
    if (step.state.status === 'BETWEEN_ROUNDS') {
      step = dealNextTrixRound(step.state, seededSource(steps.length));
    } else {
      const seat = step.state.round.turn ?? 0;
      const legal = legalTrixActions(step.state, seat);
      const view = trixMatchViewFor(step.state, seat).round;
      const action = decideTrixBot(view, legal, seat % 2 === 0 ? 'easy' : 'normal', rng);
      step = legalStep(applyTrixMatch(step.state, seat, action));
    }
    steps.push(step);
  }
  return steps;
}

describe('TRIX_RULES §2–§3 — starting a match', () => {
  it('deals, commits to the deck, and makes the holder of the 7♥ the first king', () => {
    const { state, events } = createTrixMatch(SOLO, seededSource(1), 2);
    const king = state.round.king;
    expect(seatValue(state.round.hands, king)).toContain(SEVEN_OF_HEARTS);
    expect(state).toMatchObject({ status: 'IN_ROUND', roundNumber: 1, kingdom: 1, dealer: 2 });
    const { deckOrder, salt, commitment } = state.deal;
    expect(verifyDeck(deckOrder, salt, commitment)).toBe(true);
    expect(events).toEqual([
      { type: 'ROUND_STARTED', roundNumber: 1, dealer: 2, king, commitment },
      { type: 'TURN', seat: king },
    ]);
  });

  it('a view holds no deck, salt or other hand', () => {
    const { state } = createTrixMatch(SOLO, seededSource(1), 0);
    for (const seat of SEATS) {
      const view = trixMatchViewFor(state, seat);
      expect(view).not.toHaveProperty('deal');
      expect(view.round).not.toHaveProperty('hands');
      expect(view.round.hand).toEqual(seatValue(state.round.hands, seat));
      expect(view.commitment).toBe(state.deal.commitment);
    }
  });
});

describe.each([
  ['Trix', SOLO, 20, 5],
  ['Trix Complex', COMPLEX, 8, 2],
] as const)('TRIX_RULES §3 — a whole match of %s', (_, config, rounds, perKingdom) => {
  const steps = playMatch(config);
  const last = must(steps.at(-1)).state;

  it(`plays ${rounds} rounds: every seat is king once, for every game of its kingdom`, () => {
    expect(last.history).toHaveLength(rounds);
    const kings = last.history.map((round) => round.king);
    const [first = 0] = kings;
    SEATS.forEach((step) => {
      const kingdom = last.history.slice(step * perKingdom, (step + 1) * perKingdom);
      expect(new Set(kingdom.map((r) => r.king))).toEqual(new Set([(first + step) % 4]));
      expect(new Set(kingdom.map((r) => r.contract)).size).toBe(perKingdom);
    });
    last.history.forEach((round, i) => {
      expect(round.dealer).toBe((3 + i) % 4);
    });
  });

  it('adds up the round scores into the totals and ranks the seats', () => {
    const sums = SEATS.map((seat) =>
      last.history.reduce((sum, r) => sum + seatValue(r.scores, seat), 0),
    );
    expect(last.totals).toEqual(sums);
    expect(last.status).toBe('ENDED');
    expect(last.ranking).toEqual(rankTrixSeats(last.totals));
    expect(steps.at(-1)?.events.at(-1)).toEqual({ type: 'MATCH_ENDED', ranking: last.ranking });
  });

  it('survives a snapshot at any moment', () => {
    steps
      .filter((_, i) => i % 25 === 0 || i === steps.length - 1)
      .forEach(({ state }) => {
        const stored: unknown = JSON.parse(JSON.stringify(toTrixSnapshot(state)));
        expect(fromTrixSnapshot(stored)).toEqual(state);
      });
  });

  it('refuses moves and deals after the end', () => {
    expectRefused(applyTrixMatch(last, 0, choose('KING')), 'MATCH_OVER');
    expectEngineError(() => dealNextTrixRound(last, seededSource(1)), 'MATCH_OVER');
  });
});

describe('between rounds', () => {
  it('refuses moves until the next deal, and refuses to deal mid-round', () => {
    const steps = playMatch(COMPLEX, 3);
    const between = must(steps.find((s) => s.state.status === 'BETWEEN_ROUNDS')).state;
    expectRefused(applyTrixMatch(between, 0, choose('TRIX')), 'NO_ROUND_IN_PROGRESS');
    expectEngineError(
      () => dealNextTrixRound(must(steps[0]).state, seededSource(1)),
      'ROUND_IN_PROGRESS',
    );
    const next = dealNextTrixRound(between, seededSource(9));
    expect(next.state.round.played).toEqual([between.round.contract]);
    expect(next.state.round.king).toBe(between.round.king);
    const refused = applyTrixMatch(next.state, next.state.round.turn ?? 0, choose('KING'));
    expect(refused).toBeInstanceOf(EngineError);
  });

  it('shares a place between tied totals', () => {
    expect(rankTrixSeats([100, 100, -20, 100])).toEqual([
      { seat: 0, total: 100, place: 1 },
      { seat: 1, total: 100, place: 1 },
      { seat: 3, total: 100, place: 1 },
      { seat: 2, total: -20, place: 4 },
    ]);
  });
});
