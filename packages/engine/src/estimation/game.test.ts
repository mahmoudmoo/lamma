import { EngineError } from '../core/errors';
import { type DealSource } from '../core/fair-deal';
import { gameFor } from '../registry';
import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import savedMatches from './__fixtures__/snapshots-v1.json';
import { DEFAULT_RULE_CONFIG, resolveRuleConfig, type RuleConfig } from './config';
import { estimationGame } from './game';

import type { FinalStandings } from '../contract/game';
import type { MatchEvent, MatchState } from './match';

/**
 * Matches saved by the engine as it was before the game contract (LAM-70, `main` at 5bb23d7), and
 * how that engine played each on: four normal bots, with `SeededRng(seed)` for deals and salts.
 * Never regenerate this file: production holds snapshots in exactly this format.
 */
interface SavedMatch {
  readonly at: string;
  readonly snapshot: unknown;
  readonly playedOn: { readonly seed: number; readonly moves: number } & FinalStandings;
}
const SAVED = savedMatches as unknown as readonly SavedMatch[];

function sourceOf(rng: SeededRng): DealSource {
  return { rng, saltSource: (n) => Uint8Array.from({ length: n }, () => rng.randomInt(256)) };
}

describe('snapshots saved before the game contract', () => {
  const game = gameFor('ESTIMATION');

  // Since the Dash Call question (GAME_RULES §3.3, Dec 30) every new round opens with 4 more moves,
  // so a saved match no longer plays on move for move as it did: it loads, keeps its format and
  // plays to the end under today's rules.
  it.each(SAVED.map((saved) => [saved.at, saved] as const))(
    'loads one saved %s, and plays it on to the end',
    (_, { snapshot, playedOn }) => {
      let state = game.fromSnapshot(snapshot);
      // Still the same format: an older release could load what this one writes.
      expect(game.toSnapshot(state)).toEqual(snapshot);

      const rng = new SeededRng(playedOn.seed);
      const source = sourceOf(rng);
      let moves = 0;
      while (game.status(state) !== 'ENDED') {
        const seat = game.turn(state);
        if (seat === null) {
          state = game.dealNext(state, source).state;
          continue;
        }
        const legal = game.legalActions(state, seat);
        const action = game.decideBot(game.viewFor(state, seat), legal, 'normal', rng);
        const outcome = game.apply(state, seat, action);
        if (outcome instanceof EngineError) throw outcome;
        state = outcome.state;
        moves++;
      }
      expect(moves).toBeGreaterThan(0);
      expect(game.finalStandings(state).ranking).toHaveLength(4);
    },
  );
});

describe('estimationGame', () => {
  const start = (config: RuleConfig = DEFAULT_RULE_CONFIG) =>
    estimationGame.start(config, sourceOf(new SeededRng(4)), 3);

  it('plays by the room rules it is given, and refuses rules it cannot play', () => {
    const { state } = start(resolveRuleConfig({ rounds: 5, turnTimeoutMs: 15_000 }));
    expect(state.config.rounds).toBe(5);
    expect(estimationGame.turnTimeoutMs(state)).toBe(15_000);
    expect(estimationGame.turn(state)).toBe(0);
    expectEngineError(() => start({ ...DEFAULT_RULE_CONFIG, minCall: 0 }), 'INVALID_RULE_CONFIG');
  });

  // Engineering Standards §10 — the strongest form of "a view never leaks": change everything the
  // seat must not know, and its view does not change.
  it('a seat view does not depend on the other hands or on the deck', () => {
    const { state } = start();
    const [own, a, b, c] = state.round.hands;
    const other: MatchState = {
      ...state,
      round: { ...state.round, hands: [own, c, a, b] },
      deal: { ...state.deal, deckOrder: [...state.deal.deckOrder].reverse(), salt: 'x' },
    };
    expect(estimationGame.viewFor(other, 0)).toEqual(estimationGame.viewFor(state, 0));
    expect(estimationGame.viewFor(other, 1)).not.toEqual(estimationGame.viewFor(state, 1));
  });

  it('refuses to let a bot decide from anything but a seat view', () => {
    const { state } = start();
    const view = estimationGame.viewFor(state, 0);
    const leaky = { ...view, round: { ...view.round, hands: state.round.hands } };
    const legal = estimationGame.legalActions(state, 0);
    expectEngineError(
      () => estimationGame.decideBot(leaky, legal, 'normal', new SeededRng(1)),
      'INVALID_BOT_INPUT',
    );
  });

  it('logs the call, estimates, tricks and scores of a scored round', () => {
    const { state } = start();
    const scored: MatchState = { ...state, round: { ...state.round, caller: 2 } };
    const events = [
      { type: 'ROUND_STARTED', roundNumber: 1, dealer: 0, commitment: 'c' },
      { type: 'TURN', seat: 1 },
      { type: 'DECK_REVEALED', roundNumber: 1, commitment: 'c', deckOrder: [1, 2], salt: 's' },
      { type: 'ROUND_SCORED', roundNumber: 1, scores: [], totals: [0, 0, 0, 0] },
    ] as unknown as MatchEvent[];

    expect(estimationGame.roundLog(scored, events)).toEqual([
      { kind: 'start', number: 1, dealer: 0, commitment: 'c' },
      { kind: 'reveal', number: 1, deckOrder: [1, 2], salt: 's' },
      {
        kind: 'score',
        number: 1,
        call: { caller: 2, contract: null },
        estimates: [null, null, null, null],
        tricks: [0, 0, 0, 0],
        scores: [],
      },
    ]);
  });
});
