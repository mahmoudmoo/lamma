# Lamma — Security and fairness review

This is the threat model for the Lamma API (LAM-67). Each threat lists the control that stops it
and the test that proves the control. It follows Engineering Standards §10. A control with no test
is a finding, not a control.

Status as of the review on 2026-12-18 (main at `4b04d29`). The sticker and profile picture uploads
(LAM-50, LAM-65) and Google sign-in (LAM-48) are not built yet; their rows say what the code must
do and get their tests with those issues.

## Threats, controls and proofs

### 1. Cheating by sniffing other hands

- **Threat:** a modified client reads the other seats' cards from what the server sends, or from logs.
- **Control:** the server builds one view per seat (`viewFor`) that holds only that seat's hand;
  events carry no hands, deck or salt. Bots get the same seat view as humans. Logs name the move
  type and the engine's reason, never cards.
- **Proof:** `test/match/match.int-spec.ts` › "four players each get only their own hand; a legal
  move reaches everyone" checks every view and event each client got; engine `round.test.ts` and
  the bot tests use `viewFor` only.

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
  from the token. An expired token disconnects the socket with `auth:expired`.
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
- **Control:** members only; 1 to 300 characters after trimming; 10 messages per 10 s per player,
  checked before the database is touched.
- **Proof:** `test/chat/chat.int-spec.ts` › "members hear each other, and a stranger can neither
  write, read nor overhear", "refuses bad payloads and stores nothing", "lets a player send 10
  messages in 10 s and refuses the 11th".

### 10. Account takeover

- **Threat:** password guessing, credential stuffing, stolen refresh tokens, account enumeration.
- **Control:** argon2id hashes; 5 auth attempts a minute per IP; the same message for a wrong
  password and an unknown email; access tokens last 15 minutes; refresh tokens are stored hashed,
  rotated on every use, and a reused one revokes its whole family.
- **Proof:** `test/auth/auth.int-spec.ts` › "401 INVALID_CREDENTIALS with the same message…",
  "401 on reuse of a rotated token, and the whole family is revoked", "answers 429 RATE_LIMITED after
  5 attempts per minute from one IP"; `test/auth/repositories.int-spec.ts` › "lets exactly one of
  two concurrent rotations of the same token win".

### 11. Malicious uploads (avatars: LAM-50; stickers not built yet: LAM-65)

- **Threat:** files that are not images, oversized files, images that exploit decoders, EXIF that
  leaks location.
- **Control the upload code must have:** JPEG/PNG/WebP/GIF checked by magic bytes, at most 2 MB,
  re-encoded with `sharp` (EXIF stripped), 256 px avatars and 512 px stickers, 50 custom stickers
  per player, 10 uploads a minute per player.
- **Avatars today:** all of the above, plus a 4096 × 4096 decode limit against decompression bombs
  and a check that sharp decodes the file as the format its first bytes claim
  (`users/avatar/avatar-image.ts`, `avatar.service.ts`).
- **Proof:** `test/users/avatar.int-spec.ts` (200 per format without EXIF, 413, 415 for an SVG
  that claims to be a PNG, 400, 401, 429) and `avatar-image.spec.ts` (polyglot, bomb, wrong format).
  Stickers get theirs in LAM-65.

### 12. Google sign-in (not built yet: LAM-48)

- **Control the code must have:** verify the ID token's signature, `iss`, `aud` (our client IDs
  only), `exp` and `email_verified` with `google-auth-library`; never trust an email or name the
  client sends.
- **Proof:** the verifier tests named in LAM-48.

### 13. Information leaks in errors and logs

- **Control:** errors return a generic message and a request id, never a stack trace; emails are
  masked in logs; structured logs carry the request id.
- **Proof:** `src/common/filters/all-exceptions.filter.spec.ts`; the masked email in
  `src/auth/auth.service.spec.ts`.

## Review findings

| Finding                                                                                                                                         | Severity | Status                                                                    |
| ----------------------------------------------------------------------------------------------------------------------------------------------- | -------- | ------------------------------------------------------------------------- |
| `match:action` had no rate limit (Standards §10 asks for 5/s)                                                                                   | Medium   | Fixed in this review (threat 4)                                           |
| Lobby events (`room:invite` and others) have no per-player rate limit, so a player can resend invitations to their friends many times           | Low      | Open; only friends receive them and each pair keeps one stored invitation |
| Development-only dependencies have 9 moderate and 1 low advisories (`glob`, `minimatch` and `uuid` under jest, testcontainers and the Nest CLI) | Low      | Accepted; none ships, `pnpm audit --prod` finds nothing                   |

## Checks not done yet

- **Gitleaks scan of the whole history:** CI's `security` job runs gitleaks on the commits each PR
  and each push to `main` adds, and `pnpm audit --audit-level=high`. A one-time scan of every
  commit since the start has not been run yet.
- **CodeQL findings:** the CodeQL check passes on every PR; the alert list needs repository admin
  access to read.
- **Load test on staging:** waits on the Render deploy (LAM-46). The local result is in
  [testing.md](testing.md).
