/**
 * Test-only entry (`@lamma/engine/testing`): deterministic helpers for unit tests, simulations and
 * bot replays. Never import this from production code — a seeded RNG makes every deal predictable.
 */
export { SeededRng } from './testing/seeded-rng';
export { simulateBots, type SimulationOptions, type SimulationReport } from './testing/simulate';
export {
  simulateTarneebBots,
  type TarneebSimulationOptions,
  type TarneebSimulationReport,
} from './testing/simulate-tarneeb';
