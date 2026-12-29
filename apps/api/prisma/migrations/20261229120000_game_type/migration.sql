-- LAM-71: which game a room and a match play. Every existing row is an Estimation one, and the
-- default keeps the previous API version working while it still runs: it inserts without the column.
-- A constant default is stored in the catalog, so no table is rewritten.

-- CreateEnum
CREATE TYPE "GameType" AS ENUM ('ESTIMATION');

-- AlterTable
ALTER TABLE "Room" ADD COLUMN     "gameType" "GameType" NOT NULL DEFAULT 'ESTIMATION';

-- AlterTable
ALTER TABLE "Match" ADD COLUMN     "gameType" "GameType" NOT NULL DEFAULT 'ESTIMATION';
