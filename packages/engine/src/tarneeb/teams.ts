import { type Seat } from '../core/cards';

/** TARNEEB_RULES §1 — team 0 is seats 0 and 2, team 1 is seats 1 and 3: partners sit opposite. */
export type Team = 0 | 1;

/** One value per team, indexed by team number. */
export type PerTeam<T> = readonly [T, T];

/** TARNEEB_RULES §1 — the team a seat plays for. */
export function teamOf(seat: Seat): Team {
  return seat % 2 === 0 ? 0 : 1;
}

/** The team playing against `team`. */
export function otherTeam(team: Team): Team {
  return team === 0 ? 1 : 0;
}

/** The value of `team` in a per-team tuple. */
export function teamValue<T>(values: PerTeam<T>, team: Team): T {
  return team === 0 ? values[0] : values[1];
}

/** `values` with `amount` added to one team. */
export function addToTeam(values: PerTeam<number>, team: Team, amount: number): PerTeam<number> {
  return team === 0 ? [values[0] + amount, values[1]] : [values[0], values[1] + amount];
}
