import { Injectable, Logger } from '@nestjs/common';

import { FriendEvent, type Friend, type FriendRequest } from '@lamma/shared';

/**
 * Tells players about friend events in real time (`friend:request`, `friend:accepted` to the
 * player's own `user:<id>` room). Until the presence gateway exists it only logs the event (ids
 * only, no profile data): the REST answers and the lists are already correct without it.
 */
@Injectable()
export class FriendsNotifier {
  private readonly logger = new Logger(FriendsNotifier.name);

  /** Someone sent `toUserId` a request (payload direction `INCOMING`). */
  // TODO(LAM-52): emit FriendEvent.REQUEST to the `user:<toUserId>` room.
  requestReceived(toUserId: string, request: FriendRequest): void {
    this.logger.debug(`${FriendEvent.REQUEST} ${request.id} for ${toUserId} (not delivered yet)`);
  }

  /** A request `toUserId` sent was accepted; `friend` is the player who accepted. */
  // TODO(LAM-52): emit FriendEvent.ACCEPTED to the `user:<toUserId>` room.
  requestAccepted(toUserId: string, friend: Friend): void {
    this.logger.debug(
      `${FriendEvent.ACCEPTED} by ${friend.id} for ${toUserId} (not delivered yet)`,
    );
  }
}
