/**
 * Lamma's rules engine (pure TypeScript, no I/O): what every card game shares (`core`), the contract
 * the server talks to (`contract`, `gameFor`) and the games behind it. Production entry: test-only
 * helpers (the seeded RNG) are exported from `@lamma/engine/testing` instead, so a real deal can
 * never be wired to a predictable RNG.
 */
export * from './contract/game';
export * from './core/card-counting';
export * from './core/cards';
export * from './core/commitment';
export * from './core/deal';
export * from './core/errors';
export * from './core/fair-deal';
export * from './core/hand-strength';
export { CryptoRng, type Rng } from './core/rng';
export * from './core/seats';
export * from './core/secrets';
export * from './core/shuffle';
export * from './core/sort';
export * from './core/trick';
export * from './estimation';
export * from './registry';
export * from './tarneeb';
export * from './trix';
