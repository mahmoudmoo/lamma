-- An email sign-up has no username until onboarding (LAM-47 / LAM-49). Postgres unique indexes
-- allow any number of NULLs, so uniqueness of chosen usernames is unchanged.
ALTER TABLE "User" ALTER COLUMN "username" DROP NOT NULL;
