import { cardOf, type Card, createDeck, type Seat } from '../core/cards';
import { deal } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { scriptTricks } from '../test-utils';
import { skipDashQuestion } from './bots/bot-test-helpers';
import { DEFAULT_RULE_CONFIG } from './config';
import {
  apply,
  type ApplyResult,
  createRound,
  legalActions,
  type RoundAction,
  type RoundState,
} from './round';

const c = cardOf;
const PLAY = (card: Card): RoundAction => ({ type: 'PLAY_CARD', card });

function ok(outcome: ApplyResult | EngineError): ApplyResult {
  if (outcome instanceof EngineError) throw new Error(`${outcome.code}: ${outcome.message}`);
  return outcome;
}

function expectError(outcome: ApplyResult | EngineError, code: EngineErrorCode): void {
  expect(outcome).toBeInstanceOf(EngineError);
  expect((outcome as EngineError).code).toBe(code);
}

/** Dealer 0, canonical deck: seat 1 calls 4♠, everyone passes, estimates 3 / 3 / 2 → seat 1 leads. */
function playingRound(): RoundState {
  let state = skipDashQuestion(createRound(0, deal(createDeck(), 0), DEFAULT_RULE_CONFIG));
  const moves: [Seat, RoundAction][] = [
    [1, { type: 'CALL', tricks: 4, trump: 'spades' }],
    [2, { type: 'PASS' }],
    [3, { type: 'PASS' }],
    [0, { type: 'PASS' }],
    [2, { type: 'ESTIMATE', tricks: 3 }],
    [3, { type: 'ESTIMATE', tricks: 3 }],
    [0, { type: 'ESTIMATE', tricks: 2 }],
  ];
  for (const [seat, action] of moves) state = ok(apply(state, seat, action)).state;
  return state;
}

describe('GAME_RULES §5 — PLAY_CARD', () => {
  it('lets the Caller lead, then goes clockwise', () => {
    const start = playingRound();
    expect(start.turn).toBe(1);
    const lead = start.hands[1][0] ?? -1;
    const { state, events } = ok(apply(start, 1, PLAY(lead)));
    expect(events).toEqual([
      { type: 'CARD_PLAYED', seat: 1, card: lead },
      { type: 'TURN', seat: 2 },
    ]);
    expect(state.currentTrick).toEqual([{ seat: 1, card: lead }]);
    expect(state.hands[1]).not.toContain(lead);
    expect(state.handSizes).toEqual([13, 12, 13, 13]);
  });

  it('rejects playing out of turn, a card not in hand, and not following suit', () => {
    const start = playingRound();
    expectError(apply(start, 2, PLAY(start.hands[2][0] ?? -1)), 'NOT_YOUR_TURN');
    expectError(apply(start, 1, PLAY(start.hands[2][0] ?? -1)), 'CARD_NOT_IN_HAND');
    // Canonical deal from dealer 0: seat 1 holds ids 0, 4, 8 … (every suit), seat 2 holds 1, 5, 9 ….
    const led = ok(apply(start, 1, PLAY(c('clubs', 2)))).state;
    expectError(apply(led, 2, PLAY(c('diamonds', 2))), 'MUST_FOLLOW_SUIT');
    expect(legalActions(led, 2).every((a) => a.type === 'PLAY_CARD' && a.card < 13)).toBe(true);
    expect(ok(apply(led, 2, PLAY(c('clubs', 3)))).state.turn).toBe(3);
  });

  it('rejects bad card payloads and other actions while playing', () => {
    const start = playingRound();
    expectError(apply(start, 1, PLAY(52)), 'INVALID_ACTION');
    expectError(apply(start, 1, { type: 'PLAY_CARD' } as unknown as RoundAction), 'INVALID_ACTION');
    expectError(apply(start, 1, { type: 'PASS' }), 'WRONG_PHASE');
    expectError(apply(start, 1, { type: 'ESTIMATE', tricks: 1 }), 'WRONG_PHASE');
  });

  it('rejects playing a card before play starts', () => {
    const calling = skipDashQuestion(createRound(0, deal(createDeck(), 0)));
    expectError(apply(calling, 1, PLAY(0)), 'WRONG_PHASE');
  });

  it('gives the trick to its winner, who leads the next one; ends after 13 tricks', () => {
    const script = scriptTricks([4, 3, 3, 3], 1, 'hearts');
    let state = skipDashQuestion(createRound(0, script.hands));
    for (const [seat, action] of [
      [1, { type: 'CALL', tricks: 4, trump: 'hearts' }],
      [2, { type: 'PASS' }],
      [3, { type: 'PASS' }],
      [0, { type: 'PASS' }],
      [2, { type: 'ESTIMATE', tricks: 3 }],
      [3, { type: 'ESTIMATE', tricks: 3 }],
      [0, { type: 'ESTIMATE', tricks: 2 }],
    ] as [Seat, RoundAction][]) {
      state = ok(apply(state, seat, action)).state;
    }
    const allEvents = [];
    for (const [seat, card] of script.plays) {
      const outcome = ok(apply(state, seat, PLAY(card)));
      allEvents.push(...outcome.events);
      state = outcome.state;
    }
    const won = allEvents.filter((e) => e.type === 'TRICK_WON');
    expect(won).toHaveLength(13);
    expect(won.map((e) => e.trick)).toEqual(Array.from({ length: 13 }, (_, i) => i + 1));
    // §5.1 — every trick after the first is led by the previous trick's winner.
    state.completedTricks.forEach((trick, i) => {
      const leader = i === 0 ? 1 : state.completedTricks[i - 1]?.winner;
      expect(trick.plays[0]?.seat).toBe(leader);
    });
    expect(allEvents.slice(-2)).toEqual([
      { type: 'ROUND_ENDED', tricksWon: [4, 3, 3, 3] },
      { type: 'PHASE_CHANGED', phase: 'ENDED' },
    ]);
    expect(state).toMatchObject({ phase: 'ENDED', turn: null, tricksWon: [4, 3, 3, 3] });
    expect(state.handSizes).toEqual([0, 0, 0, 0]);
    expect(legalActions(state, 0)).toEqual([]);
    expectError(apply(state, 0, PLAY(0)), 'WRONG_PHASE');
  });
});
