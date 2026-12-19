import { BUILT_IN_PACK_KEY, BUILT_IN_STICKERS } from '@lamma/shared';

import { nextSequence } from './sequence';

import type {
  ChatMessage,
  Prisma,
  PrismaClient,
  Sticker,
  StickerPack,
} from '../../src/generated/prisma/client';

export function createChatMessage(
  prisma: PrismaClient,
  roomId: string,
  userId: string,
  overrides: Partial<Prisma.ChatMessageUncheckedCreateInput> = {},
): Promise<ChatMessage> {
  return prisma.chatMessage.create({
    data: { roomId, userId, body: `Message ${nextSequence()}`, ...overrides },
  });
}

export function createStickerPack(
  prisma: PrismaClient,
  overrides: Partial<Prisma.StickerPackUncheckedCreateInput> = {},
): Promise<StickerPack> {
  const n = nextSequence();
  return prisma.stickerPack.create({
    data: {
      key: `pack-${n}`,
      nameEn: `Pack ${n}`,
      nameAr: `حزمة ${n}`,
      builtIn: true,
      ...overrides,
    },
  });
}

/** A sticker from a pack, or a user's custom one: pass exactly one of `packId` / `ownerId`. */
export function createSticker(
  prisma: PrismaClient,
  source: { packId: string } | { ownerId: string },
  overrides: Partial<Prisma.StickerUncheckedCreateInput> = {},
): Promise<Sticker> {
  return prisma.sticker.create({
    data: {
      url: `https://blob.test.example/stickers/${nextSequence()}.webp`,
      ...source,
      ...overrides,
    },
  });
}

/**
 * The built-in pack as the LAM-65 migration seeds it. Every test starts from an empty database,
 * so a test that needs the pack puts it back with this.
 */
export async function seedBuiltInStickers(prisma: PrismaClient): Promise<void> {
  const pack = await prisma.stickerPack.create({
    data: { key: BUILT_IN_PACK_KEY, nameEn: 'Lamma jokes', nameAr: 'قفشات لمّة', builtIn: true },
  });
  await prisma.sticker.createMany({
    data: BUILT_IN_STICKERS.map(({ id, key }) => ({ id, key, packId: pack.id })),
  });
}
