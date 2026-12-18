import { createHash } from 'node:crypto';

import {
  DECK_COMMITMENT_TEST_VECTOR,
  DECK_FORMAT,
  DeckCommitmentSchema,
  DeckRevealSchema,
} from './deck';

const vector = DECK_COMMITMENT_TEST_VECTOR;

describe('GAME_RULES §2 — commit-reveal wire format', () => {
  it('documents a test vector that really is sha256(52 card bytes || 32 salt bytes)', () => {
    const bytes = Buffer.concat([
      Uint8Array.from(vector.deckOrder),
      Buffer.from(vector.salt, 'hex'),
    ]);
    expect(bytes).toHaveLength(DECK_FORMAT.cardCount + DECK_FORMAT.saltBytes);
    expect(createHash(DECK_FORMAT.hash).update(bytes).digest('hex')).toBe(vector.commitment);
  });

  it('accepts the published commitment and the reveal', () => {
    expect(DeckCommitmentSchema.parse({ commitment: vector.commitment })).toEqual({
      commitment: vector.commitment,
    });
    const reveal = { deckOrder: [...vector.deckOrder].reverse(), salt: vector.salt };
    expect(DeckRevealSchema.parse(reveal)).toEqual(reveal);
  });

  it.each([
    ['an upper-case commitment', { commitment: vector.commitment.toUpperCase() }],
    ['a short commitment', { commitment: 'abc' }],
  ])('rejects %s', (_label, body) => {
    expect(DeckCommitmentSchema.safeParse(body).success).toBe(false);
  });

  it.each([
    ['a short deck', { deckOrder: vector.deckOrder.slice(1), salt: vector.salt }],
    [
      'a duplicated card',
      { deckOrder: [0, ...vector.deckOrder.slice(1, 51), 0], salt: vector.salt },
    ],
    [
      'a card id out of range',
      { deckOrder: [...vector.deckOrder.slice(0, 51), 52], salt: vector.salt },
    ],
    [
      'a fractional card id',
      { deckOrder: [...vector.deckOrder.slice(0, 51), 1.5], salt: vector.salt },
    ],
    ['a non-hex salt', { deckOrder: vector.deckOrder, salt: 'g'.repeat(64) }],
  ])('rejects a reveal with %s', (_label, body) => {
    expect(DeckRevealSchema.safeParse(body).success).toBe(false);
  });
});
