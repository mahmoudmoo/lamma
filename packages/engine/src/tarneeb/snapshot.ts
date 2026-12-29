import { isSeat } from '../core/cards';
import { assertDealIntact, deepFreeze, invalidSnapshot, isRecord } from '../core/snapshot';
import { resolveTarneebRuleConfig } from './config';

import type { MatchStatus } from '../contract/game';
import type { TarneebMatchState } from './match';
import type { TarneebPhase } from './round';

/**
 * Version of the {@link TarneebSnapshot} format, separate from Estimation's. Bump it, and teach
 * {@link fromTarneebSnapshot} the old one, whenever {@link TarneebMatchState} changes shape.
 */
export const TARNEEB_SNAPSHOT_VERSION = 1;

/** A match as plain JSON, saved after every move. Contains secrets: server-only. */
export interface TarneebSnapshot {
  /** Snapshots of two games must never be mistaken for each other. */
  readonly game: 'TARNEEB';
  readonly version: typeof TARNEEB_SNAPSHOT_VERSION;
  readonly match: TarneebMatchState;
}

/** The phases a round can be in for each match status. */
const PHASES_OF: ReadonlyMap<unknown, readonly TarneebPhase[]> = new Map<
  MatchStatus,
  readonly TarneebPhase[]
>([
  ['IN_ROUND', ['BIDDING', 'PLAYING']],
  ['BETWEEN_ROUNDS', ['REDEAL', 'ENDED']],
  ['ENDED', ['ENDED']],
]);

/** Serializes a match to plain JSON data (no class instances, no frozen objects). */
export function toTarneebSnapshot(match: TarneebMatchState): TarneebSnapshot {
  return JSON.parse(
    JSON.stringify({ game: 'TARNEEB', version: TARNEEB_SNAPSHOT_VERSION, match }),
  ) as TarneebSnapshot;
}

/**
 * Restores a match saved with {@link toTarneebSnapshot}.
 *
 * Threat: see {@link assertDealIntact}. The server writes snapshots itself, so this is about
 * integrity, not about untrusted clients (they never send one).
 * @throws EngineError `INVALID_SNAPSHOT` for another game, an unknown version or a corrupted match;
 * `INVALID_RULE_CONFIG` for house rules a room could not have.
 */
export function fromTarneebSnapshot(snapshot: unknown): TarneebMatchState {
  if (!isRecord(snapshot) || snapshot.game !== 'TARNEEB') {
    invalidSnapshot('Not a snapshot of a Tarneeb match');
  }
  if (snapshot.version !== TARNEEB_SNAPSHOT_VERSION) {
    invalidSnapshot(`Unsupported snapshot version: ${String(snapshot.version)}`);
  }
  const { match } = snapshot;
  if (!isRecord(match) || !isRecord(match.round) || !isRecord(match.deal)) {
    invalidSnapshot('A snapshot needs a match with a round and a deal');
  }
  const { status, dealer, history, totals, round } = match;
  if (PHASES_OF.get(status)?.includes(round.phase as TarneebPhase) !== true) {
    invalidSnapshot(`Bad match status or phase: ${String(status)}, ${String(round.phase)}`);
  }
  if (!isSeat(dealer) || round.dealer !== dealer) invalidSnapshot('Bad dealer');
  if (!Array.isArray(history) || !Array.isArray(totals) || totals.length !== 2) {
    invalidSnapshot('Bad history or totals');
  }
  const data = structuredClone(match) as unknown as TarneebMatchState;
  const config = resolveTarneebRuleConfig(data.config);
  assertDealIntact(data.deal, data.round);
  return deepFreeze({ ...data, config, round: { ...data.round, config } });
}
