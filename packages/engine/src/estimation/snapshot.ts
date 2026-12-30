import { isSeat, SEAT_COUNT } from '../core/cards';
import {
  assertDealIntact,
  deepFreeze,
  invalidSnapshot as invalid,
  isRecord,
} from '../core/snapshot';
import { resolveRuleConfig } from './config';

import type { MatchStatus } from '../contract/game';
import type { MatchState } from './match';
import type { RoundPhase } from './round';

/**
 * Version of the {@link MatchSnapshot} format. Bump it (and teach {@link fromSnapshot} to migrate the
 * old version) whenever {@link MatchState} changes shape, so a match saved before a deploy still
 * loads after it.
 */
export const SNAPSHOT_VERSION = 1;

/** A match as plain JSON, for the server to persist after every move. Contains secrets: server-only. */
export interface MatchSnapshot {
  readonly version: typeof SNAPSHOT_VERSION;
  readonly match: MatchState;
}

const MATCH_STATUSES: readonly MatchStatus[] = ['IN_ROUND', 'BETWEEN_ROUNDS', 'ENDED'];
const ROUND_PHASES: readonly RoundPhase[] = [
  'DASH_CALLING',
  'CALLING',
  'ESTIMATING',
  'PLAYING',
  'REDEAL',
  'ENDED',
];

/** Serializes a match to plain JSON data (no class instances, no frozen objects). */
export function toSnapshot(match: MatchState): MatchSnapshot {
  return JSON.parse(JSON.stringify({ version: SNAPSHOT_VERSION, match })) as MatchSnapshot;
}

/**
 * Restores a match saved with {@link toSnapshot}. Throws `INVALID_SNAPSHOT` for an unknown version or
 * a snapshot that breaks the invariants the fairness story rests on.
 *
 * Threat: a corrupted or hand-edited row must not resume as a playable match — a duplicated or
 * missing card, or a deal that no longer matches its published commitment, would silently cheat a
 * player. The snapshot is written by the server itself, so the check is about integrity, not about
 * untrusted clients (they never send snapshots).
 */
export function fromSnapshot(snapshot: unknown): MatchState {
  if (!isRecord(snapshot)) invalid('A snapshot is an object');
  if (snapshot.version !== SNAPSHOT_VERSION) {
    invalid(`Unsupported snapshot version: ${String(snapshot.version)}`);
  }
  const match = snapshot.match;
  if (!isRecord(match) || !isRecord(match.round) || !isRecord(match.deal)) {
    invalid('A snapshot needs a match with a round and a deal');
  }
  const { status, dealer, history, totals } = match;
  const { phase } = match.round;
  if (!MATCH_STATUSES.includes(status as MatchStatus)) {
    invalid(`Unknown match status: ${String(status)}`);
  }
  if (!ROUND_PHASES.includes(phase as RoundPhase)) invalid(`Unknown round phase: ${String(phase)}`);
  if (!isSeat(dealer) || match.round.dealer !== dealer) invalid('Bad dealer');
  if (!Array.isArray(history) || !Array.isArray(totals) || totals.length !== SEAT_COUNT) {
    invalid('Bad history or totals');
  }
  const data = structuredClone(match) as unknown as MatchState;
  // Re-validate the house rules: a snapshot cannot smuggle in a config a room could not have.
  const config = resolveRuleConfig(data.config);
  assertDealIntact(data.deal, data.round);
  return deepFreeze({ ...data, config, round: { ...data.round, config } });
}
