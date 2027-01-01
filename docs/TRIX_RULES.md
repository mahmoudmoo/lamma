# Lamma — Trix rules (source of truth for the Trix engine)

> Status: **CONFIRMED (2027-01-01)** by the product owner, from the approved prototype and a voice
> call. Every option marked ⚙️ lives in one rule-config object. The engine cites these section
> numbers in comments, and every section has tests.

Two versions are played, chosen per room (⚙️ **`complex`**, off by default):

- **Trix** (solo): each kingdom has five games, played one at a time.
- **Trix Complex** (solo): each kingdom has two games: Complex, which plays the King of Hearts,
  the Queens, the Diamonds and the Tricks all in one deal, and Trix on its own (§7).

Every player plays for themselves in both versions. A partners version may come later.

## 1. Table

- 4 seats, numbered 0–3 counter-clockwise; turns go counter-clockwise (to the right), as in
  Estimation and Tarneeb.
- One standard 52-card deck. Rank high→low: A K Q J 10 9 8 7 6 5 4 3 2. There is never a trump.

## 2. Deal (fairness)

Exactly the deal of [GAME_RULES.md](GAME_RULES.md) §2: `crypto` shuffle, commitment published
before anyone moves, 13 cards each, deck and salt revealed after the round. Nobody ever sees another
hand.

## 3. Kingdoms

1. A match has **4 kingdoms**; every player is king of one.
2. The first king is the player dealt the **7♥** in the first deal. The kingdom passes to the next
   player in play order after each kingdom.
3. A kingdom has **5 games** (§4), or **2** in Trix Complex (§7). Each round, the king chooses one
   of their games not played yet in their kingdom, so a kingdom ends after its last game.
4. The match ends after the 4th kingdom: **20 rounds**, or **8** in Trix Complex. The highest total
   wins; tied totals share a place (GAME_RULES §7).

## 4. The five games

| Game                    | Arabic   | Scored                                               |
| ----------------------- | -------- | ---------------------------------------------------- |
| King of Hearts (`KING`) | الشايب   | the player who takes the K♥: **−75**                 |
| Queens (`QUEENS`)       | البنات   | each queen taken: **−25**                            |
| Diamonds (`DIAMONDS`)   | الديناري | each diamond taken: **−10**                          |
| Tricks (`TRICKS`)       | اللطوش   | each trick taken: **−15**                            |
| Trix (`TRIX`)           | التركس   | first out **+200**, then **+150**, **+100**, **+50** |

A kingdom's five games add up to 0 without doubling (−75 −100 −130 −195 +500).

## 5. Trick games (King of Hearts, Queens, Diamonds, Tricks)

1. The king leads the first trick; the winner of each trick leads the next.
2. Players must follow the led suit if they can; otherwise any card may be played. The highest card
   of the led suit wins the trick.
3. King of Hearts only: a player who can't follow suit and holds the K♥ must play it. Hearts may be
   led at any time, the K♥ too (the product owner, 2027-01-01).
4. A game ends as soon as nothing is left to score: King of Hearts once the K♥ is taken, Queens once
   the four queens are taken, Diamonds once the 13 diamonds are taken. Tricks plays all 13 tricks.

## 6. Doubling (الدبل) ⚙️

1. In King of Hearts and Queens, after the king chooses the game and before the first card, each
   player holding the K♥ (or a queen) may **double** it, in play order from the king. A player may
   double any of their queens, or none. Everyone sees who doubled what.
2. A doubled card taken by **another player**: the taker loses **double** (K♥ −150, queen −50) and
   the player who doubled it gains **half** (+75, +25).
3. The player who doubled takes **their own** card:
   - in a trick **they led themselves**: they lose only the plain value (K♥ −75, queen −25), and
     nobody gains;
   - in a trick **another player led**: they lose double (−150, −50), and **the player who led that
     trick** gains half (+75, +25), not the king.

## 7. Trix Complex ⚙️

1. Each kingdom has two games: **Complex** (`COMPLEX`) and **Trix**, in the order the king chooses.
2. Complex is one trick game (§5.1–§5.2) that scores the King of Hearts, the Queens, the Diamonds and
   the Tricks together, with the same values (§4) and doubling (§6). All 13 tricks are played. The
   King of Hearts restrictions of §5.3 apply.
3. Trix is played as in §8.

## 8. Trix (the layout game)

1. The king plays first. Cards go into four rows on the table, one per suit, each started by its
   **Jack** and built one rank at a time up to the Ace and down to the 2.
2. On their turn a player must play a card that fits: a Jack, or the card just above or below a row's
   ends. A player with no card that fits **passes**; passing is not allowed otherwise.
3. A player who has played all their cards is out. First out scores +200, then +150, +100; the last
   player scores +50 as soon as the third is out.

## 9. Timer and bots

- Every move has a ⚙️ **30 s** timer; on timeout the seat's bot moves for the player, and keeps
  playing while the player is disconnected.
- Bots fill empty seats. They decide from their own seat view only, like a player.
