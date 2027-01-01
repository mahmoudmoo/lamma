import { z } from 'zod';

/**
 * The card games a room can play, the same as the database enum. Each has its own rules file in
 * `docs/`. This is what opens a game to players; the engine's `GameType` is the same list.
 */
export const GameTypeSchema = z.enum(['ESTIMATION', 'TARNEEB', 'TRIX']);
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

/**
 * The games a client can show (LAM-74), so an app that has no table for a game is told to update
 * (`APP_UPDATE_REQUIRED`) instead of getting a room or a view it can't draw.
 *
 * - REST: the {@link SUPPORTED_GAMES_HEADER} header, comma separated (`ESTIMATION,TARNEEB`).
 * - Sockets: `games` next to `token` in the handshake's `auth`, a list of names.
 *
 * A client that says nothing can show Estimation only: that is every app installed before LAM-74.
 */
export const SUPPORTED_GAMES_HEADER = 'x-lamma-games';

/**
 * Reads what a client says it can show, from the header or the handshake. Never fails: Estimation is
 * always in the answer, and names this API does not know (a newer app's games) are left out.
 */
export function parseSupportedGames(declared: unknown): readonly GameType[] {
  const names: unknown[] =
    typeof declared === 'string'
      ? declared.split(',').map((name) => name.trim())
      : Array.isArray(declared)
        ? declared
        : [];
  return GameTypeSchema.options.filter(
    (game) => game === DEFAULT_GAME_TYPE || names.includes(game),
  );
}
