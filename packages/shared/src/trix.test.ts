import { actionSchemaFor, MatchViewPayloadSchema } from './match';
import { DEFAULT_TRIX_RULES, TrixRulesSchema } from './rules';
import { TrixEventSchema, TrixMatchViewSchema } from './trix';

const HEX = 'ab'.repeat(32);
const CONFIG = { complex: false, doubling: true, turnTimeoutMs: 30_000 };
const VIEW = {
  config: CONFIG,
  status: 'IN_ROUND',
  roundNumber: 1,
  kingdom: 1,
  dealer: 3,
  commitment: HEX,
  totals: [0, 0, 0, 0],
  history: [],
  ranking: null,
  round: {
    seat: 0,
    hand: [1, 2, 3],
    config: CONFIG,
    dealer: 3,
    king: 2,
    played: ['KING'],
    phase: 'DOUBLING',
    turn: 0,
    contract: 'QUEENS',
    doubles: [{ seat: 2, card: 36 }],
    answered: [2, 3],
    handSizes: [13, 13, 13, 13],
    currentTrick: [],
    completedTricks: [],
    tricksWon: [0, 0, 0, 0],
    rows: [null, { low: 10, high: 12 }, null, null],
    layoutPlays: [],
    finished: [],
  },
};

describe('Trix on the wire (LAM-95)', () => {
  it('parses a seat view and refuses a field nobody described', () => {
    expect(TrixMatchViewSchema.parse(VIEW)).toEqual(VIEW);
    expect(
      TrixMatchViewSchema.safeParse({ ...VIEW, round: { ...VIEW.round, hands: [[1]] } }).success,
    ).toBe(false);
    expect(TrixMatchViewSchema.safeParse({ ...VIEW, deal: {} }).success).toBe(false);
  });

  it('carries the view in a match:view payload', () => {
    const payload = {
      matchId: '6f9619ff-8b86-4d01-b42d-00cf4fc964ff',
      seat: 0,
      version: 3,
      deadline: null,
      gameType: 'TRIX',
      legal: [{ type: 'DOUBLE', cards: [] }],
      view: VIEW,
    };
    expect(MatchViewPayloadSchema.parse(payload)).toEqual(payload);
  });

  it('parses every kind of move and refuses others', () => {
    const schema = actionSchemaFor('TRIX');
    for (const action of [
      { type: 'CHOOSE_CONTRACT', contract: 'COMPLEX' },
      { type: 'DOUBLE', cards: [37, 10] },
      { type: 'PLAY_CARD', card: 0 },
      { type: 'PASS' },
    ]) {
      expect(schema.parse(action)).toEqual(action);
    }
    for (const action of [
      { type: 'CHOOSE_CONTRACT', contract: 'SANS' },
      { type: 'DOUBLE', cards: [1, 2, 3, 4, 5, 6] },
      { type: 'BID', tricks: 7, trump: 'clubs' },
    ]) {
      expect(schema.safeParse(action).success).toBe(false);
    }
  });

  it('parses the events, strictly', () => {
    const events = [
      { type: 'ROUND_STARTED', roundNumber: 1, dealer: 3, king: 0, commitment: HEX },
      { type: 'CONTRACT_CHOSEN', seat: 0, contract: 'TRIX' },
      { type: 'DOUBLED', seat: 1, cards: [] },
      { type: 'PASSED', seat: 2 },
      { type: 'PLAYER_OUT', seat: 2, place: 1 },
      { type: 'ROUND_ENDED' },
      {
        type: 'ROUND_SCORED',
        roundNumber: 1,
        scores: [200, 150, 100, 50],
        totals: [200, 150, 100, 50],
      },
    ];
    for (const event of events) expect(TrixEventSchema.parse(event)).toEqual(event);
    expect(TrixEventSchema.safeParse({ type: 'ROUND_ENDED', hands: [] }).success).toBe(false);
  });

  it('has standard rules: solo, doubling, 30 seconds', () => {
    expect(DEFAULT_TRIX_RULES).toEqual({ complex: false, doubling: true, turnSeconds: 30 });
    expect(TrixRulesSchema.safeParse({ ...DEFAULT_TRIX_RULES, turnSeconds: 20 }).success).toBe(
      false,
    );
    expect(TrixRulesSchema.safeParse({ complex: true }).success).toBe(false);
  });
});
