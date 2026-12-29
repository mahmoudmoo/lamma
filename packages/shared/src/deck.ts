import { z } from 'zod';

/**
 * GAME_RULES §2 — commit-reveal wire format, mirrored from `@lamma/engine` (`commitDeck` /
 * `verifyDeck`) so the Flutter client can verify a deal without the engine:
 *
 * - A card is an id 0–51: `suitIndex × 13 + (rank − 2)` with suits ♣ 0, ♦ 1, ♥ 2, ♠ 3 and
 *   ranks 2 … 14 (J 11, Q 12, K 13, A 14).
 * - Hashed bytes: the 52 card ids in deck order, one byte each (position 0 is dealt first),
 *   followed by the 32 raw salt bytes — 84 bytes in total.
 * - `commitment = sha256(those 84 bytes)`, sent as 64 lowercase hex chars; the salt is sent as
 *   64 lowercase hex chars too.
 *
 * Test vector: the unshuffled deck `0, 1, …, 51` with salt bytes `00 01 … 1f` hashes to
 * {@link DECK_COMMITMENT_TEST_VECTOR}.
 */
export const DECK_FORMAT = {
  cardCount: 52,
  saltBytes: 32,
  hash: 'sha256',
} as const;

/** GAME_RULES §2 test vector (see {@link DECK_FORMAT}); the engine and the client test against it. */
export const DECK_COMMITMENT_TEST_VECTOR = {
  deckOrder: Array.from({ length: 52 }, (_, id) => id),
  salt: '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
  commitment: 'ae0500e5b5ab9dca0c49a0d5c15ab8102475090856a95317fed57a87f5ff94c7',
} as const;

/** A card id 0–51 (see {@link DECK_FORMAT}). */
export const CardIdSchema = z.number().int().min(0).max(51);

/** 32 bytes as lowercase hex: the shape of both the salt and the SHA-256 commitment. */
export const Hex32Schema = z.string().regex(/^[0-9a-f]{64}$/, 'Expected 64 lowercase hex chars');

/** GAME_RULES §2.2 — published to every seat before bidding. */
export const DeckCommitmentSchema = z.object({
  commitment: Hex32Schema,
});

export type DeckCommitment = z.infer<typeof DeckCommitmentSchema>;

/** GAME_RULES §2.4 — revealed when the round ends so any client can recompute the commitment. */
export const DeckRevealSchema = z.object({
  deckOrder: z
    .array(z.int().min(0).max(51))
    .length(DECK_FORMAT.cardCount)
    .refine((cards) => new Set(cards).size === cards.length, 'Cards must be distinct'),
  salt: Hex32Schema,
});

export type DeckReveal = z.infer<typeof DeckRevealSchema>;
