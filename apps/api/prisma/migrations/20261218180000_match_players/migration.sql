-- LAM-62: who sat where when a match started, and the rematch window of a lobby. See the
-- MatchPlayer and Room models in schema.prisma.

-- AlterTable
ALTER TABLE "Room" ADD COLUMN     "rematchUntil" TIMESTAMPTZ(3);

-- CreateTable
CREATE TABLE "MatchPlayer" (
    "id" UUID NOT NULL,
    "matchId" UUID NOT NULL,
    "seat" SMALLINT NOT NULL,
    "userId" UUID,
    "botLevel" "BotLevel",

    CONSTRAINT "MatchPlayer_pkey" PRIMARY KEY ("id")
);

-- CreateIndex
CREATE INDEX "MatchPlayer_userId_idx" ON "MatchPlayer"("userId");

-- CreateIndex
CREATE UNIQUE INDEX "MatchPlayer_matchId_seat_key" ON "MatchPlayer"("matchId", "seat");

-- AddForeignKey
ALTER TABLE "MatchPlayer" ADD CONSTRAINT "MatchPlayer_matchId_fkey" FOREIGN KEY ("matchId") REFERENCES "Match"("id") ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE "MatchPlayer" ADD CONSTRAINT "MatchPlayer_userId_fkey" FOREIGN KEY ("userId") REFERENCES "User"("id") ON DELETE SET NULL ON UPDATE CASCADE;

-- Hand-written: integrity rules Prisma cannot model.
ALTER TABLE "MatchPlayer" ADD CONSTRAINT "MatchPlayer_seat_range_check" CHECK ("seat" BETWEEN 0 AND 3);
-- A seat is a player or a bot, never both (a deleted player leaves both empty).
ALTER TABLE "MatchPlayer" ADD CONSTRAINT "MatchPlayer_occupant_check" CHECK ("userId" IS NULL OR "botLevel" IS NULL);
