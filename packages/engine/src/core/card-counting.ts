import {
  type Card,
  cardOf,
  DECK_SIZE,
  type Hand,
  MAX_RANK,
  MIN_RANK,
  type Rank,
  rankOf,
  type Suit,
  suitOf,
} from './cards';

import type { CompletedTrick, TrickPlay } from './trick';

/** What a player can count cards from: their own hand and the cards everyone has seen. */
export interface CountableView {
  readonly hand: Hand;
  readonly currentTrick: readonly TrickPlay[];
  readonly completedTricks: readonly CompletedTrick[];
}

/** One flag per card id: 1 when nobody has played the card and it is not in the viewer's hand. */
export type UnseenCards = Uint8Array;

/** Every card still hidden from the viewer, counted from public information and their own hand. */
export function unseenCards(view: CountableView): UnseenCards {
  const unseen = new Uint8Array(DECK_SIZE).fill(1);
  for (const card of view.hand) unseen.fill(0, card, card + 1);
  for (const trick of view.completedTricks) {
    for (const play of trick.plays) unseen.fill(0, play.card, play.card + 1);
  }
  for (const play of view.currentTrick) unseen.fill(0, play.card, play.card + 1);
  return unseen;
}

/** How many unseen cards of the same suit are higher than `card`. */
export function unseenAbove(card: Card, unseen: UnseenCards): number {
  const suit = suitOf(card);
  let count = 0;
  for (let rank = rankOf(card) + 1; rank <= MAX_RANK; rank++) {
    count += unseen.at(cardOf(suit, rank as Rank)) ?? 0;
  }
  return count;
}

/** No unseen card of the same suit is higher. */
export function isMaster(card: Card, unseen: UnseenCards): boolean {
  return unseenAbove(card, unseen) === 0;
}

/** Whether any card of `suit` is still unseen: another seat holds it. */
export function suitIsOut(suit: Suit, unseen: UnseenCards): boolean {
  const lowest = cardOf(suit, MIN_RANK);
  return unseen.at(lowest) === 1 || unseenAbove(lowest, unseen) > 0;
}
