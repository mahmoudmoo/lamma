import {
  resolveRuleConfig,
  resolveTarneebRuleConfig,
  resolveTrixRuleConfig,
  type GameType,
  type RuleConfig,
  type TarneebRuleConfig,
  type TrixRuleConfig,
} from '@lamma/engine';
import { RoomRulesSchema, TarneebRulesSchema, TrixRulesSchema } from '@lamma/shared';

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

/** TARNEEB_RULES ⚙️ — a Tarneeb room's stored rules as the engine's {@link TarneebRuleConfig}. */
export function tarneebRuleConfigOf(stored: unknown): TarneebRuleConfig {
  const { turnSeconds, ...rules } = TarneebRulesSchema.parse(stored);
  return resolveTarneebRuleConfig({ ...rules, turnTimeoutMs: turnSeconds * 1000 });
}

/** TRIX_RULES ⚙️ — a Trix room's stored rules as the engine's {@link TrixRuleConfig}. */
export function trixRuleConfigOf(stored: unknown): TrixRuleConfig {
  const { turnSeconds, ...rules } = TrixRulesSchema.parse(stored);
  return resolveTrixRuleConfig({ ...rules, turnTimeoutMs: turnSeconds * 1000 });
}

/** One translation per game: a {@link GameType} without one does not compile. */
const CONFIG_OF: Readonly<Record<GameType, (stored: unknown) => unknown>> = {
  ESTIMATION: ruleConfigOf,
  TARNEEB: tarneebRuleConfigOf,
  TRIX: trixRuleConfigOf,
};

/**
 * A room's stored rules as the config its game starts with. A room stores what its settings screen
 * edits, not the engine's own names, so each game translates its rules here and the live match
 * (`src/match`) never knows them.
 *
 * @throws when the stored rules are not rules of this game.
 */
export function gameConfigOf(type: GameType, stored: unknown): unknown {
  // eslint-disable-next-line security/detect-object-injection -- a GameType is a key of the record
  return CONFIG_OF[type](stored);
}
