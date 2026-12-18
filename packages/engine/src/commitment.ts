import { createHash, randomBytes } from 'node:crypto';

import { assertFullDeck, type Card, isFullDeck } from './cards';

/** GAME_RULES §2.2 — salt length in bytes. 256 bits makes the deck order impossible to brute-force. */
export const DECK_SALT_BYTES = 32;

/** A published commitment plus the secret salt the server keeps until the round ends. */
export interface DeckCommitment {
  /** Lowercase hex SHA-256 (64 chars) — published to every seat before bidding (§2.2). */
  readonly commitment: string;
  /** Lowercase hex salt (64 chars) — kept secret, revealed with the deck order when the round ends (§2.4). */
  readonly salt: string;
}

const HEX_64 = /^[0-9a-f]{64}$/;

/**
 * GAME_RULES §2.2 — the exact bytes that are hashed: the 52 card ids in deck order, one byte each,
 * followed by the 32 raw salt bytes (84 bytes in total). Clients must rebuild the same bytes to verify.
 */
function commitmentBytes(deck: readonly Card[], salt: Uint8Array): Buffer {
  return Buffer.concat([Uint8Array.from(deck), salt]);
}

function sha256Hex(bytes: Uint8Array): string {
  return createHash('sha256').update(bytes).digest('hex');
}

/**
 * GAME_RULES §2.2 — commits to a shuffled deck before bidding: `sha256(deckOrder || salt)`.
 *
 * Threat: without a commitment the server (or anyone who compromises it) could rearrange the
 * undealt order mid-round or deal a "lucky" hand and nobody could tell. Publishing the hash first
 * binds the server to one order; the random salt stops a client from brute-forcing the order from
 * the hash (there are only 52! orders, but 2^256 salts).
 *
 * @param saltSource returns `size` random bytes; injectable for tests, `crypto.randomBytes` by default.
 */
export function commitDeck(
  deck: readonly Card[],
  saltSource: (size: number) => Uint8Array = randomBytes,
): DeckCommitment {
  assertFullDeck(deck);
  const salt = saltSource(DECK_SALT_BYTES);
  if (salt.length !== DECK_SALT_BYTES) {
    throw new RangeError(`Salt source must return ${DECK_SALT_BYTES} bytes, got ${salt.length}`);
  }
  return {
    commitment: sha256Hex(commitmentBytes(deck, salt)),
    salt: Buffer.from(salt).toString('hex'),
  };
}

/**
 * GAME_RULES §2.4 — what a client runs after the reveal: true only when `deck` is a full 52-card
 * deck and `sha256(deck || salt)` equals the commitment published before bidding.
 *
 * Pure and total: malformed input (wrong length, duplicated card, bad hex) returns `false` instead of
 * throwing, because a cheating server is exactly the case a verifier must report, not crash on.
 */
export function verifyDeck(deck: readonly unknown[], salt: string, commitment: string): boolean {
  if (!isFullDeck(deck)) return false;
  if (!HEX_64.test(salt) || !HEX_64.test(commitment)) return false;
  return sha256Hex(commitmentBytes(deck, Buffer.from(salt, 'hex'))) === commitment;
}
