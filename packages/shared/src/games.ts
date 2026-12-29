import { z } from 'zod';

/**
 * The card games a room can play, mirrored from the engine's `GameType` and the database enum. Each
 * has its own rules file in `docs/`.
 */
export const GameTypeSchema = z.enum(['ESTIMATION']);
export type GameType = z.infer<typeof GameTypeSchema>;

/**
 * The game of a request that names none. Apps installed before LAM-71 never send `gameType`, so this
 * stays Estimation whatever games are added.
 */
export const DEFAULT_GAME_TYPE: GameType = 'ESTIMATION';

/** `gameType` as a request may send it: an unknown game is refused, a missing one is Estimation. */
export const RequestedGameTypeSchema = GameTypeSchema.default(DEFAULT_GAME_TYPE);

/** `?gameType=…` of the rules routes. */
export const GameTypeQuerySchema = z.object({ gameType: RequestedGameTypeSchema });
export type GameTypeQuery = z.infer<typeof GameTypeQuerySchema>;
