import {
  CreateRoomBodySchema,
  DEFAULT_GAME_TYPE,
  DEFAULT_ROOM_RULES,
  DEFAULT_TARNEEB_RULES,
  DEFAULT_TRIX_RULES,
  DefaultRulesSchema,
  GameTypeQuerySchema,
  GameTypeSchema,
  parseSupportedGames,
  RoomSetRulesPayloadSchema,
  RulesBodySchema,
  rulesSchemaFor,
  standardRulesFor,
} from './index';

describe('games (LAM-71)', () => {
  it('Estimation is what a request without a game means', () => {
    expect(GameTypeSchema.options).toEqual(['ESTIMATION', 'TARNEEB', 'TRIX']);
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
    expect(standardRulesFor('TARNEEB')).toBe(DEFAULT_TARNEEB_RULES);
    expect(standardRulesFor('TRIX')).toBe(DEFAULT_TRIX_RULES);
  });

  it('opens a Tarneeb room for an app that asks for one', () => {
    expect(CreateRoomBodySchema.parse({ gameType: 'TARNEEB' })).toEqual({ gameType: 'TARNEEB' });
  });

  it('opens an Estimation room for an older app, which sends no body', () => {
    for (const body of [undefined, null, {}, { gameType: 'ESTIMATION' }]) {
      expect(CreateRoomBodySchema.parse(body)).toEqual({ gameType: 'ESTIMATION' });
    }
  });

  it.each(['tarneeb', 'trix', 'HAND', 'estimation', '', null, 1, ['ESTIMATION']])(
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
    const tarneeb = { gameType: 'TARNEEB', ruleConfig: DEFAULT_TARNEEB_RULES };
    expect(RulesBodySchema.parse(tarneeb)).toEqual(tarneeb);
  });

  it('never reads the rules of one game as those of another', () => {
    expect(rulesSchemaFor('ESTIMATION').safeParse(DEFAULT_TARNEEB_RULES).success).toBe(false);
    expect(rulesSchemaFor('TARNEEB').safeParse(DEFAULT_ROOM_RULES).success).toBe(false);
    expect(rulesSchemaFor('TRIX').safeParse(DEFAULT_TARNEEB_RULES).success).toBe(false);
    expect(rulesSchemaFor('ESTIMATION').safeParse(DEFAULT_TRIX_RULES).success).toBe(false);
    for (const ruleConfig of [DEFAULT_ROOM_RULES, DEFAULT_TARNEEB_RULES, DEFAULT_TRIX_RULES]) {
      expect(DefaultRulesSchema.parse({ ruleConfig, custom: false }).ruleConfig).toEqual(
        ruleConfig,
      );
    }
  });

  it('knows which games an app can show: Estimation for one that does not say (LAM-74)', () => {
    for (const silent of [undefined, null, '', 7, {}, [], ['HAND'], 'HAND']) {
      expect(parseSupportedGames(silent)).toEqual(['ESTIMATION']);
    }
    for (const declared of ['ESTIMATION,TARNEEB', ' TARNEEB ,HAND', ['TARNEEB', 7, 'HAND']]) {
      expect(parseSupportedGames(declared)).toEqual(['ESTIMATION', 'TARNEEB']);
    }
    expect(parseSupportedGames('TRIX, TARNEEB')).toEqual(['ESTIMATION', 'TARNEEB', 'TRIX']);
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
