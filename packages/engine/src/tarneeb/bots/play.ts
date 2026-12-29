import {
  isMaster,
  suitIsOut,
  unseenAbove,
  type UnseenCards,
  unseenCards,
} from '../../core/card-counting';
import { type Card, rankOf, type Seat, SEAT_COUNT, type Suit, suitOf } from '../../core/cards';
import { seatAfter } from '../../core/deal';
import { EngineError } from '../../core/errors';
import { trickWinner } from '../../core/trick';

import type { TarneebSeatView } from '../round';

/** A buyer with fewer trumps than this keeps them for ruffing once their top trump can be beaten. */
const MIN_TRUMPS_TO_DRAW = 3;

/** What the bot knows about the hidden cards, all of it from public information and its own hand. */
interface Table {
  readonly trump: Suit;
  readonly unseen: UnseenCards;
  /** Suits each seat has shown to be out of, by not following. */
  readonly voids: ReadonlyMap<Seat, ReadonlySet<Suit>>;
}

/** TARNEEB_RULES §5.2 — whoever did not follow a led suit has none of it left. */
export function shownVoids(view: TarneebSeatView): Map<Seat, Set<Suit>> {
  const voids = new Map<Seat, Set<Suit>>();
  for (const plays of [...view.completedTricks.map((trick) => trick.plays), view.currentTrick]) {
    const [lead] = plays;
    if (lead === undefined) continue;
    const ledSuit = suitOf(lead.card);
    for (const { seat, card } of plays) {
      if (suitOf(card) !== ledSuit) {
        voids.set(seat, (voids.get(seat) ?? new Set<Suit>()).add(ledSuit));
      }
    }
  }
  return voids;
}

/** Whether another seat is known to be out of `suit`: it showed it, or no such card is left. */
function isOutOf(seat: Seat, suit: Suit, { unseen, voids }: Table): boolean {
  return voids.get(seat)?.has(suit) === true || !suitIsOut(suit, unseen);
}

/**
 * Whether `seat`, still to play in a trick that `card` is winning, could beat it as far as anyone can
 * tell. A ruff counts only from a seat known to be out of the led suit: nobody can rule out the rest.
 */
function couldBeat(seat: Seat, card: Card, ledSuit: Suit, table: Table): boolean {
  const beatenInSuit = !isMaster(card, table.unseen);
  if (!isOutOf(seat, ledSuit, table)) return suitOf(card) === ledSuit && beatenInSuit;
  if (isOutOf(seat, table.trump, table)) return false;
  return suitOf(card) !== table.trump || beatenInSuit;
}

/** The first card; `cards` is never empty here, and this keeps the types honest without a cast. */
function first(cards: readonly Card[]): Card {
  const [card] = cards;
  if (card === undefined) throw new EngineError('INVALID_BOT_INPUT', 'No card to choose from');
  return card;
}

/** Of `winners` (lowest first), the cheapest that is as hard to beat as the best of them. */
function cheapestOfBest(winners: readonly Card[], unseen: UnseenCards): Card {
  const best = winners.at(-1) ?? first(winners);
  const above = unseenAbove(best, unseen);
  const equal = winners.filter(
    (card) => suitOf(card) === suitOf(best) && unseenAbove(card, unseen) === above,
  );
  return first(equal);
}

/** §5.1 — a card to lead. `lowestFirst` is the whole hand. */
function chooseLead(view: TarneebSeatView, lowestFirst: readonly Card[], table: Table): Card {
  const { trump, unseen } = table;
  const opponents = [seatAfter(view.seat, 1), seatAfter(view.seat, 3)];
  const trumps = lowestFirst.filter((card) => suitOf(card) === trump);
  const sideCards = lowestFirst.filter((card) => suitOf(card) !== trump);
  const opponentsHaveTrumps = opponents.some((seat) => !isOutOf(seat, trump, table));

  // The Buyer draws the opponents' trumps first, so that they cannot ruff the side winners later.
  const topTrump = trumps.at(-1);
  if (view.buyer === view.seat && opponentsHaveTrumps && topTrump !== undefined) {
    const above = unseenAbove(topTrump, unseen);
    if (above === 0) return topTrump;
    // One higher trump: force it out. More than one: a low trump, for the partner to win.
    if (trumps.length >= MIN_TRUMPS_TO_DRAW) return above === 1 ? topTrump : first(trumps);
  }
  // A side card nobody can beat, unless an opponent is known to ruff it.
  const sureWinner = sideCards
    .filter((card) => opponents.every((seat) => !couldBeat(seat, card, suitOf(card), table)))
    .at(-1);
  if (sureWinner !== undefined) return sureWinner;
  // The last card of a side suit: the next time it is led, we can trump it.
  if (trumps.length > 0) {
    const singleton = sideCards.find(
      (card) => sideCards.filter((other) => suitOf(other) === suitOf(card)).length === 1,
    );
    if (singleton !== undefined) return singleton;
  }
  return first(lowestFirst);
}

/** §5.2–§5.4 — a card on a trick someone else led. `lowestFirst` is every card that may be played. */
function chooseFollow(view: TarneebSeatView, lowestFirst: readonly Card[], table: Table): Card {
  const { trump, unseen } = table;
  const trick = view.currentTrick;
  const lowest = first(lowestFirst);
  const partner = seatAfter(view.seat, 2);
  const winningSeat = trickWinner(trick, trump);
  const winningCard = trick.find(({ seat }) => seat === winningSeat)?.card ?? lowest;
  const ledSuit = suitOf(trick[0]?.card ?? lowest);
  const later = Array.from({ length: SEAT_COUNT - 1 - trick.length }, (_, i) =>
    seatAfter(view.seat, i + 1),
  );
  const staysWinning = (card: Card): boolean =>
    later.every((seat) => seat === partner || !couldBeat(seat, card, ledSuit, table));

  // §8 — never beat a trick our partner is already sure to win.
  if (winningSeat === partner && staysWinning(winningCard)) return lowest;
  const winners = lowestFirst.filter(
    (card) => trickWinner([...trick, { seat: view.seat, card }], trump) === view.seat,
  );
  if (winners.length === 0) return lowest;
  // Win as cheaply as possible: also the ruff when we are out of the led suit.
  const cheapestSure = winners.find(staysWinning);
  if (cheapestSure !== undefined) return cheapestSure;
  // Nothing is sure. Before our partner has played, following low leaves the trick to them.
  if (later.includes(partner) && suitOf(lowest) === ledSuit) return lowest;
  const best = cheapestOfBest(winners, unseen);
  // Beating our partner with a card that is no harder to beat than theirs only wastes it.
  const noBetter =
    winningSeat === partner &&
    suitOf(best) === suitOf(winningCard) &&
    unseenAbove(best, unseen) === unseenAbove(winningCard, unseen);
  return noBetter ? lowest : best;
}

/**
 * TARNEEB_RULES §5, §8 — which of `cards` (the legal ones) to play. Every trick is worth taking for
 * the team, whichever side bought (§6), so the bot always tries to win tricks, as cheaply as it can,
 * and leaves alone the ones its partner is winning. It counts the cards played and remembers who
 * could not follow; it never sees its partner's hand.
 */
export function chooseTarneebCard(
  view: TarneebSeatView,
  cards: readonly Card[],
  trump: Suit,
): Card {
  const table: Table = { trump, unseen: unseenCards(view), voids: shownVoids(view) };
  // Lowest first, trumps after every side card: trumps are worth keeping.
  const cost = (card: Card): number => rankOf(card) + (suitOf(card) === trump ? 100 : 0);
  const lowestFirst = [...cards].sort((a, b) => cost(a) - cost(b) || a - b);
  return view.currentTrick.length === 0
    ? chooseLead(view, lowestFirst, table)
    : chooseFollow(view, lowestFirst, table);
}
