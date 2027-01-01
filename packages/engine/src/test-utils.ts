import {
  cardOf,
  type Card,
  createDeck,
  type Rank,
  type Seat,
  type Suit,
  SUITS,
  type Trump,
} from './core/cards';
import { seatAfter, type Hands } from './core/deal';
import { EngineError, type EngineErrorCode } from './core/errors';
import { type PerSeat, seatValue } from './core/seats';

/** Asserts that `fn` throws an {@link EngineError} with the given code (test helper). */
export function expectEngineError(fn: () => unknown, code: EngineErrorCode): void {
  let error: unknown;
  try {
    fn();
  } catch (caught) {
    error = caught;
  }
  expect(error).toBeInstanceOf(EngineError);
  expect((error as EngineError).code).toBe(code);
}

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

/** The number lists of Estimation's round view that are seats or counts, never cards. */
export const ESTIMATION_PUBLIC_LISTS = ['estimationOrder', 'handSizes', 'tricksWon'] as const;

/** The number lists of Tarneeb's round view that are counts, never cards. */
export const TARNEEB_PUBLIC_LISTS = ['handSizes', 'teamTricks'] as const;

/** The number lists of Trix's round view that are seats or counts, never cards. */
export const TRIX_PUBLIC_LISTS = ['answered', 'finished', 'handSizes', 'tricksWon'] as const;

/**
 * The numbers of every list reachable from a round view, to search it for hidden cards (Engineering
 * Standards §10). `publicLists` names the view's own fields that are known to hold seats or counts:
 * card ids are small numbers, so seats `[1, 3]` would look like two hidden cards. Everything else is
 * returned, a field of the same name deeper in the view included.
 */
export function numberListsIn(view: object, publicLists: readonly string[]): number[][] {
  const search = (value: unknown): number[][] => {
    if (typeof value !== 'object' || value === null) return [];
    const nested = Object.values(value).flatMap(search);
    if (!Array.isArray(value)) return nested;
    return [value.filter((item): item is number => typeof item === 'number'), ...nested];
  };
  return Object.entries(view)
    .filter(([field]) => !publicLists.includes(field))
    .flatMap(([, value]) => search(value));
}

/** A scripted deal: the four hands and the 52 legal plays, in order, that give `tricks`. */
export interface TrickScript {
  readonly hands: Hands;
  readonly plays: readonly (readonly [Seat, Card])[];
}

/**
 * Builds hands and a legal play sequence in which each seat takes exactly `tricks[seat]` tricks
 * (GAME_RULES §5), with `leader` leading the first trick.
 *
 * Construction: tricks 1–12 are "everyone follows suit" tricks — trick k uses suit k mod 4 and a block
 * of four consecutive ranks (3–6, 7–10, 11–A); its winner holds the highest. That uses ranks 3–A of
 * every suit (12 tricks × 4 cards). The four 2s are left over for trick 13: the seat that wins it
 * leads the 2 of the trump suit (any 2 in Sans) while everyone else, now void in that suit, discards
 * another suit's 2 — so the leader takes it either way.
 */
export function scriptTricks(tricks: PerSeat<number>, leader: Seat, trump: Trump): TrickScript {
  const seats: Seat[] = [0, 1, 2, 3];
  const count = (seat: Seat): number => seatValue(tricks, seat);
  if (tricks.reduce((sum, n) => sum + n, 0) !== 13) throw new Error('Tricks must add up to 13');
  // The 13th trick goes to the seat with the most tricks; it also wins one of the first 12.
  const last = seats.reduce<Seat>((best, s) => (count(s) > count(best) ? s : best), 0);
  if (count(last) < 2) throw new Error('Some seat must take at least 2 tricks');
  // Trick 12 must go to `last` too, so it leads (and takes) trick 13.
  const winners: Seat[] = [...seats.filter((s) => s !== last), last].flatMap((s) =>
    Array.from({ length: s === last ? count(s) - 1 : count(s) }, () => s),
  );

  const hands = new Map<Seat, Card[]>(seats.map((s) => [s, []]));
  const give = (seat: Seat, card: Card): void => {
    hands.get(seat)?.push(card);
  };
  /** Per trick 1–12: the card each seat plays. */
  const fullTricks: Map<Seat, Card>[] = winners.map((winner, k) => {
    const suit = SUITS.at(k % 4) ?? 'clubs';
    const low = 3 + 4 * Math.floor(k / 4);
    // The winner gets the highest rank; the others the rest, clockwise from the winner.
    const ranks = [low + 3, low, low + 1, low + 2] as Rank[];
    const cards = new Map<Seat, Card>();
    ranks.forEach((rank, i) => {
      const seat = seatAfter(winner, i);
      cards.set(seat, cardOf(suit, rank));
      give(seat, cardOf(suit, rank));
    });
    return cards;
  });
  const trumpSuit = trump === 'sans' ? 'clubs' : trump;
  const twos = new Map<Seat, Card>([[last, cardOf(trumpSuit, 2)]]);
  const otherTwos = SUITS.filter((suit) => suit !== trumpSuit).map((suit) => cardOf(suit, 2));
  seats.filter((s) => s !== last).forEach((s, i) => twos.set(s, otherTwos.at(i) ?? -1));
  twos.forEach((card, seat) => {
    give(seat, card);
  });

  const plays: [Seat, Card][] = [];
  let lead = leader;
  [...fullTricks, twos].forEach((cards, k) => {
    for (let i = 0; i < 4; i++) {
      const seat = seatAfter(lead, i);
      plays.push([seat, cards.get(seat) ?? -1]);
    }
    lead = winners.at(k) ?? last;
  });
  return { hands: seats.map((s) => hands.get(s) ?? []) as unknown as Hands, plays };
}
