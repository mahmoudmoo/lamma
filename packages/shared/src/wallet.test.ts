import { FREE_LOOK, LOOK_PRICES, placeReward, WalletSchema } from './wallet';

describe('wallet (Dec 31)', () => {
  it('scores each place: the King gains most, the Koz loses most; only the top two earn coins', () => {
    expect([1, 2, 3, 4].map(placeReward)).toEqual([
      { rating: 3, coins: 10 },
      { rating: 1, coins: 2 },
      { rating: -1, coins: 0 },
      { rating: -3, coins: 0 },
    ]);
    expect(placeReward(5)).toEqual({ rating: 0, coins: 0 });
  });

  it('never sells the free look, and every price is a positive whole number of coins', () => {
    expect(Object.keys(LOOK_PRICES)).not.toContain(FREE_LOOK);
    for (const price of Object.values(LOOK_PRICES)) {
      expect(Number.isInteger(price) && price > 0).toBe(true);
    }
    expect(() => WalletSchema.parse({ rating: 0, coins: -1, looks: [] })).toThrow();
  });
});
