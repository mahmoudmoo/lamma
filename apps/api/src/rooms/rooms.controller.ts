import { Body, Controller, Get, HttpCode, HttpStatus, Param, Post } from '@nestjs/common';

import type { CreateRoomResult, LobbyState, RoomInvite } from '@lamma/shared';

import { CurrentUser } from '../auth/decorators/current-user.decorator';
import { CreateRoomDto, JoinRoomDto, RoomIdParamDto } from './dto/rooms.dto';
import { RoomsService } from './rooms.service';

import type { AuthPrincipal } from '../auth/principal';

/**
 * Rooms over REST (LAM-58): open, read and join a lobby, and list invitations. Everything that
 * happens inside a lobby goes through the `/rooms` socket namespace. Every route needs a signed-in
 * player (global JWT guard) and validates its input with Zod (400 `VALIDATION_ERROR`).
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
  ): Promise<CreateRoomResult> {
    return this.rooms.create(principal.userId, body.gameType);
  }

  /** 200 lobby state · 404 for anyone who doesn't sit in the room. */
  @Post('rooms/join')
  @HttpCode(HttpStatus.OK)
  join(@CurrentUser() principal: AuthPrincipal, @Body() body: JoinRoomDto): Promise<LobbyState> {
    return this.rooms.joinByCode(principal.userId, body.code);
  }

  @Get('rooms/:id')
  get(
    @CurrentUser() principal: AuthPrincipal,
    @Param() params: RoomIdParamDto,
  ): Promise<LobbyState> {
    return this.rooms.get(principal.userId, params.id);
  }

  /** 200 pending invitations to lobbies that still take players, newest first. */
  @Get('invites')
  invites(@CurrentUser() principal: AuthPrincipal): Promise<RoomInvite[]> {
    return this.rooms.listInvites(principal.userId);
  }
}
