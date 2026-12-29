import { isSeat, type Seat, SEAT_COUNT } from './cards';
import { EngineError } from './errors';

/** One value per seat, indexed by seat number. */
export type PerSeat<T> = readonly [T, T, T, T];

/**
 * The value of `seat` in a per-seat tuple. Reads through `Array#at` instead of a computed property,
 * so an unvalidated number can never reach an arbitrary property (security/detect-object-injection).
 */
export function seatValue<T>(values: PerSeat<T>, seat: Seat): T {
  const value = values.at(seat);
  if (value === undefined || !isSeat(seat)) {
    throw new EngineError('INVALID_SEAT', `Not a seat (0–${SEAT_COUNT - 1}): ${String(seat)}`);
  }
  return value;
}
