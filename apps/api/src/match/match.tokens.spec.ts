import { CryptoRng } from '@lamma/engine';

import {
  DEFAULT_MATCH_RANDOMNESS,
  DEFAULT_MATCH_TIMING,
  MATCH_RANDOMNESS,
  MATCH_TIMING,
} from './match.tokens';

describe('match tokens', () => {
  it('times bots like GAME_RULES §8 and keeps the room turn timer', () => {
    expect(DEFAULT_MATCH_TIMING).toEqual({
      provide: MATCH_TIMING,
      useValue: { botDelayMinMs: 600, botDelayMaxMs: 1200, betweenRoundsMs: 4000 },
    });
  });

  it('deals from the CSPRNG', () => {
    const provider = DEFAULT_MATCH_RANDOMNESS as { provide: symbol; useFactory: () => unknown };
    expect(provider.provide).toBe(MATCH_RANDOMNESS);
    expect(provider.useFactory()).toEqual({ rng: expect.any(CryptoRng) as unknown });
  });
});
