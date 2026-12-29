import {
  MAX_TARNEEB_TARGET,
  MIN_TARNEEB_TARGET,
  DEFAULT_TARNEEB_RULES,
  TarneebRulesSchema,
} from './rules';
import { TarneebBidSchema, TarneebEventSchema, TarneebMatchViewSchema } from './tarneeb';

const HEX = 'ab'.repeat(32);
const CONFIG = {
  minBid: 7,
  allPass: 'redeal',
  sansAllowed: false,
  firstLead: 'anyCard',
  turnTimeoutMs: 30_000,
  scoring: { kabootMade: 26, kabootMissed: 26 },
  targetScore: 31,
};
const SEAT = { passed: false, lastBid: null };
const VIEW = {
  config: CONFIG,
  status: 'IN_ROUND',
  roundNumber: 1,
  dealer: 3,
  commitment: HEX,
  totals: [0, 0],
  history: [],
  ranking: null,
  round: {
    seat: 0,
    hand: [1, 2, 3],
    config: CONFIG,
    dealer: 3,
    phase: 'BIDDING',
    turn: 0,
    seats: [SEAT, SEAT, SEAT, { passed: false, lastBid: { tricks: 7, trump: 'clubs' } }],
    highestBid: { seat: 3, tricks: 7, trump: 'clubs' },
    buyer: null,
    contract: null,
    handSizes: [13, 13, 13, 13],
    currentTrick: [],
    completedTricks: [],
    teamTricks: [0, 0],
  },
};

describe('Tarneeb rules (TARNEEB_RULES ⚙️)', () => {
  it('confirmed on 2026-12-29: target 31, minimum bid 7, 30 s, ±26 for a bid of 13', () => {
    expect(DEFAULT_TARNEEB_RULES).toEqual({
      targetScore: 31,
      minBid: 7,
      turnSeconds: 30,
      allPass: 'redeal',
      sansAllowed: false,
      firstLead: 'anyCard',
      scoring: { kabootMade: 26, kabootMissed: 26 },
    });
  });

  it.each([
    ['targetScore', MIN_TARNEEB_TARGET - 1],
    ['targetScore', MAX_TARNEEB_TARGET + 1],
    ['targetScore', 31.5],
    ['minBid', 4],
    ['minBid', 10],
    ['turnSeconds', 31],
    ['allPass', 'dealerMustCall'],
    ['sansAllowed', true],
    ['firstLead', 'trump'],
    ['scoring', { kabootMade: 0, kabootMissed: 26 }],
    ['scoring', { kabootMade: 26 }],
    ['targetScore', undefined],
  ])('refuses %s = %j', (rule, value) => {
    expect(TarneebRulesSchema.safeParse({ ...DEFAULT_TARNEEB_RULES, [rule]: value }).success).toBe(
      false,
    );
  });
});

describe('Tarneeb on the wire', () => {
  it('a bid is a number and one of the four suits (§3.1, §4.2)', () => {
    expect(TarneebBidSchema.safeParse({ tricks: 13, trump: 'spades' }).success).toBe(true);
    expect(TarneebBidSchema.safeParse({ tricks: 7, trump: 'sans' }).success).toBe(false);
  });

  it('a view has no room for another hand or for the live deck', () => {
    expect(TarneebMatchViewSchema.parse(VIEW)).toEqual(VIEW);
    for (const leak of [
      { ...VIEW, deal: { deckOrder: [1], salt: HEX } },
      { ...VIEW, round: { ...VIEW.round, hands: [[1], [2], [3], [4]] } },
      { ...VIEW, round: { ...VIEW.round, partnerHand: [4, 5] } },
    ]) {
      expect(TarneebMatchViewSchema.safeParse(leak).success).toBe(false);
    }
  });

  it('nor does an event', () => {
    const played = { type: 'CARD_PLAYED', seat: 1, card: 9 };
    expect(TarneebEventSchema.parse(played)).toEqual(played);
    expect(TarneebEventSchema.safeParse({ ...played, hand: [1, 2] }).success).toBe(false);
    expect(TarneebEventSchema.safeParse({ type: 'CALLED', seat: 1 }).success).toBe(false);
  });
});
