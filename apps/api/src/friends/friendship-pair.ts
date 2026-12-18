/** The two user ids of a `Friendship` row, in the order its CHECK constraint requires. */
export interface FriendshipPair {
  userAId: string;
  userBId: string;
}

/**
 * Orders two user ids the way the `Friendship_ordered_pair_check` constraint expects
 * (`userAId < userBId`), so (A, B) and (B, A) map to the same row and one primary key covers both
 * directions. Postgres compares UUIDs byte-wise, which for the canonical lower-case hex form is
 * the same as comparing the strings.
 *
 * @throws Error when both ids are the same user: nobody can befriend themselves.
 */
export function friendshipPair(userId: string, otherUserId: string): FriendshipPair {
  const a = userId.toLowerCase();
  const b = otherUserId.toLowerCase();
  if (a === b) {
    throw new Error('A friendship needs two different users');
  }
  return a < b ? { userAId: a, userBId: b } : { userAId: b, userBId: a };
}
