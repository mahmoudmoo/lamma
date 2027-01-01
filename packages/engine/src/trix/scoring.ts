import { type Card, type Seat } from '../core/cards';
import { type PerSeat, seatValue } from '../core/seats';
import { isDiamond, KING_OF_HEARTS, QUEENS, TRIX_POINTS, type TrixContract } from './contracts';

import type { CompletedTrick } from '../core/trick';
import type { TrixDouble } from './round';

/** What a finished round is scored from: all public once the round is over. */
export interface TrixRoundResult {
  readonly contract: TrixContract;
  readonly completedTricks: readonly CompletedTrick[];
  readonly doubles: readonly TrixDouble[];
  /** §8.3 — the finishing order of a Trix round, first out first. */
  readonly finished: readonly Seat[];
}

type Points = [number, number, number, number];

function add(points: Points, seat: Seat, value: number): void {
  points.splice(seat, 1, seatValue(points, seat) + value);
}

/**
 * §4, §6 — what one penalty card costs its taker, doubled or not. `value` is its plain cost (the K♥
 * 75, a queen 25).
 * - Not doubled: the taker loses `value`.
 * - Doubled, taken by another player: the taker loses `2 × value`, the doubler gains `value`.
 * - Doubled, taken by the doubler in a trick they led: they lose `value` only.
 * - Doubled, taken by the doubler in a trick another player led: they lose `2 × value`, and the
 *   player who led that trick gains `value`.
 */
function scorePenaltyCard(
  points: Points,
  card: Card,
  value: number,
  tricks: readonly CompletedTrick[],
  doubles: readonly TrixDouble[],
): void {
  const trick = tricks.find(({ plays }) => plays.some((play) => play.card === card));
  if (trick === undefined) return;
  const taker = trick.winner;
  const doubler = doubles.find((double) => double.card === card)?.seat;
  if (doubler === undefined) {
    add(points, taker, -value);
    return;
  }
  const leader = trick.plays[0]?.seat ?? taker;
  if (taker !== doubler) {
    add(points, taker, -2 * value);
    add(points, doubler, value);
  } else if (leader === doubler) {
    add(points, doubler, -value);
  } else {
    add(points, doubler, -2 * value);
    add(points, leader, value);
  }
}

/** The cards `seat` took in `tricks`. */
function takenBy(tricks: readonly CompletedTrick[], seat: Seat): Card[] {
  return tricks
    .filter((trick) => trick.winner === seat)
    .flatMap((trick) => trick.plays.map((play) => play.card));
}

const SEATS: readonly Seat[] = [0, 1, 2, 3];

/** §4–§8 — what each seat scores for a finished round. */
export function scoreTrixRound({
  contract,
  completedTricks: tricks,
  doubles,
  finished,
}: TrixRoundResult): PerSeat<number> {
  const points: Points = [0, 0, 0, 0];
  if (contract === 'TRIX') {
    finished.forEach((seat, place) => {
      add(points, seat, TRIX_POINTS.trix.at(place) ?? 0);
    });
    return points;
  }
  const all = contract === 'COMPLEX';
  if (all || contract === 'KING') {
    scorePenaltyCard(points, KING_OF_HEARTS, TRIX_POINTS.king, tricks, doubles);
  }
  if (all || contract === 'QUEENS') {
    for (const queen of QUEENS) {
      scorePenaltyCard(points, queen, TRIX_POINTS.queen, tricks, doubles);
    }
  }
  for (const seat of SEATS) {
    if (all || contract === 'DIAMONDS') {
      add(points, seat, -TRIX_POINTS.diamond * takenBy(tricks, seat).filter(isDiamond).length);
    }
    if (all || contract === 'TRICKS') {
      const won = tricks.filter((trick) => trick.winner === seat).length;
      add(points, seat, -TRIX_POINTS.trick * won);
    }
  }
  return points;
}
