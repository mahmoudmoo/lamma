import { resolveRuleConfig, type GameType, type RuleConfig } from '@lamma/engine';
import { RoomRulesSchema } from '@lamma/shared';

/** GAME_RULES ⚙️ — an Estimation room's stored rules as the engine's {@link RuleConfig}. */
export function ruleConfigOf(stored: unknown): RuleConfig {
  const rules = RoomRulesSchema.parse(stored);
  return resolveRuleConfig({
    rounds: rules.rounds,
    minCall: rules.minCall,
    dashCallEnabled: rules.dashCall,
    maxDashCallsPerRound: rules.maxDashCallsPerRound,
    allPass: rules.allPass,
    riskRule: rules.riskRule,
    turnTimeoutMs: rules.turnSeconds * 1000,
    scoring: rules.scoring,
  });
}

/** One translation per game: a {@link GameType} without one does not compile. */
const CONFIG_OF: Readonly<Record<GameType, (stored: unknown) => unknown>> = {
  ESTIMATION: ruleConfigOf,
  // LAM-72 — the engine can play Tarneeb, but its rooms, database value and socket contract come with
  // LAM-74. No request can name it before then; if a match ever did, it must not go live half built.
  TARNEEB: () => {
    throw new Error('Tarneeb rooms are not open yet (LAM-74)');
  },
};

/**
 * A room's stored rules as the config its game starts with. A room stores what its settings screen
 * edits, not the engine's own names, so each game translates its rules here and the live match
 * (`src/match`) never knows them.
 *
 * @throws when the stored rules are not rules of this game, or the game is not open to players yet.
 */
export function gameConfigOf(type: GameType, stored: unknown): unknown {
  // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
  return CONFIG_OF[type](stored);
}
