import {
  CreateRoomBodySchema,
  DEFAULT_GAME_TYPE,
  DEFAULT_ROOM_RULES,
  GameTypeQuerySchema,
  GameTypeSchema,
  RoomSetRulesPayloadSchema,
  RulesBodySchema,
  rulesSchemaFor,
  standardRulesFor,
} from './index';

describe('games (LAM-71)', () => {
  it('only Estimation can be chosen, and it is what a request without a game means', () => {
    expect(GameTypeSchema.options).toEqual(['ESTIMATION']);
    expect(DEFAULT_GAME_TYPE).toBe('ESTIMATION');
    expect(GameTypeQuerySchema.parse({})).toEqual({ gameType: 'ESTIMATION' });
  });

  it('every game has standard rules that its own schema accepts', () => {
    for (const gameType of GameTypeSchema.options) {
      expect(rulesSchemaFor(gameType).parse(standardRulesFor(gameType))).toEqual(
        standardRulesFor(gameType),
      );
    }
    expect(standardRulesFor('ESTIMATION')).toBe(DEFAULT_ROOM_RULES);
  });

  it('opens an Estimation room for an older app, which sends no body', () => {
    for (const body of [undefined, null, {}, { gameType: 'ESTIMATION' }]) {
      expect(CreateRoomBodySchema.parse(body)).toEqual({ gameType: 'ESTIMATION' });
    }
  });

  it.each(['TARNEEB', 'TRIX', 'estimation', '', null, 1, ['ESTIMATION']])(
    'refuses the game %j',
    (gameType) => {
      expect(CreateRoomBodySchema.safeParse({ gameType }).success).toBe(false);
      expect(GameTypeQuerySchema.safeParse({ gameType }).success).toBe(false);
      expect(RulesBodySchema.safeParse({ gameType, ruleConfig: DEFAULT_ROOM_RULES }).success).toBe(
        false,
      );
    },
  );

  it('reads a rules body by its game, Estimation when it names none', () => {
    const body = { gameType: 'ESTIMATION', ruleConfig: DEFAULT_ROOM_RULES };
    expect(RulesBodySchema.parse(body)).toEqual(body);
    expect(RulesBodySchema.parse({ ruleConfig: DEFAULT_ROOM_RULES })).toEqual(body);
  });

  it('refuses rules of another game, and says where they are wrong', () => {
    const foreign = RulesBodySchema.safeParse({ ruleConfig: { target: 41, turnSeconds: 30 } });
    expect(foreign.success).toBe(false);
    expect(foreign.error?.issues.map((issue) => issue.path)).toContainEqual([
      'ruleConfig',
      'rounds',
    ]);
  });

  it('room:setRules carries an object; the room’s game checks it', () => {
    expect(RoomSetRulesPayloadSchema.parse({ ruleConfig: { target: 41 } })).toEqual({
      ruleConfig: { target: 41 },
    });
    expect(RoomSetRulesPayloadSchema.safeParse({ ruleConfig: null }).success).toBe(false);
  });
});
