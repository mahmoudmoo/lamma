import {
  EngineError,
  fairDeal,
  verifyDeck,
  type DealSource,
  type DeckReveal,
  type GameAction,
  type GameDefinition,
  type GameEvent,
  type GameType,
  type GameView,
  type MatchStatus,
  type RoundLogEntry,
  type Seat,
} from '@lamma/engine';
import { SeededRng } from '@lamma/engine/testing';
import type { MatchEventPayload, MatchViewPayload } from '@lamma/shared';

import { MatchRuntime, type SeatPlayer } from './match-runtime';

import type { RoundWrite } from './match.repository';

/**
 * A game that shares nothing with Estimation but the deck: no calls, no tricks, no trump, and
 * partners score together. In a round each seat gives away one card, seat 3 first and going down;
 * a team scores the ids of its cards. The match ends when a team reaches the target.
 */
interface SwapState {
  readonly target: number;
  readonly deals: number;
  readonly status: MatchStatus;
  readonly turn: Seat | null;
  readonly hands: readonly (readonly number[])[];
  readonly secret: DeckReveal;
  readonly teams: readonly [number, number];
}
interface SwapAction extends GameAction {
  readonly card?: number;
}
interface SwapEvent extends GameEvent {
  readonly seat?: Seat;
  readonly teams?: readonly [number, number];
}
interface SwapView extends GameView {
  readonly teams: readonly [number, number];
}

const TURN_MS = 7_000;

function dealt(state: Omit<SwapState, 'hands' | 'secret' | 'turn' | 'status'>, source: DealSource) {
  const { hands, reveal } = fairDeal(0, source);
  return {
    state: { ...state, status: 'IN_ROUND', turn: 3, hands, secret: reveal } satisfies SwapState,
    events: [{ type: 'CARDS_OUT' }],
  };
}

const swapGame: GameDefinition<{ target: number }, SwapState, SwapAction, SwapEvent, SwapView> = {
  type: 'SWAP' as GameType,
  start: ({ target }, source) => dealt({ target, deals: 1, teams: [0, 0] }, source),
  dealNext: (state, source) => dealt({ ...state, deals: state.deals + 1 }, source),
  apply: (state, seat, { type, card }) => {
    if (state.turn !== seat) return new EngineError('NOT_YOUR_TURN', 'Wait');
    const hand = state.hands.at(seat) ?? [];
    if (type !== 'GIVE' || card === undefined || !hand.includes(card)) {
      return new EngineError('INVALID_ACTION', 'Give a card you hold');
    }
    const hands = state.hands.map((cards, s) =>
      s === seat ? cards.filter((c) => c !== card) : cards,
    );
    const [even, odd] = state.teams;
    const teams = seat % 2 === 0 ? ([even + card, odd] as const) : ([even, odd + card] as const);
    const events: SwapEvent[] = [{ type: 'GIVEN', seat }];
    if (seat > 0) return { state: { ...state, hands, teams, turn: (seat - 1) as Seat }, events };
    const status = Math.max(...teams) >= state.target ? 'ENDED' : 'BETWEEN_ROUNDS';
    events.push({ type: 'TEAMS_SCORED', teams });
    return { state: { ...state, hands, teams, turn: null, status }, events };
  },
  legalActions: (state, seat) =>
    state.turn === seat ? (state.hands.at(seat) ?? []).map((card) => ({ type: 'GIVE', card })) : [],
  viewFor: (state, seat) => ({
    status: state.status,
    roundNumber: state.deals,
    commitment: state.secret.commitment,
    teams: state.teams,
    round: { seat, turn: state.turn, hand: state.hands.at(seat) ?? [] },
  }),
  status: (state) => state.status,
  turn: (state) => state.turn,
  turnTimeoutMs: () => TURN_MS,
  // Gives its highest card, read from its own view.
  decideBot: (view) => ({ type: 'GIVE', card: Math.max(...view.round.hand) }),
  toSnapshot: (state) => ({ swap: state }),
  fromSnapshot: (snapshot) => (snapshot as { swap: SwapState }).swap,
  finalStandings: ({ teams }) => {
    const [even, odd] = teams;
    const row = (seat: Seat, mine: number, theirs: number) => ({
      seat,
      total: mine,
      place: mine >= theirs ? 1 : 3,
    });
    const rows = [row(0, even, odd), row(2, even, odd), row(1, odd, even), row(3, odd, even)];
    return { totals: teams, ranking: rows.sort((a, b) => a.place - b.place) };
  },
  roundLog: (state, events) =>
    events.flatMap((event): RoundLogEntry[] => {
      const number = state.deals;
      const { commitment, deckOrder, salt } = state.secret;
      if (event.type === 'CARDS_OUT') return [{ kind: 'start', number, dealer: 0, commitment }];
      if (event.type !== 'TEAMS_SCORED') return [];
      return [
        { kind: 'reveal', number, deckOrder, salt },
        { kind: 'score', number, scores: event.teams },
      ];
    }),
};

const MATCH = '11111111-1111-4111-8111-111111111111';
const ALI = 'ali';

function setup(players: (string | null)[], target = 1) {
  const randomness: DealSource = { rng: new SeededRng(7) };
  const first = swapGame.start({ target }, randomness, 0);
  const seats: SeatPlayer[] = players.map((userId, seat) => ({
    seat: seat as Seat,
    userId,
    difficulty: 'normal',
  }));
  const persist = jest.fn<Promise<number>, [string, unknown, number, readonly RoundWrite[]]>(
    (_match, _state, version) => Promise.resolve(version + 1),
  );
  const finish = jest.fn().mockResolvedValue(undefined);
  const events: MatchEventPayload[] = [];
  const views: MatchViewPayload[] = [];
  const onEnded = jest.fn();
  const runtime = new MatchRuntime(MATCH, 'room-1', swapGame, seats, first.state, 0, {
    repository: { persist, finish },
    outbox: { view: (_m, _u, view) => views.push(view), event: (_m, event) => events.push(event) },
    timing: { botDelayMinMs: 600, botDelayMaxMs: 1200, betweenRoundsMs: 4000 },
    randomness,
    logger: { warn: jest.fn(), error: jest.fn() },
    onEnded,
    onConflict: jest.fn(),
  });
  return { runtime, first, persist, finish, events, views, onEnded };
}

describe('MatchRuntime with a game that is not Estimation', () => {
  beforeEach(() => {
    jest.useFakeTimers();
  });

  afterEach(() => {
    jest.useRealTimers();
  });

  it('runs a whole match by its rules: turn order, team scores, end, log and snapshots', async () => {
    const { runtime, first, persist, finish, events, onEnded } = setup(
      [null, null, null, null],
      200,
    );
    runtime.start(first.events);
    for (let i = 0; i < 50 && onEnded.mock.calls.length === 0; i += 1) {
      await jest.advanceTimersByTimeAsync(4000);
    }

    expect(onEnded).toHaveBeenCalledWith(runtime);
    const given = events.map((e) => e.event).filter((e) => e.type === 'GIVEN');
    expect(given.slice(0, 5).map((e) => e.seat)).toEqual([3, 2, 1, 0, 3]);

    // Every step saved the game's own snapshot; the last one has the standings it ended with.
    const saved = persist.mock.calls.at(-1)?.[1];
    const last = swapGame.fromSnapshot(saved);
    expect(last.status).toBe('ENDED');
    expect(finish).toHaveBeenCalledTimes(1);
    expect(finish).toHaveBeenCalledWith(MATCH, swapGame.finalStandings(last));
    expect(swapGame.finalStandings(last).totals).toHaveLength(2);

    // The round log holds what this game has (no call, estimates or tricks), and its deals verify.
    const writes = persist.mock.calls.flatMap((call) => call[3]);
    const scores = writes.filter((w) => w.kind === 'score');
    expect(scores).toHaveLength(last.deals);
    for (const score of scores) expect(Object.keys(score)).toEqual(['kind', 'number', 'scores']);
    for (const start of writes.filter((w) => w.kind === 'start')) {
      const reveal = writes.find((w) => w.kind === 'reveal' && w.number === start.number);
      expect(reveal).toBeDefined();
      if (reveal?.kind === 'reveal') {
        expect(verifyDeck(reveal.deckOrder, reveal.salt, start.commitment)).toBe(true);
      }
    }
  });

  it('gives a player its view, legal moves and clock, and its refusals', async () => {
    const { runtime, first, persist, views } = setup([null, null, null, ALI]);
    runtime.start(first.events);
    const hand = views[0]?.view.round.hand ?? [];
    expect(hand).toHaveLength(13);
    expect(views[0]).toMatchObject({ gameType: 'SWAP', seat: 3, view: { teams: [0, 0] } });
    expect(views[0]?.legal).toHaveLength(13);
    expect(views[0]?.deadline).toBe(new Date(Date.now() + TURN_MS).toISOString());

    // An Estimation move means nothing here: the game refuses it, not the runtime.
    await expect(runtime.act(ALI, { type: 'PASS' }, 1)).resolves.toMatchObject({
      code: 'ILLEGAL_ACTION',
      reason: 'INVALID_ACTION',
    });
    expect(persist).not.toHaveBeenCalled();
    const give = { type: 'GIVE', card: hand[0] };
    await expect(runtime.act(ALI, give, 2)).resolves.toBeNull();
    expect(persist).toHaveBeenCalledTimes(1);
  });

  it("plays for a player when the game's own turn timer runs out", async () => {
    const { runtime, first, events } = setup([null, null, null, ALI]);
    runtime.start(first.events);
    await jest.advanceTimersByTimeAsync(TURN_MS - 1);
    expect(events.map((e) => e.event.type)).toEqual(['CARDS_OUT']);
    await jest.advanceTimersByTimeAsync(1);
    expect(events.map((e) => e.event.type)).toEqual(['CARDS_OUT', 'AUTO_PLAYED', 'GIVEN']);
  });

  it('picks a match up from its own snapshot', () => {
    const { runtime, views, first } = setup([null, null, null, ALI]);
    expect(swapGame.fromSnapshot(swapGame.toSnapshot(first.state))).toEqual(first.state);
    runtime.resume();
    expect(views).toHaveLength(1);
  });
});
