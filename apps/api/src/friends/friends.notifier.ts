import { Injectable } from '@nestjs/common';

import { FriendEvent, type Friend, type FriendRequest } from '@lamma/shared';

import { PresenceService } from '../presence/presence.service';

/**
 * Tells players about friend events in real time: `friend:request` and `friend:accepted` go to
 * every main-namespace connection of the player they are for, and to nobody else.
 */
@Injectable()
export class FriendsNotifier {
  constructor(private readonly presence: PresenceService) {}

  /** Someone sent `toUserId` a request (payload direction `INCOMING`). */
  requestReceived(toUserId: string, request: FriendRequest): void {
    this.presence.emitToUser(toUserId, FriendEvent.REQUEST, request);
  }

  /** A request `toUserId` sent was accepted; `friend` is the player who accepted. */
  requestAccepted(toUserId: string, friend: Friend): void {
    this.presence.emitToUser(toUserId, FriendEvent.ACCEPTED, friend);
  }
}
