import {
  type Card,
  cardOf,
  DECK_SIZE,
  MAX_RANK,
  MIN_RANK,
  type Rank,
  rankOf,
  suitOf,
  SUITS,
  type Trump,
} from '../../core/cards';
import { seatValue } from '../../core/seats';
import { trickWinner } from '../../core/trick';
import { type Bid, TRUMPS } from '../bidding';
import { type RoundAction, type SeatView } from '../round';
import { type Bot, checkBotInput } from './bot';
import { expectedTricks, ranksIn } from './hand-strength';

import type { BotDifficulty } from '../../contract/game';
import type { Rng } from '../../core/rng';

type PlayCard = Extract<RoundAction, { type: 'PLAY_CARD' }>;
type Call = Extract<RoundAction, { type: 'CALL' }>;
type Estimate = Extract<RoundAction, { type: 'ESTIMATE' }>;

/**
 * `easy` plays a random legal card this share of the time. Only in trick play: a random call or
 * estimate (a 13 Sans from a weak hand) would end the call phase for every other seat.
 */
const EASY_RANDOM_SHARE = 4;
/** Another seat chose the trump: our trump length and ruffs are worth less. */
const DEFENDER_RUFF_FACTOR = 0.8;
/** Below this many expected tricks, an estimate of 0 (a Dash) is the best guess. */
const DASH_THRESHOLD = 0.45;

const isCall = (action: RoundAction): action is Call => action.type === 'CALL';
const isEstimate = (action: RoundAction): action is Estimate => action.type === 'ESTIMATE';
const isPlay = (action: RoundAction): action is PlayCard => action.type === 'PLAY_CARD';

/** `legal` is never empty ({@link checkBotInput}); this keeps the types honest without a cast. */
function firstOf(legal: readonly RoundAction[]): RoundAction {
  const [first] = legal;
  if (first === undefined) throw new Error('No legal move');
  return first;
}

/** The trump of the round, if the call phase is over. */
const roundTrump = (view: SeatView): Trump | null => view.contract?.trump ?? null;

/** GAME_RULES §3 — the trump this hand is strongest in, and how many tricks it expects there. */
export function bestTrump(view: SeatView): { trump: Trump; tricks: number } {
  let best = { trump: TRUMPS[0] ?? 'sans', tricks: -1 };
  for (const trump of TRUMPS) {
    const tricks = expectedTricks(view.hand, trump);
    if (tricks > best.tricks) best = { trump, tricks };
  }
  return best;
}

/**
 * GAME_RULES §3.3 — a hand safe enough to promise 0 tricks for the whole round: nothing above a
 * jack, at most one jack, and no long suit that could be left winning the last tricks.
 */
export function isDashCallHand(view: SeatView): boolean {
  const ranks = view.hand.map(rankOf);
  const jacks = ranks.filter((rank) => rank === 11).length;
  const longest = Math.max(...SUITS.map((suit) => ranksIn(view.hand, suit).length));
  return ranks.every((rank) => rank <= 11) && jacks <= 1 && longest <= 4;
}

function decideCall(view: SeatView, legal: readonly RoundAction[]): RoundAction {
  if (legal.some((a) => a.type === 'DASH_CALL') && isDashCallHand(view))
    return { type: 'DASH_CALL' };
  const calls = legal.filter(isCall);
  const { trump, tricks } = bestTrump(view);
  const target = Math.round(tricks);
  // Call exactly what the hand is worth, in its best trump, or in another trump nearly as good.
  const exact =
    calls.find((call) => call.trump === trump && call.tricks === target) ??
    calls.find(
      (call) => call.tricks === target && expectedTricks(view.hand, call.trump) >= target - 0.5,
    );
  if (exact) return exact;
  if (legal.some((a) => a.type === 'PASS')) return { type: 'PASS' };
  // GAME_RULES §3.6 (dealer must call): the cheapest call, in the best trump if possible.
  const forced: Bid | undefined = calls.find((call) => call.trump === trump) ?? calls[0];
  return forced ? { type: 'CALL', tricks: forced.tricks, trump: forced.trump } : firstOf(legal);
}

function decideEstimate(view: SeatView, legal: readonly RoundAction[]): RoundAction {
  const trump = roundTrump(view) ?? 'sans';
  const raw = expectedTricks(view.hand, trump, DEFENDER_RUFF_FACTOR);
  const wanted = raw < DASH_THRESHOLD ? 0 : raw;
  const estimates = legal.filter(isEstimate);
  // GAME_RULES §4.4 — the risk rule may forbid one number; `legal` already leaves it out.
  let best = estimates[0];
  for (const estimate of estimates) {
    if (best === undefined || Math.abs(estimate.tricks - wanted) < Math.abs(best.tricks - wanted)) {
      best = estimate;
    }
  }
  return best ?? firstOf(legal);
}

/** Every card no one has played yet and that is not in our hand (public information only). */
function unseenCards(view: SeatView): Uint8Array {
  const unseen = new Uint8Array(DECK_SIZE).fill(1);
  for (const card of view.hand) unseen.fill(0, card, card + 1);
  for (const trick of view.completedTricks) {
    for (const play of trick.plays) unseen.fill(0, play.card, play.card + 1);
  }
  for (const play of view.currentTrick) unseen.fill(0, play.card, play.card + 1);
  return unseen;
}

/** No unseen card of the same suit is higher (card counting from played cards). */
function isMaster(card: Card, unseen: Uint8Array): boolean {
  const suit = suitOf(card);
  for (let rank = rankOf(card) + 1; rank <= MAX_RANK; rank++) {
    if (unseen.at(cardOf(suit, rank as Rank)) === 1) return false;
  }
  return true;
}

/** Lowest first; between equal ranks, side suits before trumps (trumps are worth keeping). */
function byLowest(trump: Trump | null): (a: Card, b: Card) => number {
  const weight = (card: Card): number => rankOf(card) + (suitOf(card) === trump ? 100 : 0);
  return (a, b) => weight(a) - weight(b) || a - b;
}

/** How many tricks this seat still wants: its estimate (0 for a Dash Call) minus tricks taken. */
export function tricksStillNeeded(view: SeatView): number {
  const status = seatValue(view.seats, view.seat);
  const target = status.dashCall ? 0 : (status.estimate ?? 0);
  return target - seatValue(view.tricksWon, view.seat);
}

function decidePlay(view: SeatView, legal: readonly RoundAction[]): RoundAction {
  const cards = legal.filter(isPlay).map((action) => action.card);
  const trump = roundTrump(view);
  const lowestFirst = [...cards].sort(byLowest(trump));
  const lowest = lowestFirst[0];
  const highest = lowestFirst.at(-1);
  if (lowest === undefined || highest === undefined) return firstOf(legal);
  const play = (card: Card): RoundAction => ({ type: 'PLAY_CARD', card });
  const unseen = unseenCards(view);
  const wantTricks = tricksStillNeeded(view) > 0;
  const trick = view.currentTrick;
  const effectiveTrump: Trump = trump ?? 'sans';

  if (trick.length === 0) {
    if (wantTricks) {
      // Lead a card nobody can beat in its suit (side suits first), else a low card of a long suit.
      const masters = lowestFirst.filter((card) => isMaster(card, unseen) && rankOf(card) >= 10);
      const sideMaster = masters.find((card) => suitOf(card) !== trump);
      return play(sideMaster ?? masters[0] ?? lowest);
    }
    // Avoiding tricks: lead the lowest side-suit card.
    return play(lowestFirst.find((card) => suitOf(card) !== trump) ?? lowest);
  }

  const wins = (card: Card): boolean =>
    trickWinner([...trick, { seat: view.seat, card }], effectiveTrump) === view.seat;
  const winners = lowestFirst.filter(wins);
  const losers = lowestFirst.filter((card) => !wins(card));
  const lastToPlay = trick.length === 3;

  if (wantTricks) {
    if (winners.length === 0) return play(lowest);
    if (lastToPlay) return play(winners[0] ?? lowest);
    // Win cheaply with a card later players cannot beat; otherwise go in with the highest winner.
    const sure = winners.find(
      (card) =>
        isMaster(card, unseen) &&
        (suitOf(card) === trump || effectiveTrump === 'sans' || !trumpsOut(unseen, trump)),
    );
    return play(sure ?? winners.at(-1) ?? lowest);
  }
  // Target reached (or Dash): duck with the highest card that still loses, shedding danger cards.
  const highestLoser = losers.at(-1);
  if (highestLoser !== undefined) return play(highestLoser);
  // Every card wins: if last, get rid of the highest; otherwise hope a later seat overtakes.
  return play(lastToPlay ? highest : lowest);
}

/** Whether any trump is still unseen (a later seat might ruff). */
function trumpsOut(unseen: Uint8Array, trump: Trump | null): boolean {
  if (trump === null || trump === 'sans') return false;
  for (let rank = MIN_RANK; rank <= MAX_RANK; rank++) {
    if (unseen.at(cardOf(trump, rank as Rank)) === 1) return true;
  }
  return false;
}

/**
 * GAME_RULES §8 — a bot that counts high cards, trump length and voids to call and estimate, then
 * plays to land exactly on its number: it wins cheaply while under its target and ducks once it is
 * reached (a Dash / Dash Call always tries to lose). Deterministic at `normal`; `easy` calls and
 * estimates the same way, and only its card play uses `rng`.
 */
export class HeuristicBot implements Bot {
  public constructor(public readonly difficulty: BotDifficulty = 'normal') {}

  public decide(view: SeatView, legal: readonly RoundAction[], rng: Rng): RoundAction {
    checkBotInput(view, legal);
    if (
      this.difficulty === 'easy' &&
      view.phase === 'PLAYING' &&
      rng.randomInt(EASY_RANDOM_SHARE) === 0
    ) {
      return legal.at(rng.randomInt(legal.length)) ?? firstOf(legal);
    }
    switch (view.phase) {
      case 'CALLING':
        return decideCall(view, legal);
      case 'ESTIMATING':
        return decideEstimate(view, legal);
      default:
        return decidePlay(view, legal);
    }
  }
}
