import { assert, integer, property } from 'fast-check';

import { type Seat, type Suit } from '../core/cards';
import { verifyDeck } from '../core/commitment';
import { type PerSeat } from '../core/seats';
import { expectEngineError, scriptTricks } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { DEFAULT_TARNEEB_RULE_CONFIG } from './config';
import {
  applyTarneebMatch,
  createTarneebMatch,
  dealNextTarneebRound,
  legalTarneebActions,
  rankTarneebSeats,
  type TarneebMatchState,
  type TarneebMatchStep,
  tarneebMatchViewFor,
} from './match';
import { createTarneebRound, type TarneebAction } from './round';
import { fromTarneebSnapshot, toTarneebSnapshot } from './snapshot';
import { teamOf, teamValue } from './teams';
import { bid, expectRefused, legalStep, PASS, play, SEATS, seededSource } from './test-helpers';

const CONFIG = DEFAULT_TARNEEB_RULE_CONFIG;

const newMatch = (seed = 1, dealer: Seat = 3): TarneebMatchState =>
  createTarneebMatch(CONFIG, seededSource(seed), dealer).state;

const move = (match: TarneebMatchState, action: TarneebAction): TarneebMatchStep =>
  legalStep(applyTarneebMatch(match, match.round.turn ?? 0, action));

function passAll(match: TarneebMatchState): TarneebMatchStep {
  let step: TarneebMatchStep = { state: match, events: [] };
  for (let i = 0; i < 4; i++) step = move(step.state, PASS);
  return step;
}

/** One scripted round: who buys, with what, and the tricks each seat takes. */
interface ScriptedRound {
  readonly buyer: Seat;
  readonly tricks: number;
  readonly trump: Suit;
  readonly taken: PerSeat<number>;
}

/** Plays the open round of `match` by script, on hands that give exactly those tricks. */
function playScripted(
  match: TarneebMatchState,
  { buyer, tricks, trump, taken }: ScriptedRound,
): TarneebMatchStep {
  const { hands, plays } = scriptTricks(taken, buyer, trump);
  let step: TarneebMatchStep = {
    state: { ...match, round: createTarneebRound(match.dealer, hands, match.config) },
    events: [],
  };
  while (step.state.round.phase === 'BIDDING') {
    step = move(step.state, step.state.round.turn === buyer ? bid(tricks, trump) : PASS);
  }
  for (const [seat, card] of plays) {
    step = legalStep(applyTarneebMatch(step.state, seat, play(card)));
  }
  return step;
}

describe('TARNEEB_RULES §1–§2 — starting a match', () => {
  it('deals from the first dealer and commits to the deck before anyone bids', () => {
    const { state, events } = createTarneebMatch(CONFIG, seededSource(1), 2);
    expect(state).toMatchObject({ status: 'IN_ROUND', roundNumber: 1, dealer: 2, totals: [0, 0] });
    const { deckOrder, salt, commitment } = state.deal;
    expect(verifyDeck(deckOrder, salt, commitment)).toBe(true);
    expect(events).toEqual([
      { type: 'ROUND_STARTED', roundNumber: 1, dealer: 2, commitment },
      { type: 'TURN', seat: 3 },
    ]);
  });

  it('a view never holds the deck, the salt or another hand of a live deal', () => {
    const match = newMatch();
    for (const seat of SEATS) {
      const view = tarneebMatchViewFor(match, seat);
      expect(view).not.toHaveProperty('deal');
      expect(view.round).not.toHaveProperty('hands');
      expect(JSON.stringify(view)).not.toContain(match.deal.salt);
      expect(view.commitment).toBe(match.deal.commitment);
    }
  });
});

describe('TARNEEB_RULES §3.6 — redeal', () => {
  it('nobody scores, the voided deal is revealed, and the next dealer deals the round again', () => {
    const start = newMatch(3, 0);
    const { state, events } = passAll(start);
    expect(state).toMatchObject({ status: 'BETWEEN_ROUNDS', totals: [0, 0], history: [] });
    expect(events).toContainEqual({ type: 'DECK_REVEALED', roundNumber: 1, ...start.deal });
    expect(events.some((event) => event.type === 'ROUND_SCORED')).toBe(false);
    expectRefused(applyTarneebMatch(state, 1, PASS), 'NO_ROUND_IN_PROGRESS');

    const next = dealNextTarneebRound(state, seededSource(4)).state;
    expect(next).toMatchObject({ status: 'IN_ROUND', roundNumber: 1, dealer: 1 });
    expect(next.round.turn).toBe(2);
    expect(next.deal.commitment).not.toBe(start.deal.commitment);
  });

  it('refuses to deal while a round is on', () => {
    expectEngineError(() => dealNextTarneebRound(newMatch(), seededSource(1)), 'ROUND_IN_PROGRESS');
  });
});

describe('TARNEEB_RULES §6–§7 — a full match', () => {
  it('adds up team scores, may go below zero, and ends when a team reaches 31', () => {
    const script: [ScriptedRound, [number, number]][] = [
      // Bid 9, took 7 (4 + 3): −9 and +6.
      [{ buyer: 0, tricks: 9, trump: 'hearts', taken: [4, 3, 3, 3] }, [-9, 6]],
      // Bid 8, took 10 (4 + 6): +10.
      [{ buyer: 3, tricks: 8, trump: 'spades', taken: [2, 4, 1, 6] }, [-9, 16]],
      // Kaboot missed by one: −26 and +1.
      [{ buyer: 2, tricks: 13, trump: 'clubs', taken: [6, 1, 6, 0] }, [-35, 17]],
      // Made 7 with 13: no bonus, 30 is still short of 31.
      [{ buyer: 1, tricks: 7, trump: 'diamonds', taken: [0, 7, 0, 6] }, [-35, 30]],
      // Kaboot made: +26.
      [{ buyer: 0, tricks: 13, trump: 'spades', taken: [7, 0, 6, 0] }, [-9, 30]],
      // Bid 7, took 6: the other team gets its 7 tricks and passes 31.
      [{ buyer: 2, tricks: 7, trump: 'hearts', taken: [2, 3, 4, 4] }, [-16, 37]],
    ];
    let match = newMatch(1, 3);
    script.forEach(([round, totals], i) => {
      if (i > 0) match = dealNextTarneebRound(match, seededSource(i)).state;
      expect(match).toMatchObject({ roundNumber: i + 1, dealer: (3 + i) % 4 });
      const { state, events } = playScripted(match, round);
      match = state;
      expect(match.totals).toEqual(totals);
      expect(match.status).toBe(i === script.length - 1 ? 'ENDED' : 'BETWEEN_ROUNDS');
      expect(events).toContainEqual(
        expect.objectContaining({ type: 'ROUND_SCORED', roundNumber: i + 1, totals }),
      );
      expect(events).toContainEqual({ type: 'DECK_REVEALED', roundNumber: i + 1, ...match.deal });
      if (match.status === 'ENDED') {
        expect(events.at(-1)).toEqual({ type: 'MATCH_ENDED', ranking: match.ranking });
      }
    });
    expect(match.history).toHaveLength(script.length);
    expect(match.ranking).toEqual([
      { seat: 1, total: 37, place: 1 },
      { seat: 3, total: 37, place: 1 },
      { seat: 0, total: -16, place: 3 },
      { seat: 2, total: -16, place: 3 },
    ]);
    expect(legalTarneebActions(match, 0)).toEqual([]);
    expectRefused(applyTarneebMatch(match, 0, PASS), 'MATCH_OVER');
    expectEngineError(() => dealNextTarneebRound(match, seededSource(1)), 'MATCH_OVER');
  });

  it('ends on exactly 31', () => {
    const { state } = playScripted(
      { ...newMatch(), totals: [24, 30] },
      { buyer: 0, tricks: 7, trump: 'hearts', taken: [4, 3, 3, 3] },
    );
    expect(state).toMatchObject({ status: 'ENDED', totals: [31, 30] });
    expect(state.ranking?.map((row) => row.seat)).toEqual([0, 2, 1, 3]);
  });

  it('partners share a place, the winning team first', () => {
    expect(rankTarneebSeats([31, -9]).map((row) => row.place)).toEqual([1, 1, 3, 3]);
    expect(rankTarneebSeats([5, 40]).map((row) => row.seat)).toEqual([1, 3, 0, 2]);
  });
});

describe('play-through properties', () => {
  it('52 unique cards, 13 per hand, 13 tricks, consistent scores and snapshots', () => {
    assert(
      property(integer({ min: 0, max: 2 ** 31 - 1 }), (seed) => {
        const rng = new SeededRng(seed);
        let match = newMatch(seed, rng.randomInt(4) as Seat);
        for (let deals = 1; deals <= 6 && match.status !== 'ENDED'; deals++) {
          expect(match.round.hands.map((hand) => hand.length)).toEqual([13, 13, 13, 13]);
          expect(new Set(match.round.hands.flat()).size).toBe(52);
          const before = match.totals;
          while (match.round.turn !== null) {
            const legal = legalTarneebActions(match, match.round.turn);
            // Half the time the first option, so passes and long auctions both happen.
            const pick = rng.randomInt(2) === 0 ? 0 : rng.randomInt(legal.length);
            match = move(match, legal.at(pick) ?? PASS).state;
          }
          expect(fromTarneebSnapshot(JSON.parse(JSON.stringify(toTarneebSnapshot(match))))).toEqual(
            match,
          );
          const { round } = match;
          if (round.contract === null || round.buyer === null) {
            expect(match.totals).toEqual(before);
          } else {
            const cards = round.completedTricks.flatMap((t) => t.plays.map((p) => p.card));
            expect(round.completedTricks).toHaveLength(13);
            expect(new Set(cards).size).toBe(52);
            expect(round.teamTricks[0] + round.teamTricks[1]).toBe(13);
            const wonBy = (team: number) =>
              round.completedTricks.filter((t) => teamOf(t.winner) === team).length;
            expect(round.teamTricks).toEqual([wonBy(0), wonBy(1)]);
            // §6 — the Buyer's team gains exactly when it made its bid; only one team ever gains.
            const gained = match.totals.map((total, team) => total - (before.at(team) ?? 0));
            const buying = teamOf(round.buyer);
            const made = teamValue(round.teamTricks, buying) >= round.contract.tricks;
            expect((gained.at(buying) ?? 0) > 0).toBe(made);
            expect(gained.filter((points) => points > 0)).toHaveLength(1);
          }
          const summed = [0, 1].map((team) =>
            match.history.reduce((sum, { scores }) => sum + (scores.at(team) ?? 0), 0),
          );
          expect(match.totals).toEqual(summed);
          expect(match.status === 'ENDED').toBe(Math.max(...match.totals) >= 31);
          if (match.status === 'BETWEEN_ROUNDS') {
            match = dealNextTarneebRound(match, seededSource(seed + deals)).state;
          }
        }
      }),
      { numRuns: 40 },
    );
  });
});
