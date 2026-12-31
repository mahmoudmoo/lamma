import { z } from 'zod';

/**
 * A player's rating and coins (Dec 31, Mahmoud's ask). After each finished Estimation match every
 * player who was dealt a seat is scored by the place their seat finished: the King (1st) gains the
 * most, the Koz (4th) loses the most. Tied totals share a place (GAME_RULES §7), so they score
 * alike. Bots score nothing.
 */
export const RATING_BY_PLACE: Readonly<Record<1 | 2 | 3 | 4, number>> = {
  1: 3,
  2: 1,
  3: -1,
  4: -3,
};

/** Coins earned by place: the King and the Sub-King; the others earn none. Never bought. */
export const COINS_BY_PLACE: Readonly<Record<1 | 2 | 3 | 4, number>> = {
  1: 10,
  2: 2,
  3: 0,
  4: 0,
};

/** What a place earns, for a place outside 1-4 nothing. */
export function placeReward(place: number): { rating: number; coins: number } {
  switch (place) {
    case 1:
      return { rating: RATING_BY_PLACE[1], coins: COINS_BY_PLACE[1] };
    case 2:
      return { rating: RATING_BY_PLACE[2], coins: COINS_BY_PLACE[2] };
    case 3:
      return { rating: RATING_BY_PLACE[3], coins: COINS_BY_PLACE[3] };
    case 4:
      return { rating: RATING_BY_PLACE[4], coins: COINS_BY_PLACE[4] };
    default:
      return { rating: 0, coins: 0 };
  }
}

/**
 * The table looks the shop sells, by the app's look id, for coins earned by playing. A look not
 * listed here is free (the classic felt). Prices are a first pick and can change.
 */
export const LOOK_PRICES: Readonly<Record<string, number>> = {
  'coffee-shop': 50,
  'ramadan-night': 50,
  khayameya: 50,
  'blue-zellige': 50,
  'nile-night': 50,
  'royal-palace': 100,
  neon: 100,
  'football-stadium': 100,
  space: 100,
};

/** The look every player has without buying it. */
export const FREE_LOOK = 'classic-felt';

/** `GET /me/wallet` and `POST /shop/looks/:lookId`: the rating, the coins and the looks owned. */
export const WalletSchema = z.object({
  rating: z.number().int(),
  coins: z.number().int().nonnegative(),
  /** Look ids the player owns, the free one included. */
  looks: z.array(z.string()),
});
export type Wallet = z.infer<typeof WalletSchema>;

export const LookIdParamSchema = z.object({ lookId: z.string().min(1).max(40) });
