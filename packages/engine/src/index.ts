/**
 * Estimation rules engine (pure TypeScript, no I/O). The rules arrive issue by issue; every rule
 * cites its GAME_RULES section. Production entry: test-only helpers (the seeded RNG) are exported
 * from `@lamma/engine/testing` instead, so a real deal can never be wired to a predictable RNG.
 */
export * from './bidding';
export * from './bots';
export * from './cards';
export * from './commitment';
export * from './config';
export * from './deal';
export * from './errors';
export * from './match';
export { CryptoRng, type Rng } from './rng';
export * from './round';
export * from './scoring';
export * from './shuffle';
export * from './snapshot';
export * from './sort';
export * from './trick';
