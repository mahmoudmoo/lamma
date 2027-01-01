import { isSeat } from '../core/cards';
import { assertDealIntact, deepFreeze, invalidSnapshot, isRecord } from '../core/snapshot';
import { resolveTrixRuleConfig } from './config';

import type { MatchStatus } from '../contract/game';
import type { TrixMatchState } from './match';
import type { TrixPhase } from './round';

/**
 * Version of the {@link TrixSnapshot} format, separate from the other games'. Bump it, and teach
 * {@link fromTrixSnapshot} the old one, whenever {@link TrixMatchState} changes shape.
 */
export const TRIX_SNAPSHOT_VERSION = 1;

/** A match as plain JSON, saved after every move. Contains secrets: server-only. */
export interface TrixSnapshot {
  /** Snapshots of two games must never be mistaken for each other. */
  readonly game: 'TRIX';
  readonly version: typeof TRIX_SNAPSHOT_VERSION;
  readonly match: TrixMatchState;
}

/** The phases a round can be in for each match status. */
const PHASES_OF: ReadonlyMap<unknown, readonly TrixPhase[]> = new Map<
  MatchStatus,
  readonly TrixPhase[]
>([
  ['IN_ROUND', ['CHOOSING', 'DOUBLING', 'PLAYING', 'LAYOUT']],
  ['BETWEEN_ROUNDS', ['ENDED']],
  ['ENDED', ['ENDED']],
]);

/** Serializes a match to plain JSON data (no class instances, no frozen objects). */
export function toTrixSnapshot(match: TrixMatchState): TrixSnapshot {
  return JSON.parse(
    JSON.stringify({ game: 'TRIX', version: TRIX_SNAPSHOT_VERSION, match }),
  ) as TrixSnapshot;
}

/**
 * Restores a match saved with {@link toTrixSnapshot}.
 *
 * Threat: see {@link assertDealIntact}. The server writes snapshots itself, so this is about
 * integrity, not about untrusted clients (they never send one).
 * @throws EngineError `INVALID_SNAPSHOT` for another game, an unknown version or a corrupted match;
 * `INVALID_RULE_CONFIG` for house rules a room could not have.
 */
export function fromTrixSnapshot(snapshot: unknown): TrixMatchState {
  if (!isRecord(snapshot) || snapshot.game !== 'TRIX') {
    invalidSnapshot('Not a snapshot of a Trix match');
  }
  if (snapshot.version !== TRIX_SNAPSHOT_VERSION) {
    invalidSnapshot(`Unsupported snapshot version: ${String(snapshot.version)}`);
  }
  const { match } = snapshot;
  if (!isRecord(match) || !isRecord(match.round) || !isRecord(match.deal)) {
    invalidSnapshot('A snapshot needs a match with a round and a deal');
  }
  const { status, dealer, history, totals, round } = match;
  if (PHASES_OF.get(status)?.includes(round.phase as TrixPhase) !== true) {
    invalidSnapshot(`Bad match status or phase: ${String(status)}, ${String(round.phase)}`);
  }
  if (!isSeat(dealer) || round.dealer !== dealer || !isSeat(round.king)) {
    invalidSnapshot('Bad dealer or king');
  }
  if (!Array.isArray(history) || !Array.isArray(totals) || totals.length !== 4) {
    invalidSnapshot('Bad history or totals');
  }
  if (!Array.isArray(round.currentTrick) || !Array.isArray(round.layoutPlays)) {
    invalidSnapshot('Bad table');
  }
  const data = structuredClone(match) as unknown as TrixMatchState;
  const config = resolveTrixRuleConfig(data.config);
  // §8 — the layout holds the cards of a Trix round that are no longer in a hand.
  const { hands, completedTricks, currentTrick, layoutPlays } = data.round;
  assertDealIntact(data.deal, {
    hands,
    completedTricks,
    currentTrick: [...currentTrick, ...layoutPlays],
  });
  return deepFreeze({ ...data, config, round: { ...data.round, config } });
}
