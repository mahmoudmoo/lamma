import { type Card, type Hand, rankOf, type Suit, suitOf } from '../../core/cards';
import { EngineError } from '../../core/errors';
import { assertNoSecrets } from '../../core/secrets';
import { trickWinner } from '../../core/trick';
import { isDiamond, isQueen, KING_OF_HEARTS, type TrixContract } from '../contracts';
import { layoutCards, type TrixAction, type TrixSeatView } from '../round';

import type { BotDifficulty } from '../../contract/game';
import type { Rng } from '../../core/rng';

type Choose = Extract<TrixAction, { type: 'CHOOSE_CONTRACT' }>;
type Double = Extract<TrixAction, { type: 'DOUBLE' }>;
type PlayCard = Extract<TrixAction, { type: 'PLAY_CARD' }>;

/** `easy` plays a random legal card one time in this many, and never doubles. */
const EASY_RANDOM_SHARE = 4;

/** The first item of a list that is never empty here; keeps the types honest without a `!`. */
function first<T>(items: readonly T[]): T {
  const [item] = items;
  if (item === undefined) throw new EngineError('INVALID_BOT_INPUT', 'Nothing to choose from');
  return item;
}

const cardsOf = (hand: Hand, suit: Suit): Card[] => hand.filter((card) => suitOf(card) === suit);
const lowCards = (cards: readonly Card[], below: number): number =>
  cards.filter((card) => rankOf(card) < below).length;

/**
 * §3.3 — roughly what a game would cost this hand (lower is better; Trix is a gain). A guess from
 * the bot's own cards only: short suits with high cards are what get caught.
 */
export function contractRisk(hand: Hand, contract: TrixContract): number {
  const hearts = cardsOf(hand, 'hearts');
  switch (contract) {
    case 'KING':
      if (!hand.includes(KING_OF_HEARTS)) return 10;
      return lowCards(hearts, 9) >= 3 ? 30 : 75;
    case 'QUEENS':
      return hand
        .filter(isQueen)
        .reduce(
          (risk, queen) => risk + (lowCards(cardsOf(hand, suitOf(queen)), 9) >= 3 ? 8 : 25),
          10,
        );
    case 'DIAMONDS':
      return 20 + 10 * hand.filter((card) => isDiamond(card) && rankOf(card) >= 10).length;
    case 'TRICKS':
      return 15 * hand.filter((card) => rankOf(card) >= 12).length;
    case 'TRIX':
      // Jacks and the cards next to them get a player out early.
      return -(40 * hand.filter((card) => rankOf(card) === 11).length + 50);
    case 'COMPLEX':
      return (['KING', 'QUEENS', 'DIAMONDS', 'TRICKS'] as const).reduce(
        (risk, game) => risk + contractRisk(hand, game),
        0,
      );
  }
}

/** §3.3 — the king picks the game that suits their hand best. */
function chooseContract(
  view: TrixSeatView,
  legal: readonly Choose[],
  easy: boolean,
  rng: Rng,
): Choose {
  if (easy) return legal.at(rng.randomInt(legal.length)) ?? first(legal);
  return legal.reduce((best, option) =>
    contractRisk(view.hand, option.contract) < contractRisk(view.hand, best.contract)
      ? option
      : best,
  );
}

/**
 * §6 — doubles a card only when the hand can keep it safe: the K♥ with plenty of low hearts, a
 * queen with plenty of low cards of her suit. `easy` never doubles.
 */
function chooseDouble(view: TrixSeatView, legal: readonly Double[], easy: boolean): Double {
  const none = legal.find((option) => option.cards.length === 0) ?? first(legal);
  if (easy) return none;
  const safe = (card: Card): boolean => lowCards(cardsOf(view.hand, suitOf(card)), 9) >= 4;
  const wanted = legal
    .filter((option) => option.cards.every(safe))
    .reduce((best, option) => (option.cards.length > best.cards.length ? option : best), none);
  return wanted;
}

/** The cards that cost points in `contract`. */
function isPenalty(card: Card, contract: TrixContract): boolean {
  switch (contract) {
    case 'KING':
      return card === KING_OF_HEARTS;
    case 'QUEENS':
      return isQueen(card);
    case 'DIAMONDS':
      return isDiamond(card);
    case 'COMPLEX':
      return card === KING_OF_HEARTS || isQueen(card) || isDiamond(card);
    default:
      return false;
  }
}

const byRank = (a: Card, b: Card): number => rankOf(a) - rankOf(b);

/**
 * §5 — a trick card for a game where taking cards costs points: lead low, duck under the trick's
 * winner with the highest card that still loses, and throw away penalty cards and high cards when
 * out of the led suit.
 */
export function chooseTrixCard(
  view: TrixSeatView,
  cards: readonly Card[],
  contract: TrixContract,
): Card {
  const sorted = [...cards].sort(byRank);
  const lowest = first(sorted);
  const highest = first([...sorted].reverse());
  const trick = view.currentTrick;
  const [lead] = trick;
  if (lead === undefined) {
    const safe = sorted.filter((card) => !isPenalty(card, contract));
    return safe[0] ?? lowest;
  }
  const ledSuit = suitOf(lead.card);
  const following = cards.some((card) => suitOf(card) === ledSuit);
  if (!following) {
    const penalties = sorted.filter((card) => isPenalty(card, contract));
    return penalties.at(-1) ?? highest;
  }
  const winner = trickWinner(trick, 'sans');
  const winning = first(trick.filter((play) => play.seat === winner)).card;
  const ducking = sorted.filter((card) => rankOf(card) < rankOf(winning));
  const duck = ducking.at(-1);
  if (duck !== undefined) return duck;
  // Has to take it: last to play takes it with the highest, else hope with the lowest.
  const last = trick.length === 3;
  const trickHurts = trick.some((play) => isPenalty(play.card, contract)) || contract === 'TRICKS';
  if (last && !trickHurts) {
    const safe = sorted.filter((card) => !isPenalty(card, contract));
    return safe.at(-1) ?? lowest;
  }
  return lowest;
}

/**
 * §8 — a layout card: one that leads on to more of the bot's own cards first, so it can keep going,
 * and a Jack (which opens a whole row to everyone) last.
 */
export function chooseLayoutCard(view: TrixSeatView, cards: readonly Card[]): Card {
  const reach = (card: Card): number => {
    const rank = rankOf(card);
    const own = cardsOf(view.hand, suitOf(card)).map(rankOf);
    if (rank === 11) return own.length - 1 - 10;
    return rank < 11 ? own.filter((r) => r < rank).length : own.filter((r) => r > rank).length;
  };
  const fitting = layoutCards(view.hand, view.rows).filter((card) => cards.includes(card));
  return (fitting.length > 0 ? fitting : [...cards]).reduce((best, card) =>
    reach(card) > reach(best) ? card : best,
  );
}

/**
 * TRIX_RULES §9 — a bot that fills an empty Trix seat, or moves for a player who timed out or
 * disconnected. It decides from the {@link TrixSeatView} a player in its seat would get: its own
 * hand and public information. The answer is always one of `legal`.
 *
 * @throws EngineError `INVALID_BOT_INPUT` if the input carries another hand or the deck, or if there
 * is no legal move.
 */
export function decideTrixBot(
  view: TrixSeatView,
  legal: readonly TrixAction[],
  difficulty: BotDifficulty,
  rng: Rng,
): TrixAction {
  assertNoSecrets(view);
  const [only] = legal;
  if (only === undefined) {
    throw new EngineError('INVALID_BOT_INPUT', `Seat ${view.seat} has no legal move to choose`);
  }
  const easy = difficulty === 'easy';
  if (view.phase === 'CHOOSING') {
    return chooseContract(view, legal as readonly Choose[], easy, rng);
  }
  if (view.phase === 'DOUBLING') return chooseDouble(view, legal as readonly Double[], easy);
  if (legal.length === 1) return only;
  if (easy && rng.randomInt(EASY_RANDOM_SHARE) === 0) {
    const random = legal.at(rng.randomInt(legal.length));
    if (random !== undefined) return random;
  }
  const cards = legal
    .filter((action): action is PlayCard => action.type === 'PLAY_CARD')
    .map(({ card }) => card);
  if (view.phase === 'LAYOUT' || view.contract === null) {
    return { type: 'PLAY_CARD', card: chooseLayoutCard(view, cards) };
  }
  return { type: 'PLAY_CARD', card: chooseTrixCard(view, cards, view.contract) };
}
