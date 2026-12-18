-- LAM-49: a username can be changed once per 30 days. NULL = never changed (the first pick during
-- onboarding does not start the cooldown).
ALTER TABLE "User" ADD COLUMN "usernameChangedAt" TIMESTAMPTZ(3);
