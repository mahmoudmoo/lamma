import { CardIdSchema } from './deck';
import {
  actionSchemaFor,
  BETWEEN_ROUNDS_MS,
  BOT_DELAY_MAX_MS,
  BOT_DELAY_MIN_MS,
  MATCH_NAMESPACE,
  MatchAckSchema,
  MatchActionPayloadSchema,
  MatchClientEvent,
  MATCH_ACTION_RATE_LIMIT,
  MATCH_ACTION_RATE_WINDOW_MS,
  MatchErrorCode,
  MatchErrorPayloadSchema,
  MatchEventPayloadSchema,
  MatchJoinPayloadSchema,
  MatchServerEvent,
  MatchViewPayloadSchema,
  TrumpSchema,
} from './match';

const MATCH = '7d1b2c64-34a8-4c5e-9a2f-3f2a9b8c1d10';

describe('match', () => {
  it('names its namespace and events', () => {
    expect(MATCH_NAMESPACE).toBe('/match');
    expect(MatchClientEvent).toEqual({ JOIN: 'match:join', ACTION: 'match:action' });
    expect(MatchServerEvent).toEqual({
      VIEW: 'match:view',
      EVENT: 'match:event',
      ERROR: 'match:error',
    });
    expect(Object.keys(MatchErrorCode)).toContain('ILLEGAL_ACTION');
    expect(MatchErrorCode.RATE_LIMITED).toBe('RATE_LIMITED');
  });

  it('limits game intents to 5 per second (Standards §10)', () => {
    expect([MATCH_ACTION_RATE_LIMIT, MATCH_ACTION_RATE_WINDOW_MS]).toEqual([5, 1000]);
  });

  it('times bot moves like GAME_RULES §8', () => {
    expect([BOT_DELAY_MIN_MS, BOT_DELAY_MAX_MS]).toEqual([600, 1200]);
    expect(BETWEEN_ROUNDS_MS).toBeGreaterThan(0);
  });

  it('accepts card ids 0 to 51 only', () => {
    expect(CardIdSchema.safeParse(0).success).toBe(true);
    expect(CardIdSchema.safeParse(51).success).toBe(true);
    expect(CardIdSchema.safeParse(52).success).toBe(false);
    expect(CardIdSchema.safeParse(1.5).success).toBe(false);
    expect(TrumpSchema.options).toEqual(['clubs', 'diamonds', 'hearts', 'spades', 'sans']);
  });

  it('parses every kind of Estimation move and refuses others', () => {
    const schema = actionSchemaFor('ESTIMATION');
    for (const action of [
      { type: 'PASS' },
      { type: 'CALL', tricks: 5, trump: 'sans' },
      { type: 'DASH_CALL' },
      { type: 'NO_DASH_CALL' },
      { type: 'ESTIMATE', tricks: 0 },
      { type: 'PLAY_CARD', card: 12 },
    ]) {
      expect(schema.parse(action)).toEqual(action);
    }
    for (const action of [
      { type: 'CALL', tricks: 5, trump: 'stars' },
      { type: 'DEAL' },
      { type: 'BID', tricks: 7, trump: 'spades' },
    ]) {
      expect(schema.safeParse(action).success).toBe(false);
    }
  });

  it('parses every kind of Tarneeb move, drops unknown fields and refuses others (LAM-74)', () => {
    const schema = actionSchemaFor('TARNEEB');
    for (const action of [
      { type: 'PASS' },
      { type: 'BID', tricks: 7, trump: 'clubs' },
      { type: 'PLAY_CARD', card: 51 },
    ]) {
      expect(schema.parse({ ...action, seat: 2 })).toEqual(action);
    }
    for (const action of [
      { type: 'BID', tricks: 7, trump: 'sans' },
      { type: 'BID', tricks: 14, trump: 'spades' },
      { type: 'BID', tricks: 7 },
      { type: 'CALL', tricks: 7, trump: 'spades' },
      { type: 'DASH_CALL' },
      { type: 'NO_DASH_CALL' },
      { type: 'ESTIMATE', tricks: 3 },
      { type: 'PLAY_CARD', card: 52 },
    ]) {
      expect(schema.safeParse(action).success).toBe(false);
    }
  });

  it('parses join and action payloads', () => {
    expect(MatchJoinPayloadSchema.parse({ matchId: MATCH })).toEqual({ matchId: MATCH });
    expect(MatchJoinPayloadSchema.safeParse({ matchId: 'x' }).success).toBe(false);
    expect(
      MatchActionPayloadSchema.parse({ matchId: MATCH, action: { type: 'PASS' }, clientSeq: 3 }),
    ).toEqual({ matchId: MATCH, action: { type: 'PASS' }, clientSeq: 3 });
    expect(
      MatchActionPayloadSchema.safeParse({
        matchId: MATCH,
        action: { type: 'PASS' },
        clientSeq: -1,
      }).success,
    ).toBe(false);
    for (const action of [undefined, null, 'PASS', {}, { type: 1 }]) {
      expect(
        MatchActionPayloadSchema.safeParse({ matchId: MATCH, action, clientSeq: 1 }).success,
      ).toBe(false);
    }
  });

  it('describes errors, acks, views and events', () => {
    expect(MatchErrorPayloadSchema.parse({ clientSeq: null, code: 'X', message: 'm' })).toEqual({
      clientSeq: null,
      code: 'X',
      message: 'm',
    });
    expect(MatchAckSchema.parse({ ok: true, seat: 2 })).toEqual({ ok: true, seat: 2 });
    expect(
      MatchAckSchema.parse({ ok: false, error: { code: 'NOT_IN_MATCH', message: 'm' } }).ok,
    ).toBe(false);
    const view = {
      matchId: MATCH,
      gameType: 'ESTIMATION',
      seat: 1,
      version: 4,
      deadline: '2026-12-18T10:00:00.000Z',
      legal: [{ type: 'PASS' }],
      view: {
        status: 'IN_ROUND',
        roundNumber: 1,
        commitment: 'c',
        totals: [0, 0, 0, 0],
        round: { seat: 1, turn: 1, hand: [1, 2, 3] },
      },
    };
    expect(MatchViewPayloadSchema.parse(view)).toEqual(view);
    // The same view under another game's name is not that game's view.
    expect(MatchViewPayloadSchema.safeParse({ ...view, gameType: 'TARNEEB' }).success).toBe(false);
    expect(
      MatchEventPayloadSchema.parse({
        matchId: MATCH,
        version: 1,
        event: { type: 'TURN', seat: 0 },
      }),
    ).toEqual({ matchId: MATCH, version: 1, event: { type: 'TURN', seat: 0 } });
  });
});
