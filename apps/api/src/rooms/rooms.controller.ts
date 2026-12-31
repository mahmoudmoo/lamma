import { Body, Controller, Get, HttpCode, HttpStatus, Param, Post } from '@nestjs/common';

import type { CreateRoomResult, LobbyState, MyRoom, RoomInvite } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { ClientGames, type SupportedGames } from '../game/supported-games';
import { CreateRoomDto, JoinRoomDto, RoomIdParamDto } from './dto/rooms.dto';
import { RoomsService } from './rooms.service';

import type { AuthPrincipal } from '../auth/principal';

/**
 * Rooms over REST (LAM-58): open, read and join a lobby, and list invitations. Everything that
 * happens inside a lobby goes through the `/rooms` socket namespace. Every route needs a signed-in
 * player (global JWT guard) and validates its input with Zod (400 `VALIDATION_ERROR`).
 *
 * An app that can't show the room's game (see {@link ClientGames}) gets 409 `APP_UPDATE_REQUIRED`
 * from every route that would hand it that room.
 */
@Controller()
export class RoomsController {
  constructor(private readonly rooms: RoomsService) {}

  /**
   * 201 `{ id, code }` with the caller as host in seat 0 · 400 unknown game · 403 no username ·
   * 409 ALREADY_IN_ROOM. Without a `gameType`, or without a body, the room plays Estimation.
   */
  @Post('rooms')
  create(
    @CurrentUser() principal: AuthPrincipal,
    @Body() body: CreateRoomDto,
    @ClientGames() games: SupportedGames,
  ): Promise<CreateRoomResult> {
    return this.rooms.create(principal.userId, body.gameType, games);
  }

  /** 200 lobby state · 404 unknown code · 409 full, started, or already in a room. */
  @Post('rooms/join')
  @HttpCode(HttpStatus.OK)
  join(
    @CurrentUser() principal: AuthPrincipal,
    @Body() body: JoinRoomDto,
    @ClientGames() games: SupportedGames,
  ): Promise<LobbyState> {
    return this.rooms.joinByCode(principal.userId, body.code, games);
  }

  /** 200 `{ room }`: the open room the caller sits in, to go back to it; `room` null when none. */
  @Get('rooms/mine')
  mine(@CurrentUser() principal: AuthPrincipal): Promise<MyRoom> {
    return this.rooms.mine(principal.userId);
  }

  /** 200 lobby state · 404 for anyone who doesn't sit in the room. */
  @Get('rooms/:id')
  get(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: RoomIdParamDto,
    @ClientGames() games: SupportedGames,
  ): Promise<LobbyState> {
    return this.rooms.get(principal.userId, params.id, games);
  }

  /** 200 pending invitations to lobbies that still take players, newest first. */
  @Get('invites')
  invites(@CurrentUser() principal: AuthPrincipal): Promise<RoomInvite[]> {
    return this.rooms.listInvites(principal.userId);
  }
}
