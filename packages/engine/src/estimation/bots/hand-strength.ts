import { type Hand, rankOf, type Suit, suitOf, SUITS, type Trump } from '../../core/cards';

const ACE = 14;
const KING = 13;
const QUEEN = 12;

/** The ranks of `hand` in `suit`, highest first. */
export function ranksIn(hand: Hand, suit: Suit): number[] {
  return hand
    .filter((card) => suitOf(card) === suit)
    .map(rankOf)
    .sort((a, b) => b - a);
}

/** Likely tricks from the top cards of one suit (aces, protected kings and queens). */
function honourTricks(ranks: readonly number[], isTrump: boolean): number {
  const length = ranks.length;
  const hasAce = ranks.includes(ACE);
  const hasKing = ranks.includes(KING);
  const hasQueen = ranks.includes(QUEEN);
  let tricks = 0;
  // A long side suit's ace is often ruffed by a void player.
  if (hasAce) tricks += isTrump || length <= 6 ? 1 : 0.8;
  if (hasKing) {
    if (length === 1) tricks += 0.2;
    else if (hasAce || (isTrump && length >= 3)) tricks += 0.9;
    else tricks += 0.6;
  }
  if (hasQueen && length >= 3) {
    if (hasAce && hasKing) tricks += 0.75;
    else if (hasAce || hasKing) tricks += 0.45;
    else tricks += isTrump ? 0.4 : 0.25;
  }
  return tricks;
}

/** A hand split by suit: ranks per suit (in `SUITS` order), highest first. */
type SuitRanks = readonly (readonly number[])[];

function splitBySuit(hand: Hand): SuitRanks {
  const bySuit: number[][] = SUITS.map(() => []);
  for (const card of hand) bySuit.at(SUITS.indexOf(suitOf(card)))?.push(rankOf(card));
  for (const ranks of bySuit) ranks.sort((a, b) => b - a);
  return bySuit;
}

/** Extra tricks from ruffing short side suits with spare trumps. */
function ruffTricks(bySuit: SuitRanks, trump: Suit, spareTrumps: number): number {
  let potential = 0;
  for (const [index, suit] of SUITS.entries()) {
    if (suit === trump) continue;
    const ranks = bySuit.at(index) ?? [];
    if (ranks.length === 0) potential += 1;
    else if (ranks.length === 1 && !ranks.includes(ACE)) potential += 0.6;
    else if (ranks.length === 2 && !ranks.includes(ACE) && !ranks.includes(KING)) potential += 0.25;
  }
  return Math.min(potential, spareTrumps) * 0.85;
}

/**
 * How many tricks `hand` should take with `trump` as the round's trump (a simple count of high cards,
 * trump length and voids — GAME_RULES §8). `ruffFactor` scales the trump-length and ruffing part:
 * below 1 when another seat chose the trump and likely holds more of it.
 */
export function expectedTricks(hand: Hand, trump: Trump, ruffFactor = 1): number {
  const bySuit = splitBySuit(hand);
  let total = 0;
  for (const [index, suit] of SUITS.entries()) {
    const ranks = bySuit.at(index) ?? [];
    total += honourTricks(ranks, suit === trump);
    // Sans: the long cards of a suit headed by the ace run once the others are out.
    if (trump === 'sans' && ranks.length >= 5 && ranks.includes(ACE)) {
      total += (ranks.length - 4) * 0.6;
    }
  }
  if (trump !== 'sans') {
    const trumps = bySuit.at(SUITS.indexOf(trump)) ?? [];
    const honours = trumps.filter((rank) => rank >= QUEEN).length;
    const lengthTricks = Math.max(0, trumps.length - 3) * 0.9;
    const ruffs = ruffTricks(bySuit, trump, Math.max(0, trumps.length - honours));
    total += Math.max(lengthTricks, ruffs) * ruffFactor;
  }
  return Math.min(13, total);
}
