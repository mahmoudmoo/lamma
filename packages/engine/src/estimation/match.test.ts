import { assert, integer, property } from 'fast-check';

import { type Card, type Seat } from '../core/cards';
import { verifyDeck } from '../core/commitment';
import { EngineError } from '../core/errors';
import { type DealSource } from '../core/fair-deal';
import { type PerSeat, seatValue } from '../core/seats';
import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { DEFAULT_RULE_CONFIG, resolveRuleConfig, type RuleConfig } from './config';
import {
  applyMatch,
  createMatch,
  dealNextRound,
  legalMatchActions,
  type MatchApplyResult,
  type MatchEvent,
  type MatchState,
  matchViewFor,
  rankSeats,
} from './match';
import { type RoundAction } from './round';
import { fromSnapshot, toSnapshot } from './snapshot';

const SEATS: Seat[] = [0, 1, 2, 3];

function source(seed: number): DealSource {
  const rng = new SeededRng(seed);
  return {
    rng,
    saltSource: (size) => Uint8Array.from({ length: size }, () => rng.randomInt(256)),
  };
}

function ok(outcome: MatchApplyResult | EngineError): MatchApplyResult {
  if (outcome instanceof EngineError) throw new Error(`${outcome.code}: ${outcome.message}`);
  return outcome;
}

function expectReturnedError(outcome: MatchApplyResult | EngineError, code: string): void {
  expect(outcome).toBeInstanceOf(EngineError);
  expect((outcome as EngineError).code).toBe(code);
}

/** The seat to move and a random legal action for it (biased to the first: pass / lowest). */
function randomMove(match: MatchState, rng: SeededRng): [Seat, RoundAction] {
  const seat = match.round.turn;
  if (seat === null) throw new Error('A live round always has a seat to move');
  const options = legalMatchActions(match, seat);
  const action = options.at(rng.randomInt(2) === 0 ? 0 : rng.randomInt(options.length));
  if (action === undefined) throw new Error('The seat to move always has a legal action');
  return [seat, action];
}

/** Nobody Dash Calls (§3.3), then all four pass: §3.6 redeal. */
function redeal(match: MatchState): MatchApplyResult {
  let outcome: MatchApplyResult = { state: match, events: [] };
  for (let i = 0; i < 8; i++) {
    const seat = outcome.state.round.turn ?? 0;
    const type = outcome.state.round.phase === 'DASH_CALLING' ? 'NO_DASH_CALL' : 'PASS';
    outcome = ok(applyMatch(outcome.state, seat, { type }));
  }
  return outcome;
}

/** Plays random legal moves until the current round is over; returns every event. */
function finishRound(
  match: MatchState,
  rng: SeededRng,
): { state: MatchState; events: MatchEvent[] } {
  let state = match;
  const events: MatchEvent[] = [];
  while (state.status === 'IN_ROUND') {
    const [seat, action] = randomMove(state, rng);
    const outcome = ok(applyMatch(state, seat, action));
    events.push(...outcome.events);
    state = outcome.state;
  }
  return { state, events };
}

describe('GAME_RULES §1–§2 — starting a match', () => {
  it('deals round 1 from the first dealer, commits before bidding and starts after the dealer', () => {
    const { state, events } = createMatch(DEFAULT_RULE_CONFIG, source(1), 2);
    expect(state).toMatchObject({ status: 'IN_ROUND', roundNumber: 1, dealer: 2, redeals: 0 });
    expect(state.totals).toEqual([0, 0, 0, 0]);
    expect(state.round.turn).toBe(3);
    expect(verifyDeck(state.deal.deckOrder, state.deal.salt, state.deal.commitment)).toBe(true);
    expect(events).toEqual([
      { type: 'ROUND_STARTED', roundNumber: 1, dealer: 2, commitment: state.deal.commitment },
      { type: 'TURN', seat: 3 },
    ]);
  });

  it('defaults the first dealer to seat 0 and rejects a bad seat', () => {
    expect(createMatch(DEFAULT_RULE_CONFIG, source(1)).state.dealer).toBe(0);
    expectEngineError(() => createMatch(DEFAULT_RULE_CONFIG, source(1), 4 as Seat), 'INVALID_SEAT');
  });

  it('deals from the injected RNG: same seed, same deal; different seed, different deal', () => {
    const a = createMatch(DEFAULT_RULE_CONFIG, source(7)).state;
    const b = createMatch(DEFAULT_RULE_CONFIG, source(7)).state;
    const c = createMatch(DEFAULT_RULE_CONFIG, source(8)).state;
    expect(a.deal).toEqual(b.deal);
    expect(a.deal.deckOrder).not.toEqual(c.deal.deckOrder);
  });
});

describe('GAME_RULES §3.6 — redeal', () => {
  it('reveals the voided deal, keeps the round number and rotates the dealer', () => {
    const start = createMatch(DEFAULT_RULE_CONFIG, source(3), 0).state;
    const { state, events } = redeal(start);
    expect(state.status).toBe('BETWEEN_ROUNDS');
    expect(state.round.phase).toBe('REDEAL');
    expect(events).toContainEqual({ type: 'DECK_REVEALED', roundNumber: 1, ...start.deal });
    expect(state.history).toEqual([]);
    expectReturnedError(applyMatch(state, 1, { type: 'PASS' }), 'NO_ROUND_IN_PROGRESS');
    const next = dealNextRound(state, source(4));
    expect(next.state).toMatchObject({ status: 'IN_ROUND', roundNumber: 1, dealer: 1, redeals: 1 });
    expect(next.events[0]).toMatchObject({ type: 'ROUND_STARTED', roundNumber: 1, dealer: 1 });
    expect(next.state.deal.commitment).not.toBe(start.deal.commitment);
  });

  it('refuses to deal while a round is in progress', () => {
    const start = createMatch(DEFAULT_RULE_CONFIG, source(3)).state;
    expectEngineError(() => dealNextRound(start, source(4)), 'ROUND_IN_PROGRESS');
  });
});

describe('GAME_RULES §6–§7 — rounds, totals and the end of the match', () => {
  it('scores each round, reveals its deal, rotates the dealer and ends after N rounds', () => {
    const config = resolveRuleConfig({ rounds: 3 });
    const rng = new SeededRng(11);
    let match = createMatch(config, source(11), 3).state;
    const dealers: Seat[] = [];
    let roundsScored = 0;
    for (let deals = 0; match.status !== 'ENDED'; deals++) {
      if (deals > 0) match = dealNextRound(match, source(100 + deals)).state;
      dealers.push(match.dealer);
      const before = match;
      const { state, events } = finishRound(match, rng);
      match = state;
      const revealed = events.find((e) => e.type === 'DECK_REVEALED');
      expect(revealed).toEqual({
        type: 'DECK_REVEALED',
        roundNumber: before.roundNumber,
        ...before.deal,
      });
      if (state.round.phase === 'ENDED') {
        roundsScored++;
        const scored = events.find((e) => e.type === 'ROUND_SCORED');
        expect(scored).toMatchObject({ roundNumber: roundsScored, totals: state.totals });
        expect(state.history).toHaveLength(roundsScored);
        expect(state.history.at(-1)?.reveal).toEqual(before.deal);
      }
    }
    // §1 — clockwise every deal (redeals included).
    dealers.forEach((dealer, i) => {
      expect(dealer).toBe((3 + i) % 4);
    });
    expect(match.history).toHaveLength(3);
    expect(match.roundNumber).toBe(3);
    // Totals are exactly the sum of the round scores.
    const summed = SEATS.map((seat) =>
      match.history.reduce((sum, record) => sum + seatValue(record.scores, seat).total, 0),
    );
    expect(match.totals).toEqual(summed);
    expect(match.ranking).toEqual(rankSeats(match.totals));
    expect(legalMatchActions(match, 0)).toEqual([]);
    expectReturnedError(applyMatch(match, 0, { type: 'PASS' }), 'MATCH_OVER');
    expectEngineError(() => dealNextRound(match, source(1)), 'MATCH_OVER');
  });

  it('announces the final ranking with the last round', () => {
    const config = resolveRuleConfig({ rounds: 1 });
    const rng = new SeededRng(5);
    let match = createMatch(config, source(5)).state;
    let events: MatchEvent[] = [];
    while (match.status !== 'ENDED') {
      if (match.status === 'BETWEEN_ROUNDS') match = dealNextRound(match, source(6)).state;
      ({ state: match, events } = finishRound(match, rng));
    }
    expect(events.at(-1)).toEqual({ type: 'MATCH_ENDED', ranking: match.ranking });
  });
});

describe('GAME_RULES §7 — ranking with ties', () => {
  it.each<[string, PerSeat<number>, [Seat, number][]]>([
    [
      'no ties',
      [10, 40, -5, 20],
      [
        [1, 1],
        [3, 2],
        [0, 3],
        [2, 4],
      ],
    ],
    [
      'a tie for first shares 1st, next is 3rd',
      [30, 30, 10, -2],
      [
        [0, 1],
        [1, 1],
        [2, 3],
        [3, 4],
      ],
    ],
    [
      'a tie in the middle',
      [50, 5, 5, 60],
      [
        [3, 1],
        [0, 2],
        [1, 3],
        [2, 3],
      ],
    ],
    [
      'everyone tied',
      [0, 0, 0, 0],
      [
        [0, 1],
        [1, 1],
        [2, 1],
        [3, 1],
      ],
    ],
  ])('%s', (_, totals, expected) => {
    expect(rankSeats(totals).map((s) => [s.seat, s.place])).toEqual(expected);
  });
});

describe('Engineering Standards §10 — matchViewFor', () => {
  it('never contains the live deck order, the salt or another seat’s hand', () => {
    const rng = new SeededRng(21);
    let match = createMatch(resolveRuleConfig({ rounds: 1 }), source(21)).state;
    while (match.status !== 'ENDED') {
      if (match.status === 'BETWEEN_ROUNDS') match = dealNextRound(match, source(22)).state;
      for (const seat of SEATS) {
        const view = matchViewFor(match, seat);
        const json = JSON.stringify(view);
        if (match.status === 'IN_ROUND') expect(json).not.toContain(match.deal.salt);
        expect(Object.keys(view)).not.toContain('deal');
        expect(view.round.hand).toEqual(seatValue(match.round.hands, seat));
        expect(Object.keys(view.round)).not.toContain('hands');
        expect(view.commitment).toBe(match.deal.commitment);
      }
      const [seat, action] = randomMove(match, rng);
      match = ok(applyMatch(match, seat, action)).state;
    }
    // After the end, the reveal is public through the history.
    expect(JSON.stringify(matchViewFor(match, 0))).toContain(match.deal.salt);
  });

  it('passes illegal moves through as errors without changing the match', () => {
    const match = createMatch(DEFAULT_RULE_CONFIG, source(2), 0).state;
    const outcome = applyMatch(match, 3, { type: 'NO_DASH_CALL' });
    expect(outcome).toBeInstanceOf(EngineError);
    expect((outcome as EngineError).code).toBe('NOT_YOUR_TURN');
  });
});

/** A random full match; `check` runs after every move. */
function randomMatch(
  seed: number,
  config: RuleConfig,
  check: (match: MatchState, events: readonly MatchEvent[]) => void,
): MatchState {
  const rng = new SeededRng(seed);
  let match = createMatch(config, source(seed), rng.randomInt(4) as Seat).state;
  for (let deals = 1; match.status !== 'ENDED'; deals++) {
    if (deals > 30) throw new Error('Too many redeals');
    if (match.status === 'BETWEEN_ROUNDS') match = dealNextRound(match, source(seed + deals)).state;
    while (match.status === 'IN_ROUND') {
      const [seat, action] = randomMove(match, rng);
      const outcome = ok(applyMatch(match, seat, action));
      match = outcome.state;
      check(match, outcome.events);
    }
  }
  return match;
}

describe('play-through properties', () => {
  it('every round has 13 tricks of 52 distinct cards, tricks add up to 13, snapshots round-trip', () => {
    assert(
      property(
        integer({ min: 0, max: 2 ** 31 - 1 }),
        integer({ min: 1, max: 3 }),
        (seed, rounds) => {
          const config = resolveRuleConfig({ rounds });
          let moves = 0;
          const final = randomMatch(seed, config, (match, events) => {
            moves++;
            // Round-trip through JSON, as the server persists it after every move.
            const restored = fromSnapshot(JSON.parse(JSON.stringify(toSnapshot(match))));
            expect(restored).toEqual(match);
            if (events.some((e) => e.type === 'ROUND_ENDED')) {
              const { round } = match;
              expect(round.completedTricks).toHaveLength(13);
              const cards: Card[] = round.completedTricks.flatMap((t) =>
                t.plays.map((p) => p.card),
              );
              expect(new Set(cards).size).toBe(52);
              expect(round.tricksWon.reduce((a, b) => a + b, 0)).toBe(13);
              expect(round.hands.every((hand) => hand.length === 0)).toBe(true);
            }
          });
          expect(moves).toBeGreaterThan(0);
          expect(final.history).toHaveLength(rounds);
          expect(final.ranking).toHaveLength(4);
        },
      ),
      { numRuns: 25 },
    );
  });
});
