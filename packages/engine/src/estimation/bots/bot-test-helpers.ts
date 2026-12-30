import { type Card, type Seat, type Suit } from '../../core/cards';
import { playableCards, type TrickPlay } from '../../core/trick';
import { dealWith } from '../../test-utils';
import { DEFAULT_RULE_CONFIG, type RuleConfig } from '../config';
import {
  apply,
  createRound,
  type RoundState,
  type SeatStatus,
  type SeatView,
  type RoundAction,
} from '../round';

/**
 * Answers the Dash Call question (GAME_RULES §3.3) for every seat: `dashers` say yes, the rest no.
 * Returns the round in the call phase (or as it was, when the room asks no such question).
 */
export function skipDashQuestion(state: RoundState, dashers: readonly Seat[] = []): RoundState {
  let current = state;
  while (current.phase === 'DASH_CALLING' && current.turn !== null) {
    const seat = current.turn;
    const outcome = apply(current, seat, {
      type: dashers.includes(seat) ? 'DASH_CALL' : 'NO_DASH_CALL',
    });
    if (!('state' in outcome)) throw new Error(`${outcome.code} at seat ${seat}`);
    current = outcome.state;
  }
  return current;
}

/** A fresh round at the Dash Call question where `seat` holds `hand` and answers first. */
export function askedRoundFor(
  seat: Seat,
  hand: readonly Card[],
  config: RuleConfig = DEFAULT_RULE_CONFIG,
): RoundState {
  return createRound(((seat + 3) % 4) as Seat, dealWith(seat, hand), config);
}

/** A round in the call phase (nobody Dash Called) where `seat` holds `hand` and moves first. */
export function roundFor(
  seat: Seat,
  hand: readonly Card[],
  config: RuleConfig = DEFAULT_RULE_CONFIG,
): RoundState {
  return skipDashQuestion(askedRoundFor(seat, hand, config));
}

const status = (patch: Partial<SeatStatus> = {}): SeatStatus => ({
  hasActed: true,
  passed: false,
  dashCall: false,
  lastCall: null,
  estimate: 3,
  ...patch,
});

export interface PlayPosition {
  readonly hand: readonly Card[];
  readonly trick?: readonly TrickPlay[];
  readonly estimate?: number;
  readonly tricksWon?: number;
  readonly dashCall?: boolean;
  readonly trump?: Suit | 'sans';
  readonly played?: readonly Card[];
}

/**
 * A hand-crafted trick-play position for seat 0 (a seat view, as the server would send it) and its
 * legal moves. `played` lists cards already gone in earlier tricks (public).
 */
export function playPosition(position: PlayPosition): { view: SeatView; legal: RoundAction[] } {
  const trick = position.trick ?? [];
  const played = position.played ?? [];
  const completedTricks = [];
  for (let i = 0; i + 4 <= played.length; i += 4) {
    completedTricks.push({
      plays: played.slice(i, i + 4).map((card, k) => ({ seat: k as Seat, card })),
      winner: 1 as Seat,
    });
  }
  const view: SeatView = {
    seat: 0,
    hand: position.hand,
    config: DEFAULT_RULE_CONFIG,
    dealer: 3,
    phase: 'PLAYING',
    turn: 0,
    seats: [
      status({
        estimate: position.dashCall ? 0 : (position.estimate ?? 3),
        dashCall: position.dashCall ?? false,
      }),
      status(),
      status(),
      status(),
    ],
    highestCall: { seat: 1, tricks: 5, trump: position.trump ?? 'spades' },
    caller: 1,
    contract: { tricks: 5, trump: position.trump ?? 'spades' },
    estimationOrder: [2, 3, 0],
    totalEstimate: 14,
    balance: 'over',
    handSizes: [position.hand.length, 13, 13, 13],
    currentTrick: trick,
    completedTricks,
    tricksWon: [position.tricksWon ?? 0, 0, 0, 0],
  };
  const legal = playableCards(position.hand, trick).map((card): RoundAction => ({
    type: 'PLAY_CARD',
    card,
  }));
  return { view, legal };
}
