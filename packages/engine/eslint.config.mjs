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
  {
    // LAM-70 — what the games share never depends on one of them, so a second game can reuse it
    // without pulling in Estimation. (Tests may: they check the shared code through a real game.)
    files: ['src/core/**/*.ts', 'src/contract/**/*.ts'],
    ignores: ['**/*.test.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          patterns: [
            {
              group: [
                '**/estimation',
                '**/estimation/**',
                '**/tarneeb',
                '**/tarneeb/**',
                '**/trix',
                '**/trix/**',
                '**/registry',
              ],
              message:
                'core and contract are game-agnostic: a game imports them, never the reverse.',
            },
          ],
        },
      ],
    },
  },
  {
    // LAM-72 — a game never reaches into another game: what they share belongs in core.
    files: ['src/tarneeb/**/*.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          patterns: [
            {
              group: ['**/estimation', '**/estimation/**', '**/trix', '**/trix/**'],
              message: 'Move shared code to core.',
            },
          ],
        },
      ],
    },
  },
  {
    files: ['src/trix/**/*.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          patterns: [
            {
              group: ['**/estimation', '**/estimation/**', '**/tarneeb', '**/tarneeb/**'],
              message: 'Move shared code to core.',
            },
          ],
        },
      ],
    },
  },
];
