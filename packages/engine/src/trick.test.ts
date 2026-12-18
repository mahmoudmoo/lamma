import { cardOf, type Card, createDeck, type Seat, type Trump } from './cards';
import { DEFAULT_RULE_CONFIG } from './config';
import { deal } from './deal';
import { EngineError, type EngineErrorCode } from './errors';
import {
  apply,
  type ApplyResult,
  createRound,
  legalActions,
  type RoundAction,
  type RoundState,
} from './round';
import { expectEngineError, scriptTricks } from './test-utils';
import { playableCards, type TrickPlay, trickWinner } from './trick';

const c = cardOf;
const plays = (...cards: Card[]): TrickPlay[] =>
  cards.map((card, i) => ({ seat: ((2 + i) % 4) as Seat, card }));
const PLAY = (card: Card): RoundAction => ({ type: 'PLAY_CARD', card });

function ok(outcome: ApplyResult | EngineError): ApplyResult {
  if (outcome instanceof EngineError) throw new Error(`${outcome.code}: ${outcome.message}`);
  return outcome;
}

function expectError(outcome: ApplyResult | EngineError, code: EngineErrorCode): void {
  expect(outcome).toBeInstanceOf(EngineError);
  expect((outcome as EngineError).code).toBe(code);
}

describe('GAME_RULES §5.3 — trick winner matrix', () => {
  // Seats in `plays` are 2, 3, 0, 1 (seat 2 leads).
  it.each<[string, TrickPlay[], Trump, Seat]>([
    [
      'highest of the led suit, no trump played',
      plays(c('hearts', 9), c('hearts', 12), c('hearts', 2), c('hearts', 10)),
      'spades',
      3,
    ],
    [
      'an off-suit (non-trump) ace never wins',
      plays(c('hearts', 3), c('clubs', 14), c('diamonds', 14), c('hearts', 4)),
      'spades',
      1,
    ],
    [
      'any trump beats the led suit',
      plays(c('hearts', 14), c('hearts', 13), c('spades', 2), c('hearts', 12)),
      'spades',
      0,
    ],
    [
      'the highest of several trumps wins',
      plays(c('hearts', 14), c('spades', 5), c('spades', 11), c('spades', 3)),
      'spades',
      0,
    ],
    [
      'a trump lead is won by the highest trump',
      plays(c('diamonds', 4), c('diamonds', 14), c('clubs', 14), c('diamonds', 9)),
      'diamonds',
      3,
    ],
    [
      'Sans: the highest of the led suit, whatever else is played',
      plays(c('clubs', 5), c('spades', 14), c('clubs', 13), c('hearts', 14)),
      'sans',
      0,
    ],
    [
      'Sans: the leader keeps it when nobody follows',
      plays(c('clubs', 2), c('spades', 14), c('diamonds', 14), c('hearts', 14)),
      'sans',
      2,
    ],
  ])('%s', (_, trick, trump, winner) => {
    expect(trickWinner(trick, trump)).toBe(winner);
  });

  it('reports who is winning a partial trick', () => {
    expect(trickWinner(plays(c('hearts', 9)), 'clubs')).toBe(2);
    expect(trickWinner(plays(c('hearts', 9), c('clubs', 2)), 'clubs')).toBe(3);
  });

  it('rejects an empty or oversized trick', () => {
    expectEngineError(() => trickWinner([], 'sans'), 'INVALID_ACTION');
    const five = [...plays(1, 2, 3, 4), { seat: 2 as Seat, card: 5 }];
    expectEngineError(() => trickWinner(five, 'sans'), 'INVALID_ACTION');
  });
});

describe('GAME_RULES §5.2 — follow suit', () => {
  const hand = [c('hearts', 5), c('hearts', 14), c('spades', 3), c('clubs', 9)];

  it('allows any card when leading', () => {
    expect(playableCards(hand, [])).toEqual(hand);
  });

  it('only allows the led suit when the seat has it', () => {
    expect(playableCards(hand, plays(c('hearts', 2)))).toEqual([c('hearts', 5), c('hearts', 14)]);
  });

  it('allows any card when the seat is void in the led suit', () => {
    expect(playableCards(hand, plays(c('diamonds', 2)))).toEqual(hand);
  });
});

/** Dealer 0, canonical deck: seat 1 calls 4♠, everyone passes, estimates 3 / 3 / 2 → seat 1 leads. */
function playingRound(): RoundState {
  let state = createRound(0, deal(createDeck(), 0), DEFAULT_RULE_CONFIG);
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
    const calling = createRound(0, deal(createDeck(), 0));
    expectError(apply(calling, 1, PLAY(0)), 'WRONG_PHASE');
  });

  it('gives the trick to its winner, who leads the next one; ends after 13 tricks', () => {
    const script = scriptTricks([4, 3, 3, 3], 1, 'hearts');
    let state = createRound(0, script.hands);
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
