import { z } from 'zod';

/** Username rules (LAM-49): 3-20 characters of `[a-z0-9_.]`, no leading or trailing dot. */
export const USERNAME_MIN_LENGTH = 3;
export const USERNAME_MAX_LENGTH = 20;

/** A player may change their username at most once per this many days. */
export const USERNAME_CHANGE_COOLDOWN_DAYS = 30;

export const DISPLAY_NAME_MAX_LENGTH = 40;

/**
 * Names nobody may take: they would let a player pass as the product or as a bot seat.
 * Compared after the username is lower-cased.
 */
export const RESERVED_USERNAMES: readonly string[] = [
  'admin',
  'administrator',
  'bot',
  'bots',
  'lamma',
  'moderator',
  'mod',
  'official',
  'root',
  'staff',
  'support',
  'system',
  'help',
  'null',
  'undefined',
];

/** Flat character class (no nested quantifiers: nothing to backtrack on); dots are checked apart. */
const USERNAME_PATTERN = /^[a-z0-9_.]+$/;

/**
 * Trims and lower-cases before validating, so "Mahmoud_10 " and "mahmoud_10" are one name (the
 * column is `citext` as a second line of defence).
 */
const normalizedUsername = z.string().trim().toLowerCase();

/** A well-formed username (reserved names pass: use {@link isReservedUsername}). */
export const UsernameSchema = normalizedUsername
  .min(USERNAME_MIN_LENGTH)
  .max(USERNAME_MAX_LENGTH)
  .regex(USERNAME_PATTERN, 'Use letters, digits, "_" and "."')
  .refine((value) => !value.startsWith('.') && !value.endsWith('.'), {
    error: 'No leading or trailing dot',
  });

export function isReservedUsername(username: string): boolean {
  return RESERVED_USERNAMES.includes(username.toLowerCase());
}

/** `GET /users/username-available?u=` query. Malformed names are answered, not rejected. */
export const UsernameAvailabilityQuerySchema = z.object({ u: z.string().max(100) });
export type UsernameAvailabilityQuery = z.infer<typeof UsernameAvailabilityQuerySchema>;

export const UsernameUnavailableReason = {
  TAKEN: 'TAKEN',
  RESERVED: 'RESERVED',
  INVALID: 'INVALID',
} as const;
export type UsernameUnavailableReason =
  (typeof UsernameUnavailableReason)[keyof typeof UsernameUnavailableReason];

export const UsernameAvailabilitySchema = z.object({
  available: z.boolean(),
  reason: z.enum(['TAKEN', 'RESERVED', 'INVALID']).optional(),
});
export type UsernameAvailability = z.infer<typeof UsernameAvailabilitySchema>;

/** `PUT /me/profile` body. */
export const UpdateProfileBodySchema = z.object({
  username: UsernameSchema.refine((value) => !isReservedUsername(value), {
    error: 'This username is reserved',
  }),
  displayName: z.string().trim().min(1).max(DISPLAY_NAME_MAX_LENGTH),
});
export type UpdateProfileBody = z.infer<typeof UpdateProfileBodySchema>;
