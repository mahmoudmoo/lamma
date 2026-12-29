-- LAM-74: rooms and matches can play Tarneeb, and a player can save default rules for it.
--
-- Only adds, so the previous API version keeps working while it still runs: it never writes the new
-- value and does not read the new column. Neither statement rewrites a table or touches a row.
--
-- PostgreSQL can't use a new enum value in the transaction that adds it, and a migration may run as
-- one. Nothing here uses 'TARNEEB' (no default, no UPDATE); keep it that way.

-- AlterEnum
ALTER TYPE "GameType" ADD VALUE 'TARNEEB';

-- AlterTable
ALTER TABLE "User" ADD COLUMN     "defaultTarneebRules" JSONB;
