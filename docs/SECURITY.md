# Lamma — Security and fairness review

This is the threat model for the Lamma API (LAM-67). Each threat lists the control that stops it
and the test that proves the control. It follows Engineering Standards §10. A control with no test
is a finding, not a control.

First review on 2026-12-18 (main at `4b04d29`). Second pass on 2026-12-20, after the profile
picture and sticker uploads (LAM-50, LAM-65), Google sign-in (LAM-48), chat, voice and house rules
were built: every gateway and endpoint was read again against §10, and each row below names the
tests that prove it today.

## Threats, controls and proofs

### 1. Cheating by sniffing other hands

- **Threat:** a modified client reads the other seats' cards from what the server sends, or from logs.
- **Control:** the server builds one view per seat (`viewFor`) that holds only that seat's hand;
  events carry no hands, deck or salt. Bots get the same seat view as humans. Logs name the move
  type and the engine's reason, never cards.
- **Proof:** `test/match/match.int-spec.ts` › "four players each get only their own hand; a legal
  move reaches everyone" checks every view and event each client got; engine `round.test.ts` and
  the bot tests use `viewFor` only. For Tarneeb, where a player also must not see their **partner's**
  hand, `test/match/tarneeb.int-spec.ts` parses every message with strict schemas and checks that no
  card was ever shown to two seats, also through timeouts, a bot takeover, a reconnect and a restart.

### 2. A dealer who stacks the deck

- **Threat:** the server (or someone with access to it) changes the deck after seeing the bids.
- **Control:** Fisher–Yates with `crypto.randomInt`. Before bidding the server publishes
  `sha256(deckOrder + salt)` with a fresh 32-byte salt; after the round it reveals both, so any
  client can check the deal was fixed in advance.
- **Proof:** engine `shuffle.test.ts`, `deal.test.ts` (every deal is 4 × 13 disjoint cards) and
  `commitment.test.ts` (round trip, fresh salt, swapped card rejected);
  `test/history/history.int-spec.ts` › "shows a match round by round to its players only, deals
  checkable once revealed".

### 3. Forged or replayed moves

- **Threat:** a client plays for another seat, plays out of turn, sends a move twice, or sends a
  move for a match it is not in.
- **Control:** the seat always comes from the token's player; every payload is Zod-validated and
  the engine refuses illegal moves; each saved move bumps the snapshot version under an optimistic
  lock, so a stale write loses.
- **Proof:** `test/match/match.int-spec.ts` › "refuses a connection without a token and a player
  with no seat" and the out-of-turn and bad-payload checks in "four players each get only their own
  hand"; `test/game/game-snapshot.repository.int-spec.ts` › "lets exactly one of two concurrent
  writers win".

### 4. Flooding the table with moves

- **Threat:** a client sends moves as fast as it can to slow the match for everyone or fill the logs.
- **Control:** at most 5 moves a second per player (`MATCH_ACTION_RATE_LIMIT`), counted per user
  id so a second connection doesn't double it. A dropped move gets `match:error` `RATE_LIMITED`
  and never reaches the match. **Added by this review**: the match gateway had no limit before.
- **Proof:** `src/match/match.gateway.spec.ts` › "refuses a sixth move within a second without
  reaching the match" and "counts the budget per player, not per connection";
  `test/match/match.int-spec.ts` › "drops a burst of more than 5 moves a second from one player".

### 5. Spoofed user ids in socket payloads

- **Threat:** a client puts another player's id in an event to act as them.
- **Control:** no event schema has a user id field for the actor. The access token is checked in
  the handshake on every namespace and again on every event (`WsAuthGuard`); the user id comes
  from the token. An expired token disconnects the socket with `auth:expired`;
  the app then refreshes it and reconnects (LAM-84).
- **Proof:** `test/auth/socket-auth.int-spec.ts` (valid, missing, forged and expired tokens, and
  namespaces created later by gateways); `src/common/realtime/lamma-io.adapter.spec.ts`.

### 6. Cross-site WebSocket hijacking

- **Threat:** a malicious web page opens a socket to the API from a player's browser.
- **Control:** the Socket.IO handshake rejects a foreign `Origin` on every transport, with the same
  allow-list as the REST API; a native client sends no `Origin` and still needs a token.
- **Proof:** `src/common/realtime/lamma-io.adapter.spec.ts` › "rejects a handshake from a foreign
  browser origin on every transport"; `src/common/http/cors-origins.spec.ts`.

### 7. Room hijacking

- **Threat:** a stranger joins, watches or steers a room they were not invited to.
- **Control:** only friends can be invited, or someone holding the room's code can join; a socket
  joins a room's channel only after `room:join` proves a seat; only the host adds bots, changes
  rules and kicks, and only before the start. A stranger gets the same 404 as a missing room.
- **Proof:** `test/rooms/rooms.int-spec.ts` › "GET /rooms/:id is 404 for anyone not seated", "only
  friends can be invited", "a non-member can neither subscribe to a room nor hear its events", "the
  host can kick before the start", "sit, add and remove bots: … bots are the host’s call".

### 8. Voice token misuse

- **Threat:** a token is used to join another room's call, to publish video or data, or after the
  player left.
- **Control:** tokens are minted only for a seated member, last 1 hour, name one room, and grant
  microphone audio only (no data, no video). Leaving, being kicked or being replaced removes the
  player from the call.
- **Proof:** `test/voice/voice.int-spec.ts` (decoded grants and expiry, the same 404 for a stranger
  and a missing room); `src/voice/livekit-voice.provider.spec.ts`; `src/rooms/rooms.events.spec.ts`
  for the removal on leave.

### 9. Chat abuse

- **Threat:** spam, oversized messages, or reading another room's chat.
- **Control:** members only; 1 to 300 characters after trimming; 10 messages and 5 stickers per
  10 s per player, checked before the database is touched; a player can send only built-in
  stickers, their own and their friends'.
- **Proof:** `test/chat/chat.int-spec.ts` › "members hear each other, and a stranger can neither
  write, read nor overhear", "refuses bad payloads and stores nothing", "lets a player send 10
  messages in 10 s and refuses the 11th", "sends my own and my friends' stickers, never a
  stranger's, and only as a member", "lets a player send 5 stickers in 10 s and refuses the next".

### 10. Account takeover

- **Threat:** password guessing, credential stuffing, stolen refresh tokens, account enumeration,
  and pre-hijacking (someone registers a player's email with a password before the player first
  signs in with Google, and keeps that password afterwards).
- **Control:** argon2id hashes; 5 auth attempts a minute per IP (Google sign-in included); the
  same message for a wrong password and an unknown email; access tokens last 15 minutes; refresh
  tokens are stored hashed, rotated on every use, and a reused one revokes its whole family.
  Lamma never proves who chose a password, so when Google links an existing account by its
  verified email, the password is removed and every older session ends in the same transaction.
  **Added by the second pass.**
- **Proof:** `test/auth/auth.int-spec.ts` › "401 INVALID_CREDENTIALS with the same message…",
  "401 on reuse of a rotated token, and the whole family is revoked", "answers 429 RATE_LIMITED after
  5 attempts per minute from one IP"; `test/auth/repositories.int-spec.ts` › "lets exactly one of
  two concurrent rotations of the same token win"; `test/auth/google.int-spec.ts` › "links Google
  to an existing email account and ends what the unproven password could do".

### 11. Malicious uploads (profile pictures and stickers)

- **Threat:** files that are not images, oversized files, images that exploit decoders, EXIF that
  leaks location, or a player filling the storage.
- **Control:** at most 2 MB; the format is read from the first bytes, and sharp must decode the
  file as that format (JPEG, PNG, WebP or GIF for pictures; PNG, WebP or GIF for stickers); a
  4096 × 4096 decode limit against decompression bombs; re-encoded to WebP with EXIF stripped, 256
  px pictures and 512 px stickers; 50 custom stickers per player; 10 uploads a minute per player.
  Files are stored under the player's id with a random name, never the name the client sent.
- **Proof:** `test/users/avatar.int-spec.ts` (200 per format without EXIF, 413, 415 for an SVG
  that claims to be a PNG, 400, 401, 429), `avatar-image.spec.ts` (polyglot, bomb, wrong format);
  `test/stickers/stickers.int-spec.ts` › "400 without a file, 413 over 2 MB, 415 for a JPEG or a
  non-image", "409 once a player has 50 stickers"; `sticker-image.spec.ts` › "drops EXIF",
  "refuses bytes that are not the image they claim to be"; `stickers.service.spec.ts` › "allows 10
  uploads a minute".

### 12. Forged Google sign-in

- **Threat:** a client sends a forged or foreign ID token, or an email and name of its choosing,
  to sign in as someone else.
- **Control:** `google-auth-library` checks the token's signature, `iss`, `aud` (our client ids
  only) and `exp`; `email_verified` must be true; the body carries only the token. A Google account
  is found by its `sub`, and linking by email is refused when the account already has another
  Google account (a recycled address). The test-only fake verifier is refused at boot outside
  `NODE_ENV=test`.
- **Proof:** `src/auth/google/google-auth-library.verifier.spec.ts` (bad audience, expired, wrong
  issuer, wrong key); `test/auth/google.int-spec.ts` › "never takes the email or name from the
  body", "409 GOOGLE_ACCOUNT_CONFLICT and nothing linked when the email has another Google
  account", "401 GOOGLE_TOKEN_INVALID for a token that fails verification", "403
  GOOGLE_EMAIL_UNVERIFIED, and no account is created or linked"; `src/config/env.schema.spec.ts` ›
  "allows the fake verifier only when NODE_ENV=test".

### 13. Information leaks in errors and logs

- **Control:** errors return a generic message and a request id, never a stack trace; emails are
  masked in logs; structured logs carry the request id.
- **Proof:** `src/common/filters/all-exceptions.filter.spec.ts`; the masked email in
  `src/auth/auth.service.spec.ts`.

### 14. Flooding the lobby

- **Threat:** a client resends invitations, or flips seats, bots and Ready, as fast as the socket
  allows, to spam friends or load the database.
- **Control:** at most 20 lobby events per 10 s per player, counted per user id across
  connections and checked after validation, before the service runs; a refused event is answered
  `RATE_LIMITED`. **Added by the second pass.**
- **Proof:** `src/rooms/rooms.gateway.spec.ts` › "refuses the 21st lobby event within 10 s without
  reaching the service", "counts the budget per player, not per connection";
  `test/rooms/rooms.int-spec.ts` › "refuses a burst of more than 20 lobby events in 10 s from one
  player".

## Review findings

| Finding                                                                                                                                         | Severity | Status                                                              |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------------------------------------------------------------------- |
| `match:action` had no rate limit (Standards §10 asks for 5/s)                                                                                   | Medium   | Fixed in this review (threat 4)                                     |
| Lobby events (`room:invite` and others) have no per-player rate limit, so a player can resend invitations to their friends many times           | Low      | Fixed in the second pass (threat 14)                                |
| Google linking kept a password that Lamma never proved belonged to the email's owner (account pre-hijacking)                                    | High     | Fixed in the second pass, before Google sign-in shipped (threat 10) |
| Development-only dependencies have 9 moderate and 1 low advisories (`glob`, `minimatch` and `uuid` under jest, testcontainers and the Nest CLI) | Low      | Accepted; none ships, `pnpm audit --prod` finds nothing             |

## Checks not done yet

- **Gitleaks scan of the whole history:** CI's `security` job runs gitleaks on the commits each PR
  and each push to `main` adds, and `pnpm audit --audit-level=high`. The weekly
  `secret-scan.yml` workflow (Mondays, or by hand from the Actions tab) scans every commit; its
  first run is the one-time scan of the history.
- **CodeQL findings:** the CodeQL check passes on every PR; the alert list needs repository admin
  access to read, so the owner reads it under Security → Code scanning.
- **Load test on staging:** waits on the live API (LAM-46). The local result is in
  [testing.md](testing.md).
