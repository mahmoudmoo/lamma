-- LAM-68: the house rules a player's new rooms start with (null: the standard rules).
ALTER TABLE "User" ADD COLUMN "defaultRuleConfig" JSONB;
