import { expectEngineError } from '../test-utils';
import { createTrixMatch } from './match';
import { fromTrixSnapshot, toTrixSnapshot } from './snapshot';
import { seededSource, SOLO } from './test-helpers';

const snapshot = () =>
  JSON.parse(JSON.stringify(toTrixSnapshot(createTrixMatch(SOLO, seededSource(2), 1).state))) as {
    game: string;
    version: number;
    match: Record<string, unknown> & { round: Record<string, unknown>; totals: number[] };
  };

describe('Trix snapshots', () => {
  it('restores a fresh match', () => {
    const stored = snapshot();
    expect(toTrixSnapshot(fromTrixSnapshot(stored))).toEqual(stored);
  });

  it.each([
    ['another game', (s: ReturnType<typeof snapshot>) => ({ ...s, game: 'TARNEEB' })],
    ['another version', (s: ReturnType<typeof snapshot>) => ({ ...s, version: 2 })],
    [
      'no round',
      (s: ReturnType<typeof snapshot>) => ({ ...s, match: { ...s.match, round: null } }),
    ],
    [
      'a bad phase',
      (s: ReturnType<typeof snapshot>) => ({
        ...s,
        match: { ...s.match, round: { ...s.match.round, phase: 'BIDDING' } },
      }),
    ],
    [
      'a bad dealer',
      (s: ReturnType<typeof snapshot>) => ({ ...s, match: { ...s.match, dealer: 9 } }),
    ],
    [
      'bad totals',
      (s: ReturnType<typeof snapshot>) => ({ ...s, match: { ...s.match, totals: [0, 0] } }),
    ],
    [
      'a bad table',
      (s: ReturnType<typeof snapshot>) => ({
        ...s,
        match: { ...s.match, round: { ...s.match.round, layoutPlays: null } },
      }),
    ],
    [
      'a missing card',
      (s: ReturnType<typeof snapshot>) => ({
        ...s,
        match: {
          ...s.match,
          round: { ...s.match.round, hands: [[], [], [], []] },
        },
      }),
    ],
  ])('refuses %s', (_, corrupt) => {
    expectEngineError(() => fromTrixSnapshot(corrupt(snapshot())), 'INVALID_SNAPSHOT');
  });

  it('refuses a snapshot that is not one', () => {
    expectEngineError(() => fromTrixSnapshot(null), 'INVALID_SNAPSHOT');
  });
});
