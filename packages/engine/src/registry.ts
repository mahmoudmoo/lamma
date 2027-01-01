import { EngineError } from './core/errors';
import { estimationGame } from './estimation/game';
import { tarneebGame } from './tarneeb/game';
import { trixGame } from './trix/game';

import type { GameDefinition, GameType } from './contract/game';

/**
 * Every game the engine can run. The type makes a {@link GameType} without a game a compile error.
 * Being here does not open a game to players: the API's request schema (`GameTypeSchema`) does.
 */
const GAMES: Readonly<Record<GameType, GameDefinition>> = Object.freeze({
  ESTIMATION: estimationGame,
  TARNEEB: tarneebGame,
  TRIX: trixGame,
});

/** Looked up through a map, so a stored string can never reach an inherited property. */
const BY_TYPE: ReadonlyMap<string, GameDefinition> = new Map(Object.entries(GAMES));

/** The games of the registry. */
export const GAME_TYPES: readonly GameType[] = Object.freeze(
  Object.values(GAMES).map((game) => game.type),
);

/** True when `value` names a game in the registry. */
export function isGameType(value: unknown): value is GameType {
  return typeof value === 'string' && BY_TYPE.has(value);
}

/**
 * The game behind a {@link GameType}.
 * @throws EngineError `UNKNOWN_GAME`, e.g. for a match saved by a newer release than this one.
 */
export function gameFor(type: GameType): GameDefinition {
  const game = BY_TYPE.get(type);
  if (game === undefined) throw new EngineError('UNKNOWN_GAME', `No such game: ${type}`);
  return game;
}
