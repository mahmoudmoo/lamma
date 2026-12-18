# Lamma — Architecture

How the pieces fit together. The rules every change follows are in
[ENGINEERING.md](ENGINEERING.md); this document records the shape of the system as it is built.

## Data model

PostgreSQL 16 through Prisma 7 (`pg` driver adapter). The schema is
[`apps/api/prisma/schema.prisma`](../apps/api/prisma/schema.prisma); migrations are committed under
`apps/api/prisma/migrations` and applied with `prisma migrate deploy` locally (`pnpm db:migrate`),
in the integration tests and in production.

```mermaid
erDiagram
    User ||--o{ AuthIdentity : "signs in with"
    User ||--o{ RefreshToken : "holds"
    User ||--o{ FriendRequest : "sends (fromId)"
    User ||--o{ FriendRequest : "receives (toId)"
    User ||--o{ Friendship : "userA (smaller id)"
    User ||--o{ Friendship : "userB (larger id)"
    User ||--o{ Room : "hosts"
    User |o--o{ RoomSeat : "sits in"
    User ||--o{ ChatMessage : "writes"
    User |o--o{ Sticker : "owns (custom)"
    Room ||--|{ RoomSeat : "has 4 seats"
    Room ||--o{ Match : "plays"
    Room ||--o{ ChatMessage : "contains"
    Room |o--o{ Sticker : "shares (group)"
    Match ||--o{ Round : "consists of"
    Match ||--o| GameSnapshot : "live state"
    StickerPack |o--o{ Sticker : "contains (built-in)"

    User {
        uuid id PK
        citext email UK "nullable"
        text passwordHash "argon2id, nullable"
        citext username UK "case-insensitive"
        text displayName
        text avatarUrl "nullable"
        timestamptz createdAt
    }
    AuthIdentity {
        uuid id PK
        text provider "UK with subject"
        text subject
        uuid userId FK
    }
    RefreshToken {
        uuid id PK
        text tokenHash UK "sha256, never the token"
        uuid familyId "reuse revokes the family"
        uuid userId FK
        timestamptz expiresAt
        timestamptz revokedAt "nullable"
    }
    FriendRequest {
        uuid id PK
        uuid fromId FK "UK with toId"
        uuid toId FK
        enum status "PENDING ACCEPTED DECLINED"
    }
    Friendship {
        uuid userAId PK "CHECK userAId < userBId"
        uuid userBId PK
        timestamptz createdAt
    }
    Room {
        uuid id PK
        text code UK "invite code"
        uuid hostId FK
        enum status "LOBBY PLAYING CLOSED"
        jsonb ruleConfig
    }
    RoomSeat {
        uuid id PK
        uuid roomId FK "UK with seat, UK with userId"
        smallint seat "CHECK 0-3"
        uuid userId FK "nullable"
        boolean isBot
        enum botLevel "nullable"
        boolean ready
    }
    Match {
        uuid id PK
        uuid roomId FK
        timestamptz startedAt
        timestamptz endedAt "nullable"
        jsonb finalScores "nullable"
    }
    Round {
        uuid id PK
        uuid matchId FK "UK with number"
        smallint number "CHECK >= 1"
        smallint dealer "CHECK 0-3"
        text commitment "sha256(deck + salt)"
        jsonb revealedDeck "after the round"
        text revealedSalt "after the round"
        jsonb call_estimates_tricks_scores
    }
    GameSnapshot {
        uuid id PK
        uuid matchId FK,UK
        jsonb state
        int version "optimistic concurrency"
    }
    ChatMessage {
        uuid id PK
        uuid roomId FK
        uuid userId FK
        text body
        timestamptz createdAt
    }
    StickerPack {
        uuid id PK
        text key UK
        text nameEn
        text nameAr
        boolean builtIn
    }
    Sticker {
        uuid id PK
        uuid packId FK "CHECK exactly one of packId, ownerId"
        uuid ownerId FK
        uuid groupRoomId FK "nullable"
        text url
    }
```

### Guarantees held by the database

The API validates everything first, but the rules that protect integrity under concurrency are
enforced by Postgres itself, so two racing requests can never break them. Each one has an
integration test in `apps/api/test/database/constraints.int-spec.ts`.

| Rule                                                       | How                                                                                     |
| ---------------------------------------------------------- | --------------------------------------------------------------------------------------- |
| Usernames and emails unique regardless of case             | `citext` columns with unique indexes                                                    |
| Username prefix search is indexed                          | `lower(username) text_pattern_ops` btree, used by `lower(username::text) LIKE 'mah%'`   |
| A friendship exists once, in either direction              | stored smaller id first (`CHECK userAId < userBId`) under a primary key on the pair     |
| One friend request per sender and receiver, none to self   | unique `(fromId, toId)` + `CHECK fromId <> toId`                                        |
| Four seats; one occupant per seat; one seat per user/room  | `CHECK seat BETWEEN 0 AND 3`, unique `(roomId, seat)`, unique `(roomId, userId)`        |
| A seat is empty, a human or a bot (never both)             | `RoomSeat_occupant_check`                                                               |
| One live snapshot per match; stale writes are detected     | unique `matchId`; `GameSnapshotRepository.save` updates only `WHERE version = expected` |
| A sticker comes from a built-in pack or a user, never both | `CHECK (packId IS NULL) <> (ownerId IS NULL)`                                           |

CHECK constraints and the expression index are hand-written at the end of the init migration
(Prisma's schema language cannot express them); Prisma ignores both when diffing, so later
`migrate dev` runs keep them.

### Why these shapes

- **Live games are snapshotted, finished rounds are history.** The server holds each game in memory
  and writes `GameSnapshot.state` after every move (Standards §9), so a restart restores every
  game. `Round` keeps the public record of each finished round: the commitment published before
  bidding and the deck and salt revealed after it, so anyone can verify the deal (Standards §10).
  Hands are never stored outside the snapshot, and snapshots are never sent to clients.
- **Optimistic concurrency on snapshots.** Writes almost never collide on a single instance; when
  they do (a move racing a turn-timeout bot move), the stale writer gets a
  `SnapshotVersionConflictError` and must reload instead of overwriting a newer state.
- **Friendships are undirected rows; requests are directed.** Storing a friendship once keeps "are
  A and B friends?" a single primary-key lookup. A reverse friend request (B → A while A → B is
  pending) is resolved by the friends service accepting the existing request.
- **Refresh tokens are stored hashed** with a family id, so a stolen database never yields usable
  tokens and reuse of a rotated token can revoke the whole sign-in (Standards §10).

## Local databases and tests

- `pnpm db:up` starts `db` from [`docker-compose.yml`](../docker-compose.yml) (port 5442, named
  volume); `pnpm db:migrate` and `pnpm db:seed` prepare it. The seed is idempotent and writes four
  demo users (no passwords), their friendships and the built-in sticker pack placeholder.
- The integration suite starts one throwaway `postgres:16` with Testcontainers per run and migrates
  it with `prisma migrate deploy` (`apps/api/test/global-setup.ts`). Every test starts from empty
  tables (`useTestDatabase()` in `apps/api/test/db.ts`); rows come from the factories in
  `apps/api/test/factories`. Set `TEST_DATABASE_URL` to use the compose `db-test` (port 5443)
  instead.

## Friends API (LAM-51)

Every route needs a signed-in player (`Authorization: Bearer`, 401 otherwise) and validates its
input with the Zod schemas in `packages/shared/src/friends.ts` (400 `VALIDATION_ERROR`). The acting
player always comes from the access token; ids in paths and bodies only name the other player.

| Method | Path                           | Body / query                                      | Result                                                                                                                                                                                                                                                                               |
| ------ | ------------------------------ | ------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| GET    | `/users/search`                | `?q=` username prefix, 2-20 chars of `[a-z0-9_.]` | 200 up to 20 `{ id, username, displayName, avatarUrl, relation }`, alphabetical, never yourself or players still onboarding · 429 `RATE_LIMITED` past 30 searches/min/player                                                                                                         |
| POST   | `/friend-requests`             | `{ toUserId }`                                    | 201 `{ status: 'PENDING', request }` · 200 `{ status: 'ACCEPTED', friend }` when they had already asked you · 400 `CANNOT_BEFRIEND_SELF` · 403 while you have no username · 404 unknown player · 409 `ALREADY_FRIENDS` / `REQUEST_EXISTS` / `TOO_MANY_PENDING_REQUESTS` (50 pending) |
| GET    | `/friend-requests`             | `?box=incoming\|outgoing`                         | 200 pending requests `{ id, direction, user, createdAt }`, newest first                                                                                                                                                                                                              |
| POST   | `/friend-requests/:id/accept`  |                                                   | 200 the new friend · 404 unless it is a pending request sent to you                                                                                                                                                                                                                  |
| POST   | `/friend-requests/:id/decline` |                                                   | 204 · 404 as above                                                                                                                                                                                                                                                                   |
| DELETE | `/friend-requests/:id`         |                                                   | 204 cancels your pending request · 404 for anyone else's                                                                                                                                                                                                                             |
| GET    | `/friends`                     |                                                   | 200 `{ id, username, displayName, avatarUrl, since, presence }`, alphabetical                                                                                                                                                                                                        |
| DELETE | `/friends/:userId`             |                                                   | 204 · 404 when not friends                                                                                                                                                                                                                                                           |

- `relation` is `NONE`, `FRIEND`, `REQUEST_SENT` (you asked them) or `REQUEST_RECEIVED` (they asked
  you). `presence` reads `OFFLINE` until the presence gateway fills it (LAM-52).
- A declined request may be sent again: the `(fromId, toId)` row is re-opened with a fresh date.
- Every write on a pair of players runs in one transaction under a Postgres advisory lock on the
  ordered pair, so crossed requests sent at the same moment become exactly one friendship.
- Socket events, delivered to the player's `user:<id>` room once LAM-52 wires presence (logged only
  until then): `friend:request` (payload: the request, direction `INCOMING`) to the receiver, and
  `friend:accepted` (payload: the friend who accepted) to the original sender.
