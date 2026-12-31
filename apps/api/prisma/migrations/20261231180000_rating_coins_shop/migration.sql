-- Dec 31 (Mahmoud): a rating and coins per player, earned by the place each finished Estimation
-- match ends in, and table looks bought with coins.

-- AlterTable
ALTER TABLE "MatchPlayer" ADD COLUMN     "coinsEarned" SMALLINT,
ADD COLUMN     "ratingChange" SMALLINT;

-- AlterTable
ALTER TABLE "User" ADD COLUMN     "coins" INTEGER NOT NULL DEFAULT 0,
ADD COLUMN     "rating" INTEGER NOT NULL DEFAULT 0;

-- Coins are only earned and spent, never owed.
ALTER TABLE "User" ADD CONSTRAINT "User_coins_not_negative" CHECK ("coins" >= 0);

-- CreateTable
CREATE TABLE "OwnedLook" (
    "userId" UUID NOT NULL,
    "lookId" TEXT NOT NULL,
    "boughtAt" TIMESTAMPTZ(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT "OwnedLook_pkey" PRIMARY KEY ("userId","lookId")
);

-- AddForeignKey
ALTER TABLE "OwnedLook" ADD CONSTRAINT "OwnedLook_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE CASCADE ON UPDATE CASCADE;
