import { node } from '@lamma/config/eslint/node';

export default [
  // Output of `prisma generate`.
  { ignores: ['src/generated/**'] },
  ...node({ tsconfigRootDir: import.meta.dirname }),
  {
    // LAM-70 — a live match runs any game through the engine's contract. A list of what it may
    // import, so a game's own functions (Estimation's or the next one's) stay out by default.
    // Specs may import a game: they play one.
    files: ['src/match/**/*.ts'],
    ignores: ['**/*.spec.ts'],
    rules: {
      'no-restricted-imports': [
        'error',
        {
          paths: [
            {
              name: '@lamma/engine',
              allowImportNames: [
                'BotDifficulty',
                'CryptoRng',
                'DealSource',
                'EngineError',
                'GameAction',
                'GameDefinition',
                'GameEvent',
                'GameType',
                'Seat',
                'gameFor',
              ],
              message: 'src/match talks to the game contract only (gameFor, GameDefinition).',
            },
          ],
        },
      ],
    },
  },
];
