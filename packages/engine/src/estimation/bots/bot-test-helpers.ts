import { type Card, cardOf, createDeck, type Rank, type Seat, type Suit } from '../../core/cards';
import { type Hands } from '../../core/deal';
import { playableCards, type TrickPlay } from '../../core/trick';
import { DEFAULT_RULE_CONFIG, type RuleConfig } from '../config';
import {
  createRound,
  type RoundState,
  type SeatStatus,
  type SeatView,
  type RoundAction,
} from '../round';

/** Short card notation for tests: `c('spades', 14)` is the ace of spades. */
export const c = (suit: Suit, rank: number): Card => cardOf(suit, rank as Rank);

/** A full deal where `seat` holds `hand` and the other 39 cards go round the other seats. */
export function dealWith(seat: Seat, hand: readonly Card[]): Hands {
  const rest = createDeck().filter((card) => !hand.includes(card));
  const hands: Card[][] = [[], [], [], []];
  hands.splice(seat, 1, [...hand]);
  let next = 0;
  for (const [index, target] of hands.entries()) {
    if (index === seat) continue;
    target.push(...rest.slice(next, next + 13));
    next += 13;
  }
  return hands as unknown as Hands;
}

/** A fresh round (call phase) where `seat` holds `hand` and moves first (dealer is the seat before). */
export function roundFor(
  seat: Seat,
  hand: readonly Card[],
  config: RuleConfig = DEFAULT_RULE_CONFIG,
): RoundState {
  return createRound(((seat + 3) % 4) as Seat, dealWith(seat, hand), config);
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
