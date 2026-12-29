import { createHash } from 'node:crypto';

import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { createDeck } from './cards';
import { commitDeck, DECK_SALT_BYTES, verifyDeck } from './commitment';
import { shuffle } from './shuffle';

/** Salt bytes 0x00, 0x01, … 0x1f — the fixed salt of the GAME_RULES §2 test vector. */
const fixedSalt = (size: number): Uint8Array => Uint8Array.from({ length: size }, (_, i) => i);

/** GAME_RULES §2 test vector: the canonical (unshuffled) deck with salt 00 01 … 1f. */
const VECTOR_SALT = '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f';
const VECTOR_COMMITMENT = 'ae0500e5b5ab9dca0c49a0d5c15ab8102475090856a95317fed57a87f5ff94c7';

describe('GAME_RULES §2.2/§2.4 — commit-reveal', () => {
  const deck = shuffle(createDeck(), new SeededRng(99));

  it('round-trips: the revealed deck and salt verify against the published commitment', () => {
    const { commitment, salt } = commitDeck(deck);
    expect(commitment).toMatch(/^[0-9a-f]{64}$/);
    expect(salt).toMatch(/^[0-9a-f]{64}$/);
    expect(verifyDeck(deck, salt, commitment)).toBe(true);
  });

  it('hashes exactly sha256(52 card-id bytes || 32 raw salt bytes)', () => {
    const { commitment, salt } = commitDeck(deck, fixedSalt);
    const expected = createHash('sha256')
      .update(Buffer.concat([Uint8Array.from(deck), fixedSalt(DECK_SALT_BYTES)]))
      .digest('hex');
    expect(commitment).toBe(expected);
    expect(salt).toBe(VECTOR_SALT);
  });

  it('matches the published test vector that clients (Flutter) use', () => {
    const { commitment, salt } = commitDeck(createDeck(), fixedSalt);
    expect(salt).toBe(VECTOR_SALT);
    expect(commitment).toBe(VECTOR_COMMITMENT);
    expect(verifyDeck(createDeck(), VECTOR_SALT, VECTOR_COMMITMENT)).toBe(true);
  });

  it('uses a fresh 32-byte salt every time, so equal decks give different commitments', () => {
    const first = commitDeck(deck);
    const second = commitDeck(deck);
    expect(first.salt).not.toBe(second.salt);
    expect(first.commitment).not.toBe(second.commitment);
  });

  describe('tamper detection', () => {
    const { commitment, salt } = commitDeck(deck);

    it('rejects a deck with two cards swapped', () => {
      const swapped = [...deck.slice(0, 2).reverse(), ...deck.slice(2)];
      expect(verifyDeck(swapped, salt, commitment)).toBe(false);
    });

    it('rejects a different salt', () => {
      const flipped = (salt.startsWith('0') ? '1' : '0') + salt.slice(1);
      expect(verifyDeck(deck, flipped, commitment)).toBe(false);
    });

    it('rejects a different commitment', () => {
      const flipped = (commitment.startsWith('0') ? '1' : '0') + commitment.slice(1);
      expect(verifyDeck(deck, salt, flipped)).toBe(false);
    });

    it.each([
      ['a short deck', () => deck.slice(1)],
      ['a duplicated card', () => [deck[1], ...deck.slice(1)]],
      ['a non-card value', () => [...deck.slice(0, 51), 'A♠']],
    ])('returns false (does not throw) for %s', (_name, build) => {
      expect(verifyDeck(build(), salt, commitment)).toBe(false);
    });

    it.each([
      ['a short salt', 'ab', commitment],
      ['an upper-case salt', salt.toUpperCase().replace(/^[0-9]/, 'A'), commitment],
      ['a non-hex commitment', salt, 'z'.repeat(64)],
    ])('returns false for %s', (_name, badSalt, badCommitment) => {
      expect(verifyDeck(deck, badSalt, badCommitment)).toBe(false);
    });
  });

  it('refuses to commit to an invalid deck or with a wrong-sized salt', () => {
    expectEngineError(() => commitDeck(deck.slice(1)), 'INVALID_DECK');
    expect(() => commitDeck(deck, () => new Uint8Array(16))).toThrow(RangeError);
  });
});
