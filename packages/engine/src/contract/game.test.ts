import { type Seat } from '../core/cards';
import { verifyDeck } from '../core/commitment';
import { EngineError } from '../core/errors';
import { SECRET_FIELDS } from '../core/secrets';
import { resolveRuleConfig } from '../estimation/config';
import { GAME_TYPES, gameFor } from '../registry';
import { resolveTarneebRuleConfig } from '../tarneeb/config';
import {
  ESTIMATION_PUBLIC_LISTS,
  expectEngineError,
  numberListsIn,
  TARNEEB_PUBLIC_LISTS,
  TRIX_PUBLIC_LISTS,
} from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { resolveTrixRuleConfig } from '../trix/config';

import type { GameDefinition, GameEvent, GameType, GameView, RoundLogEntry } from './game';

/** Short house rules for each game. A new game does not compile until it joins this suite. */
const CONFIGS: Readonly<Record<GameType, unknown>> = {
  ESTIMATION: resolveRuleConfig({ rounds: 2 }),
  TARNEEB: resolveTarneebRuleConfig(),
  TRIX: resolveTrixRuleConfig({ complex: true }),
};

/**
 * The lists of a game's round view that hold seats or counts, not cards. Any list that is not named
 * here is searched for hidden cards, so a new field is checked by default.
 */
const PUBLIC_LISTS: Readonly<Record<GameType, readonly string[]>> = {
  ESTIMATION: ESTIMATION_PUBLIC_LISTS,
  TARNEEB: TARNEEB_PUBLIC_LISTS,
  TRIX: TRIX_PUBLIC_LISTS,
};

const SEATS: readonly Seat[] = [0, 1, 2, 3];
/** Far more steps than any match here needs: past it, the game is stuck. */
const MAX_STEPS = 5_000;

/** One moment of a match: the state, and the events that led to it. */
interface Moment {
  readonly state: unknown;
  readonly events: readonly GameEvent[];
}

/** Plays a whole match through the contract only: bots decide from their own views. */
function playMatch(game: GameDefinition, seed: number): Moment[] {
  const rng = new SeededRng(seed);
  let step = game.start(new Map(Object.entries(CONFIGS)).get(game.type), { rng }, 1);
  const moments: Moment[] = [step];
  while (game.status(step.state) !== 'ENDED') {
    if (moments.length > MAX_STEPS) throw new Error('The match is stuck');
    if (game.status(step.state) === 'BETWEEN_ROUNDS') {
      step = game.dealNext(step.state, { rng });
    } else {
      const seat = game.turn(step.state);
      if (seat === null) throw new Error('Nobody to move in a round');
      const legal = game.legalActions(step.state, seat);
      const level = seat % 2 === 0 ? 'easy' : 'normal';
      const action = game.decideBot(game.viewFor(step.state, seat), legal, level, rng);
      expect(legal).toContainEqual(action);
      const next = game.apply(step.state, seat, action);
      if (next instanceof EngineError) throw next;
      step = next;
    }
    moments.push(step);
  }
  return moments;
}

describe.each(GAME_TYPES.map((type) => [type, gameFor(type)] as const))(
  'game contract: %s',
  (type, game) => {
    let moments: Moment[] = [];
    let log: RoundLogEntry[] = [];

    beforeAll(() => {
      moments = playMatch(game, 2026);
      log = moments.flatMap(({ state, events }) => game.roundLog(state, events));
    });

    const last = (): unknown => moments.at(-1)?.state;
    const viewsOf = (state: unknown): GameView[] => SEATS.map((s) => game.viewFor(state, s));

    it('is registered under its own type', () => {
      expect(game.type).toBe(type);
    });

    it('has a seat to move exactly while a round is on, and only that seat has legal moves', () => {
      for (const { state } of moments) {
        const turn = game.turn(state);
        expect(turn !== null).toBe(game.status(state) === 'IN_ROUND');
        for (const seat of SEATS) {
          expect(game.legalActions(state, seat).length > 0).toBe(seat === turn);
        }
        expect(game.turnTimeoutMs(state)).toBeGreaterThan(0);
      }
    });

    // Engineering Standards §10 — hidden information.
    it('a seat view holds its own hand and never another hand', () => {
      const publicLists = new Map(Object.entries(PUBLIC_LISTS)).get(type) ?? [];
      for (const { state } of moments) {
        const views = viewsOf(state);
        const hands = views.map((view) => view.round.hand);
        // No card is in two hands, so "own hand" is not someone else's.
        expect(new Set(hands.flat()).size).toBe(hands.flat().length);
        views.forEach((view, seat) => {
          expect(view.round.seat).toBe(seat);
          expect(view.status).toBe(game.status(state));
          for (const field of SECRET_FIELDS) {
            expect(view).not.toHaveProperty(field);
            expect(view.round).not.toHaveProperty(field);
          }
          // `history` reveals finished deals to everyone; the live round reveals nothing.
          const listed = numberListsIn(view.round, publicLists).flat();
          hands.forEach((hand: readonly number[], other) => {
            if (other !== seat) expect(listed.filter((n) => hand.includes(n))).toEqual([]);
          });
        });
      }
    });

    it('no view or event holds the deck or salt of a deal before its reveal', () => {
      const reveals = log.filter((entry) => entry.kind === 'reveal');
      expect(reveals.length).toBeGreaterThanOrEqual(2);
      let pending = reveals;
      for (const { state, events } of moments) {
        const revealed = game.roundLog(state, events).filter((e) => e.kind === 'reveal').length;
        pending = pending.slice(revealed);
        const sent = JSON.stringify([viewsOf(state), events]);
        for (const { salt, deckOrder } of pending) {
          expect(sent).not.toContain(salt);
          expect(sent).not.toContain(JSON.stringify(deckOrder));
        }
      }
      expect(pending).toEqual([]);
    });

    it('logs a commitment for every deal, a reveal that matches it, and a score sheet', () => {
      const starts = log.filter((entry) => entry.kind === 'start');
      const reveals = log.filter((entry) => entry.kind === 'reveal');
      expect(reveals).toHaveLength(starts.length);
      reveals.forEach(({ number, deckOrder, salt }, i) => {
        expect(starts.at(i)?.number).toBe(number);
        expect(verifyDeck(deckOrder, salt, starts.at(i)?.commitment ?? '')).toBe(true);
      });
      expect(log.some((entry) => entry.kind === 'score')).toBe(true);
    });

    it('refuses a move it does not know, and one out of turn, without touching the state', () => {
      const state = moments[0]?.state;
      const before = JSON.stringify(state);
      const turn = game.turn(state) ?? 0;
      const other = SEATS.find((seat) => seat !== turn) ?? 0;
      const [legal] = game.legalActions(state, turn);

      expect(game.apply(state, turn, { type: 'ANOTHER_GAMES_MOVE' })).toMatchObject({
        code: 'INVALID_ACTION',
      });
      expect(game.apply(state, other, legal ?? { type: '' })).toMatchObject({
        code: 'NOT_YOUR_TURN',
      });
      expect(JSON.stringify(state)).toBe(before);
    });

    it('refuses to deal while a round is on or after the end', () => {
      const source = { rng: new SeededRng(1) };
      expect(() => game.dealNext(moments[0]?.state, source)).toThrow(EngineError);
      expect(() => game.dealNext(last(), source)).toThrow(EngineError);
    });

    it('survives a snapshot at any moment, as plain JSON', () => {
      moments
        .filter((_, i) => i % 10 === 0 || i === moments.length - 1)
        .forEach(({ state }) => {
          const stored: unknown = JSON.parse(JSON.stringify(game.toSnapshot(state)));
          expect(game.fromSnapshot(stored)).toEqual(state);
        });
      expectEngineError(() => game.fromSnapshot({ version: 0 }), 'INVALID_SNAPSHOT');
    });

    it('has final standings only once it ended: a row per seat, best place first', () => {
      expectEngineError(() => game.finalStandings(moments[0]?.state), 'MATCH_NOT_OVER');
      const { ranking, totals } = game.finalStandings(last());
      expect(ranking.map((row) => row.seat).sort()).toEqual(SEATS);
      const places = ranking.map((row) => row.place);
      expect(places[0]).toBe(1);
      expect(places).toEqual([...places].sort((a, b) => a - b));
      for (const row of ranking) expect(totals).toContain(row.total);
    });
  },
);
