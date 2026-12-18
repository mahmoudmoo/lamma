import { base } from '@lamma/config/eslint/base';

export default [
  ...base({ tsconfigRootDir: import.meta.dirname }),
  {
    // Engineering Standards §10 — fair dealing: all randomness goes through the injected `Rng`
    // (crypto in production). A predictable PRNG would let players reconstruct hands.
    rules: {
      'no-restricted-properties': [
        'error',
        {
          object: 'Math',
          property: 'random',
          message: 'Use the injected Rng (CryptoRng in production) — GAME_RULES §2.1.',
        },
      ],
    },
  },
];
