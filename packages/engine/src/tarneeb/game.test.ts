import { type Seat } from '../core/cards';
import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { resolveTarneebRuleConfig, type TarneebRuleConfig } from './config';
import { tarneebGame } from './game';
import { bid, legalStep, PASS, seededSource } from './test-helpers';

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

describe('TARNEEB_RULES §8 — the placeholder bot (until LAM-73)', () => {
  const decide = (state: TarneebMatchState, seat: Seat, seed: number) =>
    tarneebGame.decideBot(
      tarneebGame.viewFor(state, seat),
      tarneebGame.legalActions(state, seat),
      'normal',
      new SeededRng(seed),
    );

  it('opens with a minimum bid and passes once anyone has bid', () => {
    const state = start();
    for (let seed = 0; seed < 20; seed++) {
      expect(decide(state, 0, seed)).toMatchObject({ type: 'BID', tricks: 7 });
    }
    const after = legalStep(tarneebGame.apply(state, 0, bid(7, 'clubs'))).state;
    expect(decide(after, 1, 1)).toEqual(PASS);
  });

  it('refuses anything but a seat view, and a seat with no legal move', () => {
    const state = start();
    const view = tarneebGame.viewFor(state, 0);
    const legal = tarneebGame.legalActions(state, 0);
    const leaky = { ...view, round: { ...view.round, hands: state.round.hands } };
    expectEngineError(
      () => tarneebGame.decideBot(leaky, legal, 'normal', new SeededRng(1)),
      'INVALID_BOT_INPUT',
    );
    expectEngineError(
      () => tarneebGame.decideBot(view, [], 'normal', new SeededRng(1)),
      'INVALID_BOT_INPUT',
    );
  });
});
