import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { resolveTrixRuleConfig, type TrixRuleConfig } from './config';
import { trixGame } from './game';
import { choose, legalStep, seededSource } from './test-helpers';

import type { TrixMatchState } from './match';

const start = (config = resolveTrixRuleConfig()): TrixMatchState =>
  trixGame.start(config, seededSource(4), 3).state;

describe('trixGame', () => {
  it('uses the room’s timer for every move', () => {
    expect(trixGame.turnTimeoutMs(start())).toBe(30_000);
    expect(trixGame.turnTimeoutMs(start(resolveTrixRuleConfig({ turnTimeoutMs: 15_000 })))).toBe(
      15_000,
    );
  });

  it('refuses the rules of another game', () => {
    expectEngineError(
      () => start({ rounds: 18 } as unknown as TrixRuleConfig),
      'INVALID_RULE_CONFIG',
    );
  });

  it('logs the king, the game, doubles, tricks and scores of a scored round', () => {
    const state = start();
    const king = state.round.king;
    const chosen = legalStep(trixGame.apply(state, king, choose('TRICKS'))).state;
    expect(
      trixGame.roundLog(chosen, [
        { type: 'ROUND_SCORED', roundNumber: 1, scores: [0, 0, 0, 0], totals: [0, 0, 0, 0] },
        { type: 'TURN', seat: king },
      ]),
    ).toEqual([
      {
        kind: 'score',
        number: 1,
        call: { king, contract: 'TRICKS', doubles: [], finished: [] },
        tricks: [0, 0, 0, 0],
        scores: [0, 0, 0, 0],
      },
    ]);
  });

  it('lets the bot decide from the round part of its view', () => {
    const state = start();
    const king = state.round.king;
    const action = trixGame.decideBot(
      trixGame.viewFor(state, king),
      trixGame.legalActions(state, king),
      'normal',
      new SeededRng(1),
    );
    expect(action.type).toBe('CHOOSE_CONTRACT');
  });
});
