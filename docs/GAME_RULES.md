# Lamma — Estimation rules (source of truth for the engine)

> Status: **CONFIRMED (2026-12-18, standard rules)** by the product owner in LAM-53. Every number marked ⚙️
> lives in one `RuleConfig` object in `packages/engine/src/estimation/config.ts`, so house rules change in one place;
> a host will be able to change them per room later (LAM-68). The engine cites these section numbers in
> comments, and every section has tests.

## 1. Table

- 4 seats, every player plays **for themself** (no partners). Seats are numbered 0–3 **counter-clockwise**: play goes to the right, so seat 1 sits on seat 0's right (changed from clockwise on 2026-12-30 by the product owner).
- One standard 52-card deck. Rank high→low: A K Q J 10 9 8 7 6 5 4 3 2.
- Suit order (used to break equal calls): **Sans (no trump) > ♠ > ♥ > ♦ > ♣**.
- A match is ⚙️ **18 rounds**. The dealer rotates counter-clockwise each round; the player after the dealer acts first.

## 2. Deal (fairness)

1. Server builds the 52 cards and shuffles with Fisher–Yates using `crypto.randomInt`.
2. Server publishes `commitment = sha256(deckOrder || salt)` to all seats **before** bidding.
3. Cards are dealt 13 each. Each seat receives only its own hand.
4. When the round ends the server reveals `deckOrder` and `salt`; clients can recompute the hash.

**Byte format** (implemented by `commitDeck` / `verifyDeck` in `packages/engine`, mirrored as
`DECK_FORMAT` and the Zod schemas in `packages/shared/src/deck.ts` for the Flutter client):

- A card is an id **0–51** = `suitIndex × 13 + (rank − 2)`, with suits ♣ 0, ♦ 1, ♥ 2, ♠ 3 and ranks
  2 … 14 (J 11, Q 12, K 13, A 14).
- `deckOrder` is the 52 ids in deck order; position 0 is dealt first, to the player after the dealer,
  then one card each counter-clockwise (§2.3).
- The hashed message is **84 bytes**: the 52 ids as one byte each, followed by the **32 raw salt bytes**
  (fresh from `crypto.randomBytes` every round).
- `commitment = sha256(message)`. Commitment and salt travel as **64 lowercase hex characters** each.
- A client accepts the deal only if `deckOrder` holds 52 distinct ids and the recomputed hash equals the
  commitment it received before bidding.
- Test vector: `deckOrder = 0, 1, …, 51`, salt bytes `00 01 02 … 1f` →
  `ae0500e5b5ab9dca0c49a0d5c15ab8102475090856a95317fed57a87f5ff94c7`.

## 3. Call phase (the "call" / bidding)

1. Starting after the dealer, each player in turn either **passes** or **calls** a number of tricks + a trump
   (a suit or Sans). Minimum call ⚙️ **4**, maximum 13.
2. A call must beat the current highest: a higher number, or the same number with a higher suit (§1 order).
3. **Dash Call** ⚙️ (enabled): before anyone calls, each player in turn from the player after the dealer is
   asked **on their own** whether they declare a *Dash Call* — a promise to take **0 tricks** for the whole
   round — and answers yes or no. A Dash Caller takes no part in the call phase. At most ⚙️ 2 Dash Calls
   per round; once the limit is reached nobody else is asked, and the call phase starts with the first
   player after the dealer who did not Dash Call. (Changed on 2026-12-30 by the product owner: the Dash
   Call used to be a button beside the first call.)
4. Bidding goes round until three players have passed after the last call (passing is final for the round).
5. The highest caller is the **Caller**; their trump is the round's trump. The Caller leads the first trick.
6. If all four pass (no call), the cards are **redealt** by the next dealer; the round number does not advance.
   Under the ⚙️ `dealerMustCall` house rule, the last player still in (the dealer, unless they Dash Called)
   may not pass, so the round always gets a Caller.

## 4. Estimation phase

1. Starting after the Caller, each other player (except Dash Callers, whose estimate is fixed at 0) states
   how many tricks they will take, from 0 up to the Caller's number.
2. Estimating the **same number** as the Caller is a **With**.
3. Estimating **0** is a **Dash**.
4. **Risk rule** ⚙️ (on): the last player to estimate may **not** choose a number that makes the sum of
   all estimates equal **13**. (The server simply refuses it; the UI disables that button.) A room that
   turns it off allows a total of exactly 13, which scores like Under (§6).
5. If the total is > 13 the round is **Over**, if < 13 it is **Under** — shown on the table, used in scoring.

## 5. Play

1. The Caller leads the first trick; the winner of each trick leads the next.
2. Players **must follow the led suit** if they can; otherwise any card may be played.
3. The trick is won by the highest trump played, or, if none, the highest card of the led suit. In a Sans
   round there is no trump.
4. 13 tricks per round. A turn has a ⚙️ **30 s** timer; on timeout the seat's bot plays the move for them
   (and keeps playing while the player is disconnected).

## 6. Scoring (per player, per round) ⚙️

Let `e` = estimate (or call for the Caller), `t` = tricks taken.

| Case                                    | Points                         |
| --------------------------------------- | ------------------------------ |
| Made it exactly (`t == e`, `e > 0`)     | `+ (10 + e)`                   |
| Missed (`t != e`)                       | `− |t − e|`                    |
| Caller bonus (Caller made it)           | `+ 10` extra                   |
| Caller penalty (Caller missed)          | `− 10` extra                   |
| With bonus / penalty                    | `+ 10` / `− 10` extra          |
| Dash made (`e == 0`, `t == 0`)          | `+ 33` in an Under round, `+ 23` in an Over round |
| Dash missed (`e == 0`, `t > 0`)         | `− 33` in an Under round, `− 23` in an Over round (symmetric with Dash made) |
| Dash Call made / missed                 | `+ 50` / `− 50`                |
| Only winner (only one player made it)   | `+ 10` extra                   |
| Only loser (only one player missed)     | `− 10` extra                   |
| Call of 8+ made / missed                | points of the Caller rows are **doubled** |

**How the rows combine** (spelled out in LAM-56; no number changed — `scoreRound` in
`packages/engine/src/estimation/scoring.ts` implements exactly this and returns the applied rows per seat):

1. A **Dash Caller** scores only the Dash Call row. A **Dash** (estimate 0, not a Dash Call) scores only
   the Dash row. Both replace the exact / missed row.
2. Everyone else scores *made it exactly* or *missed*; the Caller adds the Caller row, a With adds the
   With row.
3. **Big call** (call ≥ ⚙️ 8): the Caller's exact / missed row and Caller row are multiplied by ⚙️ 2.
   No other seat is multiplied (a With of a big call included), and nor are the only winner / loser rows.
4. **Only winner / only loser** count all four seats, Dash and Dash Call included: if exactly one seat
   made its number it gets the bonus; if exactly one seat missed it gets the penalty.
5. A total of exactly 13 (balance `exact`) only happens when nobody estimates (every other seat Dash
   Called, a house rule allowing 3 Dash Calls, and a call of 13), so there is no Dash to score. Should one
   ever be scored, `exact` counts as **Under**: the total is not over 13.

## 7. End of match

- After the last round the highest total wins; ties share the place.
- A **rematch** keeps the same seats and starts a new match.

## 8. Bots

- A bot plays from its **own seat view only** (its hand, public state, played cards).
- It must always return a legal action; it uses simple card counting (high cards, trump length, voids) to
  call/estimate and tries to land exactly on its number while it plays.
- An **easy** bot calls and estimates exactly like a normal one, from its own hand: it never calls more
  than its hand is worth. Its mistakes are in trick play only (now and then a random legal card), because
  a random call such as 13 Sans would take the call phase away from every other seat.
- Bot names are clearly marked ("Bot 1 🤖") and their moves take 0.6–1.2 s so humans can follow.
