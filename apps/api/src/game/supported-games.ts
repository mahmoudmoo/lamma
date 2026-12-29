import { ConflictException, createParamDecorator, type ExecutionContext } from '@nestjs/common';

import {
  ErrorCode,
  parseSupportedGames,
  SUPPORTED_GAMES_HEADER,
  type GameType,
} from '@lamma/shared';

import type { Request } from 'express';
import type { Socket } from 'socket.io';

/**
 * Which games the app at the other end can show (LAM-74). The app says so itself, because only it
 * knows: a header on REST, the handshake's `auth.games` on a socket. Not a security boundary; an app
 * that lies only gets a room it can't draw.
 */
export type SupportedGames = readonly GameType[];

/** What a request's app can show; Estimation only for an app that does not say. */
export function gamesOfRequest(_data: unknown, context: ExecutionContext): SupportedGames {
  const request = context.switchToHttp().getRequest<Request>();
  return parseSupportedGames(request.header(SUPPORTED_GAMES_HEADER));
}

/** Route parameter: {@link gamesOfRequest}. */
export const ClientGames = createParamDecorator(gamesOfRequest);

/** What a socket's app can show, as it said when it connected. */
export function gamesOfSocket(socket: Socket): SupportedGames {
  const auth: unknown = socket.handshake.auth;
  return parseSupportedGames(
    typeof auth === 'object' && auth !== null && 'games' in auth ? auth.games : undefined,
  );
}

/**
 * Stops an app from getting a room or a match of a game it has no table for. Call it before anything
 * changes (a seat taken, an invitation used up), and only once the caller may know the room exists.
 *
 * @throws ConflictException `APP_UPDATE_REQUIRED`
 */
export function requireGame(games: SupportedGames, gameType: GameType): void {
  if (!games.includes(gameType)) {
    throw new ConflictException({
      code: ErrorCode.APP_UPDATE_REQUIRED,
      message: 'Update the app to play this game',
    });
  }
}
