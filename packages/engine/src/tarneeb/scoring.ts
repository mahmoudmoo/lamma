import { HAND_SIZE, type Seat } from '../core/cards';
import { MAX_TARNEEB_BID, type TarneebBid } from './bidding';
import { type PerTeam, teamOf, teamValue } from './teams';

import type { TarneebRuleConfig } from './config';

/** What a finished round is scored from. */
export interface TarneebRoundResult {
  /** TARNEEB_RULES §3.5 — the highest bidder. */
  readonly buyer: Seat;
  /** The winning bid: its number, and the round's trump (§4.1). */
  readonly contract: TarneebBid;
  /** TARNEEB_RULES §5.4 — tricks taken by each team; they add up to 13. */
  readonly teamTricks: PerTeam<number>;
}

/**
 * TARNEEB_RULES §6 — what each team scores for a round:
 * - made (`t ≥ b`): the buying team gets every trick it took, also those above the bid;
 * - missed: the buying team loses its bid, and the other team gets its own tricks;
 * - a bid of 13 (kaboot) replaces the buying team's `+ t` / `− b` with its own numbers.
 */
export function scoreTarneebRound(
  { buyer, contract, teamTricks }: TarneebRoundResult,
  { scoring }: TarneebRuleConfig,
): PerTeam<number> {
  const buying = teamOf(buyer);
  const taken = teamValue(teamTricks, buying);
  const kaboot = contract.tricks === MAX_TARNEEB_BID;
  const made = taken >= contract.tricks;
  const buyers = made
    ? kaboot
      ? scoring.kabootMade
      : taken
    : -(kaboot ? scoring.kabootMissed : contract.tricks);
  const others = made ? 0 : HAND_SIZE - taken;
  return buying === 0 ? [buyers, others] : [others, buyers];
}
