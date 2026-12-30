# Lamma — Tarneeb rules (source of truth for the Tarneeb engine)

> Status: **CONFIRMED (2026-12-29)** by the product owner. Every number or option marked ⚙️ lives in one
> rule-config object, so a house rule changes in one place. The engine cites these section numbers in
> comments, and every section has tests.

## 1. Table and teams

- 4 seats, numbered 0–3 counter-clockwise, in **two teams of partners sitting opposite each other**: seats 0 and 2
  against seats 1 and 3.
- Players choose their partner in the lobby by choosing a seat. A bot may be anyone's partner.
- One standard 52-card deck. Rank high→low: A K Q J 10 9 8 7 6 5 4 3 2.
- Suit order (used to break equal bids), as in Estimation: **♠ > ♥ > ♦ > ♣**.
- Turns go counter-clockwise (to the right), as in Estimation. The dealer rotates counter-clockwise each round; the player after the
  dealer acts first.
- A match has no fixed number of rounds: it ends on a target score (§7).

## 2. Deal (fairness)

Exactly the deal of [GAME_RULES.md](GAME_RULES.md) §2: `crypto` shuffle, commitment published before
bidding, 13 cards each, deck and salt revealed after the round. A player never sees another hand,
**their partner's included**.

## 3. Bidding

1. Starting after the dealer, each player in turn either **passes** or **bids a number of tricks + a trump
   suit** (for example `7 ♣`). The number is what their team will take. Minimum ⚙️ **7**, maximum 13.
2. A bid must beat the current highest: a higher number with any suit, or the same number with a higher
   suit (§1 order). So `7 ♣` is beaten by `7 ♦`, then `7 ♥`, then `7 ♠`, then any bid of 8.
3. A player may outbid their own partner.
4. Passing is final for the round. Bidding ends when three players have passed after the last bid, or at
   once on `13 ♠`, which nothing can beat.
5. The highest bidder is the **Buyer**, and their team is the **buying team**.
6. If all four pass, the cards are ⚙️ **redealt** by the next dealer and nobody scores.

## 4. Trump (the tarneeb)

1. The suit of the winning bid is the round's trump. There is no separate step to choose it.
2. Sans (no trump) is ⚙️ **not allowed** as a bid.

## 5. Play

1. The Buyer leads the first trick with ⚙️ **any card**; the winner of each trick leads the next.
2. Players **must follow the led suit** if they can; otherwise any card may be played. There is no
   obligation to trump or to beat the trick.
3. The trick is won by the highest trump played, or, if none, the highest card of the led suit.
4. A trick counts for the **team** of the player who won it.
5. All 13 tricks are played, even once the bid is made or lost.
6. A bid and a card each have a ⚙️ **30 s** timer; on timeout the seat's bot acts for the
   player (and keeps playing while the player is disconnected).

## 6. Scoring (per team, per round) ⚙️

Let `b` = the bid, `t` = tricks taken by the buying team, so the other team took `13 − t`.

| Case                          | Buying team | Other team   |
| ----------------------------- | ----------- | ------------ |
| Made it (`t ≥ b`)             | `+ t`       | `0`          |
| Missed (`t < b`)              | `− b`       | `+ (13 − t)` |
| Bid 13 and made it (_kaboot_) | `+ 26`      | `0`          |
| Bid 13 and missed             | `− 26`      | `+ (13 − t)` |

- The two bid-of-13 rows replace the normal rows.
- Taking all 13 tricks on a **lower** bid has no extra bonus: it scores the normal `+ 13`.
- A team's total may go below zero.

Examples:

- Bid 8, took 10: buying team `+ 10`, other team `0`.
- Bid 9, took 7: buying team `− 9`, other team `+ 6`.

## 7. End of match

- The match ends after the round in which a team's total reaches ⚙️ **31** or more; that team wins.
- Only one team can gain points in a round (§6), so both teams can never reach the target together.
- A **rematch** keeps the same seats, and so the same partners.

## 8. Bots

- A bot plays from its **own seat view only**: its hand, the public state and the played cards. It never
  receives its partner's hand, whether the partner is a player or a bot.
- It must always return a legal action. It bids a number and a suit from its own hand, and in play it does
  not beat a trick its partner is already sure to win.
- Names, timing and the easy level follow [GAME_RULES.md](GAME_RULES.md) §8.

## 9. Confirmed decisions

Confirmed on 2026-12-29: bids name the trump suit (§3), target 31 (§7), redeal when all four pass (§3.6),
every trick of a made bid counts (§6), and `+ 26` / `− 26` for a bid of 13 (§6).

This is classic partnership Tarneeb. **Tarneeb 41**, where all four players bid on their own hand,
is a different game and is not covered here.
