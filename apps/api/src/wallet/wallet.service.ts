import { ConflictException, Injectable, NotFoundException } from '@nestjs/common';

import { ErrorCode, FREE_LOOK, LOOK_PRICES, type Wallet } from '@lamma/shared';

import { PrismaService } from '../database/prisma.service';

/**
 * A player's rating, coins and table looks (Dec 31). Coins are earned only by playing (see
 * `MatchRepository.finish`) and spent only here; nothing is ever bought with money.
 */
@Injectable()
export class WalletService {
  constructor(private readonly prisma: PrismaService) {}

  async wallet(userId: string): Promise<Wallet> {
    const user = await this.prisma.user.findUniqueOrThrow({
      where: { id: userId },
      select: { rating: true, coins: true, ownedLooks: { select: { lookId: true } } },
    });
    return toWallet(user);
  }

  /**
   * Buys a table look with coins, once. Buying a look the player already owns changes nothing.
   *
   * @throws NotFoundException for a look the shop does not sell (the free one included).
   * @throws ConflictException `NOT_ENOUGH_COINS` when the player has fewer coins than its price.
   */
  async buyLook(userId: string, lookId: string): Promise<Wallet> {
    const price = new Map(Object.entries(LOOK_PRICES)).get(lookId);
    if (price === undefined) {
      throw new NotFoundException({ code: ErrorCode.NOT_FOUND, message: 'No such look for sale' });
    }
    return this.prisma.$transaction(async (tx) => {
      // One purchase at a time per player: the row lock keeps two taps from spending twice.
      await tx.$queryRaw`SELECT id FROM "User" WHERE id = ${userId}::uuid FOR UPDATE`;
      const owned = await tx.ownedLook.findUnique({
        where: { userId_lookId: { userId, lookId } },
        select: { lookId: true },
      });
      if (owned === null) {
        const { count } = await tx.user.updateMany({
          where: { id: userId, coins: { gte: price } },
          data: { coins: { decrement: price } },
        });
        if (count === 0) {
          throw new ConflictException({
            code: ErrorCode.NOT_ENOUGH_COINS,
            message: 'Not enough coins for this look',
          });
        }
        await tx.ownedLook.create({ data: { userId, lookId } });
      }
      const user = await tx.user.findUniqueOrThrow({
        where: { id: userId },
        select: { rating: true, coins: true, ownedLooks: { select: { lookId: true } } },
      });
      return toWallet(user);
    });
  }
}

function toWallet(user: {
  rating: number;
  coins: number;
  ownedLooks: { lookId: string }[];
}): Wallet {
  return {
    rating: user.rating,
    coins: user.coins,
    looks: [FREE_LOOK, ...user.ownedLooks.map((owned) => owned.lookId).sort()],
  };
}
