import type { Me } from '@lamma/shared';

import type { UserRecord } from './users.repository';

/**
 * The public view of the signed-in user. An explicit field list (not a spread) so a column added
 * later — or `passwordHash` — can never leak into a response by accident.
 */
export function toMe(user: UserRecord): Me {
  return {
    id: user.id,
    email: user.email,
    username: user.username,
    displayName: user.displayName,
    avatarUrl: user.avatarUrl,
    needsOnboarding: user.username === null,
  };
}
