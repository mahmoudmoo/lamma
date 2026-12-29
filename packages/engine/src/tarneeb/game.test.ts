import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { resolveTarneebRuleConfig, type TarneebRuleConfig } from './config';
import { tarneebGame } from './game';
import { bid, legalStep, seededSource } from './test-helpers';

import type { BotDifficulty } from '../contract/game';
import type { TarneebMatchState } from './match';

const start = (config = resolveTarneebRuleConfig()): TarneebMatchState =>
  tarneebGame.start(config, seededSource(4), 3).state;

describe('tarneebGame', () => {
  it('§5.6 uses the room’s timer for a bid and for a card', () => {
    const state = start(resolveTarneebRuleConfig({ turnTimeoutMs: 15_000 }));
    expect(tarneebGame.turnTimeoutMs(start())).toBe(30_000);
    expect(tarneebGame.turnTimeoutMs(state)).toBe(15_000);
    const playing = legalStep(tarneebGame.apply(state, 0, bid(13, 'spades'))).state;
    expect(playing.round.phase).toBe('PLAYING');
    expect(tarneebGame.turnTimeoutMs(playing)).toBe(15_000);
  });

  it('refuses the rules of another game', () => {
    expectEngineError(
      () => start({ rounds: 18, minCall: 4 } as unknown as TarneebRuleConfig),
      'INVALID_RULE_CONFIG',
    );
  });

  it('logs the call, team tricks and team scores of a scored round', () => {
    const state = legalStep(tarneebGame.apply(start(), 0, bid(13, 'spades'))).state;
    const { deckOrder, salt, commitment } = state.deal;
    expect(
      tarneebGame.roundLog(state, [
        { type: 'ROUND_STARTED', roundNumber: 1, dealer: 3, commitment },
        { type: 'TURN', seat: 0 },
        { type: 'ROUND_SCORED', roundNumber: 1, scores: [-26, 4], totals: [-26, 4] },
        { type: 'DECK_REVEALED', roundNumber: 1, commitment, deckOrder, salt },
      ]),
    ).toEqual([
      { kind: 'start', number: 1, dealer: 3, commitment },
      {
        kind: 'score',
        number: 1,
        call: { buyer: 0, contract: { tricks: 13, trump: 'spades' } },
        tricks: [0, 0],
        scores: [-26, 4],
      },
      { kind: 'reveal', number: 1, deckOrder, salt },
    ]);
  });
});

describe('TARNEEB_RULES §8 — the bot behind the contract', () => {
  it('gets the seat’s round view, and both levels bid the same from it', () => {
    const state = start();
    const view = tarneebGame.viewFor(state, 0);
    const legal = tarneebGame.legalActions(state, 0);
    const decide = (level: BotDifficulty) =>
      tarneebGame.decideBot(view, legal, level, new SeededRng(1));
    expect(legal).toContainEqual(decide('normal'));
    expect(decide('easy')).toEqual(decide('normal'));
  });

  it('refuses a view that carries the hands', () => {
    const state = start();
    const view = tarneebGame.viewFor(state, 0);
    const leaky = { ...view, round: { ...view.round, hands: state.round.hands } };
    expectEngineError(
      () =>
        tarneebGame.decideBot(
          leaky,
          tarneebGame.legalActions(state, 0),
          'normal',
          new SeededRng(1),
        ),
      'INVALID_BOT_INPUT',
    );
  });
});
