import { Injectable } from '@nestjs/common';

import { PrismaService } from '../database/prisma.service';

/** A sticker row as the API shows it. */
export interface StickerRecord {
  id: string;
  key: string | null;
  url: string | null;
  animated: boolean;
  ownerId: string | null;
}

export const STICKER_SELECT = {
  id: true,
  key: true,
  url: true,
  animated: true,
  ownerId: true,
} as const;

@Injectable()
export class StickersRepository {
  constructor(private readonly prisma: PrismaService) {}

  /** The built-in pack, in the app's order (ids are assigned in that order). */
  builtIn(): Promise<StickerRecord[]> {
    return this.prisma.sticker.findMany({
      where: { pack: { builtIn: true } },
      orderBy: { id: 'asc' },
      select: STICKER_SELECT,
    });
  }

  /** Stickers owned by any of `ownerIds`, newest first. */
  ownedBy(ownerIds: string[]): Promise<StickerRecord[]> {
    if (ownerIds.length === 0) {
      return Promise.resolve([]);
    }
    return this.prisma.sticker.findMany({
      where: { ownerId: { in: ownerIds } },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      select: STICKER_SELECT,
    });
  }

  /** The player's friends' ids. */
  async friendIds(userId: string): Promise<string[]> {
    const rows = await this.prisma.friendship.findMany({
      where: { OR: [{ userAId: userId }, { userBId: userId }] },
      select: { userAId: true, userBId: true },
    });
    return rows.map((row) => (row.userAId === userId ? row.userBId : row.userAId));
  }

  find(id: string): Promise<StickerRecord | null> {
    return this.prisma.sticker.findUnique({ where: { id }, select: STICKER_SELECT });
  }

  countOwned(ownerId: string): Promise<number> {
    return this.prisma.sticker.count({ where: { ownerId } });
  }

  create(ownerId: string, url: string, animated: boolean): Promise<StickerRecord> {
    return this.prisma.sticker.create({
      data: { ownerId, url, animated },
      select: STICKER_SELECT,
    });
  }

  /** Deletes the player's own sticker; returns it, or null when they own no such sticker. */
  async deleteOwned(ownerId: string, id: string): Promise<StickerRecord | null> {
    const sticker = await this.prisma.sticker.findFirst({
      where: { id, ownerId },
      select: STICKER_SELECT,
    });
    if (sticker === null) {
      return null;
    }
    await this.prisma.sticker.delete({ where: { id } });
    return sticker;
  }

  /** Whether any sticker still shows the file at `url` (a saved copy shares its owner's file). */
  async urlInUse(url: string): Promise<boolean> {
    return (await this.prisma.sticker.count({ where: { url } })) > 0;
  }
}
