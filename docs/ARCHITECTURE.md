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
    Room ||--o{ RoomInvite : "invites to"
    User ||--o{ RoomInvite : "invites (fromId)"
    User ||--o{ RoomInvite : "is invited (toId)"
    Room ||--o{ Match : "plays"
    Room ||--o{ ChatMessage : "contains"
    Room |o--o{ Sticker : "shares (group)"
    Match ||--|{ MatchPlayer : "seats 4"
    User |o--o{ MatchPlayer : "played in"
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
        jsonb defaultRuleConfig "nullable: house rules for new Estimation rooms"
        jsonb defaultTarneebRules "nullable: the same for new Tarneeb rooms"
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
        enum gameType "default ESTIMATION"
        jsonb ruleConfig "of its game"
        timestamptz rematchUntil "nullable"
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
    RoomInvite {
        uuid id PK
        uuid roomId FK "UK with toId"
        uuid fromId FK
        uuid toId FK
        timestamptz createdAt
    }
    Match {
        uuid id PK
        uuid roomId FK
        enum gameType "the room's, default ESTIMATION"
        timestamptz startedAt
        timestamptz endedAt "nullable"
        jsonb finalScores "nullable"
    }
    MatchPlayer {
        uuid id PK
        uuid matchId FK "UK with seat"
        smallint seat "CHECK 0-3"
        uuid userId FK "nullable, SET NULL"
        enum botLevel "nullable"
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
| A match's seats: 0 to 3, once each, a human or a bot       | unique `(matchId, seat)`, `CHECK seat BETWEEN 0 AND 3`, `CHECK userId or botLevel null` |
| One pending invitation per room and player                 | unique `(roomId, toId)`; a new invite refreshes the row                                 |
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
  you). `presence` is the friend's live status (see Presence below).
- A declined request may be sent again: the `(fromId, toId)` row is re-opened with a fresh date.
- Every write on a pair of players runs in one transaction under a Postgres advisory lock on the
  ordered pair, so crossed requests sent at the same moment become exactly one friendship.
- Socket events on the main namespace, to the player's own `user:<id>` channel only:
  `friend:request` (payload: the request, direction `INCOMING`) to the receiver, and
  `friend:accepted` (payload: the friend who accepted, with their presence) to the original sender.

## Rooms and lobby (LAM-58)

A host opens a room, invites friends or shares its code, everyone takes a seat, empty seats get
bots, and the host starts the match. A player sits in at most one open room (lobby or match). The
lobby lives in Postgres (`Room` + its four `RoomSeat` rows + `RoomInvite`), so a restart loses
nothing. Contract: `packages/shared/src/rooms.ts`.

| Method | Path          | Body            | Result                                                                                                                                  |
| ------ | ------------- | --------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| POST   | `/rooms`      | `{ gameType? }` | 201 `{ id, code }`, host ready in seat 0 · 400 unknown game · 403 no username yet · 409 `ALREADY_IN_ROOM`                               |
| GET    | `/rooms/:id`  |                 | 200 lobby state · 404 for anyone not seated (room ids can't be probed)                                                                  |
| POST   | `/rooms/join` | `{ code }`      | 200 lobby state, first empty seat else a bot's · 404 unknown code or closed room · 409 `ROOM_FULL` / `ROOM_STARTED` / `ALREADY_IN_ROOM` |
| GET    | `/invites`    |                 | 200 `{ roomId, gameType, from, createdAt }` to lobbies that still take players, newest first                                            |

### Which game a room plays (LAM-71)

- `Room.gameType` is fixed when the room opens. Every match copies it to `Match.gameType`, a rematch
  included, and that is what starts, restores and reads the match.
- `gameType` is in the lobby view, invites, `match:view`, history items and match details, always.
- Requests may leave it out: that means Estimation, whatever games are added later, because apps
  installed before LAM-71 never send it (they open a room with no body at all).
- The contracts are in `packages/shared/src/games.ts`: `ESTIMATION` and `TARNEEB` (LAM-74). The app
  offers both in every build (LAM-76), each with its own card on Home.
- In the app, `features/match/presentation` is the table every game shares: seats, hand, trick,
  clock, voice, chat, stickers, reconnecting, scores, the strip of earlier rounds and results frame. A
  game adds its own parts by implementing `TableGame` in its folder (`estimation/`, `tarneeb/`), with
  its views in `domain/<game>_models.dart`; `tableGameOf` picks it from the match's `gameType`.
- The table reads its colours from the `TableLook` around it (`features/looks`, LAM-78): a background
  painter, a card back and the colours of seats, chips and accents. The player's choice is kept on the
  device and never sent to the server. A look's background is painted once per size into an image, so
  moves and clock ticks do not repaint it. The classic felt is the default, also when the saved look is
  one this version does not know.
- The table has no screen between rounds (LAM-81, `presentation/live`): every seat has its score, and
  the strip pulled down from the top has the earlier rounds, the last deal's check and the rules. A game says what its scores are by implementing `LiveScores`. `ScoreCount` is the only
  part that moves a total, so later animations wrap it.
- Cards move on that table (LAM-82, `presentation/live/motion`): the deal, a played card, and a trick
  gathering to its winner. The server's view is always laid out at once, and a movement only changes
  where a card is **painted** (`MovingCard`), so taps, screen readers and layout never wait for one, and
  cutting it (`TableMotion.cut`) leaves the right cards. Only a view that arrived live, exactly one
  version after the last, moves anything (`TableState.live`): a rejoin, a reconnect or a hidden app shows
  its end state. A touch ends a running deal, a newer move ends an older one, and reduced motion shows
  none.
- The big moments follow the same rules (LAM-83). A trump that cuts a trick opens a gold ring, painted
  under the seats and the cards, and shakes the other cards (`TrumpCut`, one flash at a time). When the
  table sees the match end, `MatchEnd` pops the title, counts the totals (`FinalScore`) and drops paper
  for the winners. The paper is painted behind the results and stays clear of what stands straight on
  the table (`PaperClear`). A finished match opened later shows its results at once.
- The last trick of a match is seen before its results (LAM-85). The server ends the match with its last
  card, and the view it sends still has that trick, so `TableScreen` keeps the table for
  `LiveTrick.last` (1.8 s) when the end arrived live, then opens the results. Only the app waits. A
  rejoin, a reconnect, a hidden app and a match that ended without a last trick skip it.
- Home is a dark table with one card per game, made from `GameType.values`; a tap opens a room of that
  game without asking (LAM-80).
- The app always starts on the splash, which hides the address it was opened on. The router keeps that
  address when it is a room or a match, and goes there once the player's session is restored, so a
  browser refresh in a match returns to its table (LAM-84), or to its history when it ended meanwhile.
  Every other address starts at Home.

### Which games an app can show (LAM-74)

An app installed before Tarneeb has no table for it, and reading a Tarneeb view would break it. So
an app **declares** its games, and one that declares nothing (every app installed before LAM-74) can
show Estimation only:

- REST: the header `x-lamma-games: ESTIMATION,TARNEEB`.
- Sockets: `auth: { token, games: ['ESTIMATION', 'TARNEEB'] }` in the handshake.

A declared game list says what matters directly; a version number would need a table of which
version, on which platform, got which game. Names the server doesn't know are ignored, so a newer app
can declare a game before the API has it.

What an app can't show is refused with `APP_UPDATE_REQUIRED` (409, or the same code in the ack),
before anything changes: `POST /rooms`, `POST /rooms/join`, `GET /rooms/:id`, `room:join`,
accepting with `room:invite:respond` (the invitation stays, to accept after the update),
`match:join` and `GET /matches/:id`. Someone who may not know the room or match exists still gets
the 404. Leaving, declining, the list of invitations and the list of finished matches work for every
app: their shape is the same in every game.

This is about compatibility, not security: an app that declares a game it lacks only breaks itself.

Codes are 6 characters from `ABCDEFGHJKMNPQRSTUVWXYZ23456789` (no 0/O, 1/I/L), drawn with
`crypto.randomInt`, and typed case-insensitively.

### Socket namespace `/rooms`

The handshake checks the access token (LammaIoAdapter) and `WsAuthGuard` re-checks it on every
event. Every client event is Zod-validated and answered with an ack
`{ ok: true, state? } | { ok: false, error: { code, message } }`; a failure reaches only the caller.

| Client → server       | Payload              | Who                                                                     |
| --------------------- | -------------------- | ----------------------------------------------------------------------- |
| `room:join`           | `{ roomId }`         | a member: subscribes this connection to the room and returns its lobby  |
| `room:invite`         | `{ userIds[] }`      | any member, friends only (403 `NOT_FRIENDS`, nobody invited), max 10    |
| `room:invite:respond` | `{ roomId, accept }` | the invitee: accepting seats them like a code would and subscribes them |
| `room:sit`            | `{ seat }`           | a member, to an empty seat (409 `SEAT_TAKEN`)                           |
| `room:addBot`         | `{ seat, level? }`   | host, empty seat, `EASY` or `NORMAL` (default)                          |
| `room:removeBot`      | `{ seat }`           | host                                                                    |
| `room:kick`           | `{ userId }`         | host, lobby only                                                        |
| `room:ready`          | `{ ready }`          | a member                                                                |
| `room:leave`          |                      | a member, lobby or match                                                |
| `room:start`          |                      | host, once every other player is ready (409 `PLAYERS_NOT_READY`)        |
| `room:rematch`        |                      | host, after a finished match: same table again (see Rematch below)      |
| `room:setRules`       | `{ ruleConfig }`     | host, lobby only: the room's house rules (see House rules below)        |

| Server → client   | To                 | Payload                                 |
| ----------------- | ------------------ | --------------------------------------- |
| `room:state`      | the room's members | the full lobby view                     |
| `invite:received` | the invitee        | `{ roomId, gameType, from, createdAt }` |
| `room:kicked`     | the kicked player  | `{ roomId }`                            |
| `room:replaced`   | a replaced player  | `{ roomId }`                            |
| `room:closed`     | the room's members | `{ roomId }`                            |
| `match:starting`  | the room's members | `{ roomId, matchId }`                   |

Lobby events (`room:sit` … `room:start`, `room:setRules`, `room:invite`) act on the caller's own open room, so their
payloads carry no room id. Every connection joins its player's `user:<id>` channel on connect; it
joins `room:<id>` only after `room:join` passed the member check, and leaves it when the player
leaves or is kicked. So only members ever hear a room's events.

### Rules

- Join takes the first empty seat, else replaces a bot; the joiner starts not ready. The host is
  always ready.
- Start fills empty seats with `NORMAL` bots, opens a `Match` with its four `MatchPlayer` rows
  (who sat where, kept for the history), sets the room `PLAYING`, drops open invitations, then sends `room:state` followed by `match:starting`, and hands the table to the
  match runtime (see Live match below).
- Leave in the lobby empties the seat; during a match a `NORMAL` bot takes the seat over. A leaving
  host passes the room to the player in the lowest seat (made ready in the lobby). When the last
  player leaves, the room is `CLOSED` and its members, the leaver included, hear `room:closed`.
- Every change runs in one transaction behind Postgres advisory locks: the player's lock first when
  they create or join (one open room each), then the room's lock. Nothing takes a player lock after
  a room lock, so the order can't deadlock. Events go out only after the commit.
- Creating, joining, being kicked, starting and leaving re-read the players' presence, so friends
  see `IN_ROOM`, `IN_MATCH` and `ONLINE` follow the lobby.

```mermaid
sequenceDiagram
    autonumber
    participant H as Host app
    participant G as Guest app
    participant API as REST
    participant WS as /rooms gateway
    participant DB as Postgres

    H->>API: POST /rooms
    API->>DB: lock player, create Room + 4 seats
    API-->>H: 201 { id, code }
    H->>WS: room:join { roomId }
    WS->>DB: member check
    WS-->>H: ack { ok, state }

    H->>WS: room:invite { userIds: [guest] }
    WS->>DB: friends check, upsert RoomInvite
    WS-->>H: ack { ok }
    WS-->>G: invite:received { roomId, from }

    G->>WS: room:invite:respond { roomId, accept: true }
    WS->>DB: lock player, lock room, seat guest, drop invite
    WS-->>G: ack { ok, state }
    WS-->>H: room:state
    WS-->>G: room:state

    G->>WS: room:ready { ready: true }
    WS-->>H: room:state
    WS-->>G: room:state

    H->>WS: room:start
    WS->>DB: lock room, check ready, fill bots, create Match, PLAYING
    WS-->>H: ack { ok, state }
    WS-->>H: room:state, then match:starting { matchId }
    WS-->>G: room:state, then match:starting { matchId }
```

## Presence (LAM-52)

The presence gateway lives on the main namespace `/`. The handshake checks the access token like
every namespace (`LammaIoAdapter`); a connection without a valid one gets `connect_error`
`UNAUTHORIZED`. Clients send nothing here: each connection joins its player's `user:<id>` channel
and listens.

| Event               | To                        | Payload                             |
| ------------------- | ------------------------- | ----------------------------------- |
| `presence:snapshot` | the new connection only   | `{ friends: [{ userId, status }] }` |
| `presence:update`   | each friend's own channel | `{ userId, status }`                |
| `friend:request`    | the receiver              | the request (Friends API above)     |
| `friend:accepted`   | the original sender       | the friend who accepted             |

- `status` is `ONLINE`, `IN_ROOM` (seated in a lobby), `IN_MATCH` (seated in a playing room) or
  `OFFLINE`.
- A player is present while any of their connections is open (phone and browser count together),
  and for 20 seconds after the last one closes, so a reconnect never flashes offline to friends.
- Friends hear an update only when the status they see changes. The friend list is read at the
  moment of each change, so only current friends hear it, and a non-friend never does.
- The activity comes from the database: read on connect (so a restart or a reconnect lands in the
  right state) and again whenever the rooms service says a player joined, left or started.
- State is held in memory. That fits the single v1 instance (Standards §9); every client reconnects
  after a restart, which rebuilds it. Scaling out needs the Socket.IO Redis adapter and a shared
  store (ADR at that point).

## Live match (LAM-59)

The server is the only one who changes a match. `MatchService` keeps one `MatchRuntime` per live
match; each runtime wraps the engine (`@lamma/engine`) and runs every move, a player's or a bot's,
through one queue, so two moves never interleave. A move is checked by the engine, saved (the
`GameSnapshot` at its next `version` and the `Round` rows, in one transaction) and only then sent
out, so nobody sees a move the server could lose. Contract: `packages/shared/src/match.ts`.

### Games behind one contract (LAM-70)

The runtime knows no game. It holds an opaque state and reaches it only through a `GameDefinition`
(`packages/engine/src/contract/game.ts`), found in the registry by `GameType` (`gameFor`).

| Folder in `packages/engine/src` | What it holds                                                                                                        |
| ------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `core/`                         | Shared by every game: cards, RNG, shuffle, commitment, `fairDeal`, trick winner, follow suit, hand and card counting |
| `contract/`                     | `GameDefinition` and its types                                                                                       |
| `estimation/`                   | Estimation: call, estimates, scoring, match, snapshot, bot, and its `estimationGame`                                 |
| `tarneeb/`                      | Tarneeb: teams, bidding, scoring, match, snapshot, bots, and its `tarneebGame`                                       |
| `registry.ts`                   | `GameType` → game                                                                                                    |

- The contract covers start, apply, legal actions, a seat's view, the next deal, turn, status, turn
  timeout, bot decision, snapshot to and from, final standings and the round log. It assumes no
  tricks, trump, caller or individual scores: `finalStandings` has one total per scoring side (a
  seat or a team) and one ranking row per seat, and a `score` log entry leaves out the call,
  estimates or tricks a game does not have.
- A bot gets a seat's **view**, never the state, so the contract itself keeps hidden cards from it.
- Types are erased in the registry, so a game checks every action, config and snapshot at run time.
- Each game owns its snapshot format and version. Estimation's is still version 1, unchanged. What
  keeps a restored deal fair (its commitment, and 52 distinct cards) is checked once, in `core`.
- **Tarneeb is open through the API** (LAM-74): rooms, matches, default rules and history take
  `TARNEEB`, from an app that says it can show it (see Which games an app can show).
- **Tarneeb's bots** (LAM-73, `tarneeb/bots`) bid the cheapest number that is enough, up to what their
  own hand plus an average partner is worth, and play for the team without seeing their partner's
  hand. `pnpm --filter @lamma/engine simulate --game tarneeb` plays seeded matches between them and
  reports how often bids are made and how long matches are; CI runs 1,000 and fails if a match drags on.
- To add a game: write its rules file, add a folder with its `GameDefinition`, extend `GameType` and
  the registry, and add its config to `contract/game.test.ts` and `apps/api/src/game/game-config.ts`
  (both fail to compile until you do). Then extend `GameTypeSchema` in `packages/shared` with its
  rules schema and standard rules, its actions and view (`ACTION_SCHEMAS`, `MatchViewPayloadSchema`)
  and its history rounds (`MatchDetailSchema`, `history.service.ts`), and the database enum
  (`ALTER TYPE "GameType" ADD VALUE`, in a migration that does not use the value) with a column on
  `User` for its default rules (`rules.repository.ts`). Lint keeps `core` and `contract` free of any game, and
  `apps/api/src/match` free of any game's functions.

### Socket namespace `/match`

The handshake checks the access token and `WsAuthGuard` re-checks it on every event. Payloads are
Zod-validated; the seat always comes from the token's player.

| Client → server | Payload                          | Answer                                                                                            |
| --------------- | -------------------------------- | ------------------------------------------------------------------------------------------------- |
| `match:join`    | `{ matchId }`                    | ack `{ ok, seat }` (or `MATCH_NOT_FOUND` / `NOT_IN_MATCH`), then `match:view`; also the reconnect |
| `match:action`  | `{ matchId, action, clientSeq }` | nothing when played; `match:error` when refused, `RATE_LIMITED` past 5 moves a second per player  |

| Server → client | To                                | Payload                                                                                                                                                                                             |
| --------------- | --------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `match:view`    | one player's own sockets          | `{ matchId, gameType, seat, version, deadline, legal, view }`: own hand, public state, legal moves                                                                                                  |
| `match:event`   | every player of the match         | `{ matchId, version, event }`: engine events (`ROUND_STARTED` with the commitment, `CARD_PLAYED`, `DECK_REVEALED` with `deckOrder` and `salt`, `MATCH_ENDED`, …) and `AUTO_PLAYED { seat, reason }` |
| `match:error`   | the socket whose move was refused | `{ clientSeq, code, reason?, message }`; `ILLEGAL_ACTION` carries the engine reason (`NOT_YOUR_TURN`, `MUST_FOLLOW_SUIT`, …)                                                                        |

- A socket joins `match:<id>` (public events) and `match:<id>:user:<userId>` (its player's view)
  only after `match:join` proved a seat. A view is built by the game's `viewFor`, so it holds
  the viewer's hand and no other, and no deck secret of a live deal.
- `legal`, `view` and `event` are the game's own, told apart by `gameType`: Estimation's are in
  `match.ts`, Tarneeb's in `tarneeb.ts` (moves `PASS`, `BID { tricks, trump }` and
  `PLAY_CARD { card }`). A move is checked against the schema of the match's own game, so a move of
  another game is `VALIDATION_ERROR` and never reaches the engine.
- Tarneeb's view and events are strict schemas, and the integration tests parse every message four
  players receive with them: a field that carried a partner's hand would fail there.
- `version` grows by one with every saved move; a client drops a view older than the one it shows.

### Clocks and bots (GAME_RULES §5.4, §8)

- A bot seat moves after 0.6–1.2 s (drawn from the CSPRNG, never `Math.random`).
- A player gets the room's turn timer (30 s by default); `deadline` in the view says when it runs
  out. Then their seat's bot moves for them and `AUTO_PLAYED { reason: 'TIMEOUT' }` is sent.
- A player with no open `/match` connection is away: their bot moves for them at bot speed
  (`reason: 'AWAY'`) until they `match:join` again, which hands the clock back for the rest of the
  same turn. A player counts as at the table until their first connection drops, so a fresh start
  or a server restart gives everyone their full clock.
- A player who leaves the room mid-match becomes a `NORMAL` bot for good. When the last player
  leaves, the room closes and the match is abandoned (`endedAt` set, no final scores).
- A timer belongs to the version it was set for: once another move is saved it does nothing.

### Storage and restarts

- First deal: a random first dealer, then `GameSnapshot` version 0 and round 1's `Round` row with
  its commitment. Each later deal writes its round's commitment; the reveal writes `revealedDeck`
  and `revealedSalt`; scoring writes `call`, `estimates`, `tricks` and `scores`. A redeal
  (GAME_RULES §3.6, TARNEEB_RULES §3) keeps its round number, so it overwrites the voided deal's row; the voided
  commitment and reveal were already sent to every seat.
- End (GAME_RULES §7): `Match.endedAt` and `finalScores { totals, ranking }` are set and the room
  goes back to its lobby (players not ready again, the host ready), its members get `room:state`,
  and presence goes from `IN_MATCH` back to `IN_ROOM`.
- On boot every match that is dealt, not ended and whose room is still playing is rebuilt from its
  snapshot (`fromSnapshot` re-checks the deal against its commitment) and its clock starts over.
  A snapshot that fails to load is logged and skipped; the others still resume.
- A save that finds the snapshot at another version stops that runtime and reloads the match from
  storage instead of overwriting it.
- Logs carry match ids, seats, move types and engine codes only: never a hand, the deck or a salt.
- Load (not in CI): `pnpm --filter @lamma/api test:load` plays 20 bot-only matches at once against
  the test database with no bot delay and prints moves per second and move latency (p50, p95, p99).
  `LOAD_MATCHES` and `LOAD_ROUNDS` change the size.

## Results, rematch and history (LAM-62)

Contract: `packages/shared/src/history.ts` and `room:rematch` in `packages/shared/src/rooms.ts`.

### Rematch

- After a match ends the room is back in its lobby with the same seats. The host sends
  `room:rematch` (404 `NOT_FOUND` when the room has never finished a match, 403 `NOT_HOST`).
- If every player is already ready, the next match starts at once. Otherwise the room's
  `rematchUntil` is set 30 s ahead (`REMATCH_SECONDS`) and shows in `room:state`; the match starts
  as soon as the last player readies up.
- When the window runs out, every player still not ready loses their seat to a `NORMAL` bot, hears
  `room:replaced`, stays out of the room, and the match starts. A window survives a restart: on
  boot every lobby with `rematchUntil` set is scheduled again (a past one closes at once).
- Starting, by the host or by the window, runs the same path as `room:start` under the room lock,
  so a late ready and the timer can't both start a match.

### History API

Both routes need the access token.

| Route                 | Answer                                                                                          |
| --------------------- | ----------------------------------------------------------------------------------------------- |
| `GET /matches?mine=1` | `{ items, nextCursor }`: the caller's finished matches, newest first, 20 a page (`limit` 1–50)  |
| `GET /matches/:id`    | the match round by round, to its players only; anyone else gets the same 404 as a missing match |

- An item gives the four seats (player or bot level), the standings, and the caller's seat and
  place. Abandoned matches (no final scores) and live ones are left out.
- Pages use a keyset cursor on `(endedAt, id)` (opaque base64url), so a match that ends meanwhile
  never shifts a page; a cursor that doesn't decode is 400 `BAD_REQUEST`.
- Each round carries its commitment and, once revealed, `deckOrder` and `salt`, so the app can run
  `verifyDeck` on every deal; plus the call, estimates, tricks and scores.
- A Tarneeb round (LAM-74) has `call { buyer, contract { tricks, trump } }`, and `tricks` and `scores`
  as one number per team (seats 0 and 2 first); it has no estimates. Its standings still have one row
  per seat, so partners share a total and a place.
- Membership comes from `MatchPlayer`, not from the room's current seats, so a player who left or
  was replaced still sees the matches they played.

## House rules (LAM-68)

Contract: `packages/shared/src/rules.ts` (`RoomRulesSchema`, `DEFAULT_ROOM_RULES`) and
`room:setRules` in `packages/shared/src/rooms.ts`. The rule numbers are in
[GAME_RULES.md](GAME_RULES.md); every ⚙️ there is a room setting.

- A room's rules are its `ruleConfig`: rounds (1–30), the lowest call (3–6), whether dash calls are
  on and how many a round allows (1–3, so someone is always left to call), the turn time (15, 30, 45
  or 60 s), what an all-pass deal does, the risk rule (§4.4) and the scoring numbers. Rows saved
  before LAM-68 have only the first five; the rest default to the standard rules when read.
- The rules are the ones of the room's game (LAM-71): `rulesSchemaFor(gameType)` reads and checks
  them everywhere, so another game's rules are refused. The list above is Estimation's. Tarneeb's
  (`TarneebRulesSchema`, the ⚙️ of [TARNEEB_RULES.md](TARNEEB_RULES.md)): target (10–100, 31), lowest
  bid (5–9, 7), turn time (30 s) and the points for a bid of 13 made or missed (26 each).
- The host sends `room:setRules` with the whole set (400 `VALIDATION_ERROR` outside the bounds,
  403 `NOT_HOST`, 409 `ROOM_STARTED` once a match runs). Every other player's Ready is cleared, so
  nobody starts on rules they didn't see, and the room hears the new `room:state`.
- A match copies the rules into its engine config at start, and the `GameSnapshot` keeps them. A
  change in the room between matches applies to the next one only, and a restart resumes a match
  with the rules it began with.

### Default rules

Each player can keep their own rules for each game; a room they open starts with them. Every route
takes an optional `gameType` (in the query, or in the `PUT` body): Estimation when missing, 400
`VALIDATION_ERROR` for an unknown game.

| Route                      | Answer                                                                |
| -------------------------- | --------------------------------------------------------------------- |
| `GET /rules/standard`      | the standard rules                                                    |
| `GET /me/default-rules`    | `{ ruleConfig, custom }`: the caller's default, or the standard rules |
| `PUT /me/default-rules`    | saves `{ ruleConfig }` (400 `VALIDATION_ERROR` outside the bounds)    |
| `DELETE /me/default-rules` | goes back to the standard rules                                       |

Estimation's live in `User.defaultRuleConfig`, Tarneeb's in `User.defaultTarneebRules` (`null` means
standard). A stored default that no longer
passes the schema is logged and treated as standard.

## Room chat (LAM-63)

Contract: `packages/shared/src/chat.ts`. Chat rides the `/rooms` namespace, so a player who joined
the room's channel with `room:join` hears it in the lobby and during the match.

| Client → server | Payload               | Answer                                                                 |
| --------------- | --------------------- | ---------------------------------------------------------------------- |
| `chat:send`     | `{ roomId, body }`    | `{ ok, message }`; the room's channel hears `chat:message`             |
| `chat:history`  | `{ roomId, before? }` | `{ ok, messages, hasMore }`: 50 messages before `before`, oldest first |

- Only a player seated in an open room (lobby or match) may send or read; anyone else gets the same
  404 `NOT_FOUND` as for a missing room. Messages go only to the room's channel, which a player
  leaves when they leave, are kicked or are replaced.
- The body is trimmed and must be 1–300 characters (400 `VALIDATION_ERROR`). It is stored and sent
  as plain text; the app never renders markup and never opens a link by itself.
- Each player may send 10 messages per 10 s (Standards §10), counted per user id across all their
  sockets, before any query runs; the 11th is 429 `RATE_LIMITED`. The budget lives in memory, which
  is enough for the single v1 API instance.
- `before` is the id of the oldest message the app holds. Pages use a keyset on
  `(createdAt, id)`, so new messages never shift a page; a `before` from another room is 404.

## Voice call (LAM-64)

Contract: `packages/shared/src/voice.ts`. Code: `apps/api/src/voice/`.

| Route                         | Answer                                                            |
| ----------------------------- | ----------------------------------------------------------------- |
| `POST /rooms/:id/voice-token` | `{ url, token, roomName, expiresAt }`, to the room's players only |

- One LiveKit room per Lamma room, named `lamma-<roomId>`. The participant identity is the user id.
- A token is an HS256 LiveKit access token signed with the API secret, made with `@nestjs/jwt`
  (no LiveKit SDK on the server). It lasts 1 h (Standards §10) and grants `roomJoin`,
  `canPublish` and `canSubscribe` in that one room, with `canPublishSources: ['microphone']` and
  `canPublishData: false`: audio only, no camera, screen share, data messages or admin rights.
- Only a player seated in an open room gets a token; anyone else gets the same 404 as for a
  missing room. Bots never get one.
- Whoever loses their seat (leaves, is kicked, or is replaced at a rematch) is removed from the call
  through LiveKit's `RoomService.RemoveParticipant`, called from `RoomsEvents.detach`. A token they
  still hold stops working for that call. The removal runs after the commit and only logs a failure.
- `VOICE_PROVIDER` picks the provider. `fake` (the default, used in CI) signs real tokens with a
  public made-up key for a server that doesn't exist, and removals only log. `livekit` needs
  `LIVEKIT_URL`, `LIVEKIT_API_KEY` and `LIVEKIT_API_SECRET`; the boot fails if one is missing.

## Avatars (LAM-50)

| Method | Path         | Body                                                        | Answer                                                                                                                                   |
| ------ | ------------ | ----------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------- |
| POST   | `/me/avatar` | multipart, one `file` field: JPEG, PNG, WebP or GIF, ≤ 2 MB | 200 `{ avatarUrl }` · 400 no file · 401 · 413 `PAYLOAD_TOO_LARGE` · 415 `UNSUPPORTED_MEDIA_TYPE` · 429 `RATE_LIMITED` past 10/min/player |
| DELETE | `/me/avatar` |                                                             | 204, also when there was no picture · 401                                                                                                |

- The format comes from the file's first bytes; its name and Content-Type are ignored. sharp must
  decode it as that same format, at most 4096 × 4096 pixels, or the answer is 415.
- Every upload is re-encoded as a 256 × 256 WebP (centre crop, EXIF orientation applied, then all
  metadata dropped) and stored at `avatars/<userId>/<random uuid>.webp`. A new key per upload means
  a cached old picture is never served under the new URL.
- The URL swap runs in one transaction that locks the user row, so two uploads at once each delete
  only the file they really replaced. Deleting the old file is best effort and only logs a failure.
  A URL the store doesn't own (a Google photo, later) is never deleted.
- `STORAGE_PROVIDER` picks the store. `fake` (the default, used in CI) keeps files in memory;
  `vercel-blob` needs `BLOB_READ_WRITE_TOKEN`, and the boot fails without it.

## Security review (LAM-67)

The threat model, with the control and the test behind each threat, is in [SECURITY.md](SECURITY.md).
Load test results are in [testing.md](testing.md).
