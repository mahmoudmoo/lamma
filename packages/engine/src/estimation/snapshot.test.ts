import { expectEngineError } from '../test-utils';
import { SeededRng } from '../testing/seeded-rng';
import { DEFAULT_RULE_CONFIG } from './config';
import { createMatch, type MatchState } from './match';
import { fromSnapshot, type MatchSnapshot, SNAPSHOT_VERSION, toSnapshot } from './snapshot';

function newMatch(): MatchState {
  const rng = new SeededRng(9);
  return createMatch(DEFAULT_RULE_CONFIG, {
    rng,
    saltSource: (size) => Uint8Array.from({ length: size }, (_, i) => i),
  }).state;
}

type DeepMutable<T> = T extends object ? { -readonly [K in keyof T]: DeepMutable<T[K]> } : T;
type SnapshotData = DeepMutable<MatchSnapshot>;

/** A JSON copy of a fresh snapshot, edited by `edit` (to simulate a corrupted row). */
function tampered(edit: (data: SnapshotData) => void): unknown {
  const data = JSON.parse(JSON.stringify(toSnapshot(newMatch()))) as SnapshotData;
  edit(data);
  return data;
}

describe('match snapshots', () => {
  it('serializes to versioned plain JSON and restores an equal, frozen state', () => {
    const match = newMatch();
    const snapshot = toSnapshot(match);
    expect(snapshot.version).toBe(SNAPSHOT_VERSION);
    expect(Object.isFrozen(snapshot.match)).toBe(false);
    const restored = fromSnapshot(JSON.parse(JSON.stringify(snapshot)));
    expect(restored).toEqual(match);
    expect(Object.isFrozen(restored)).toBe(true);
    expect(Object.isFrozen(restored.round.hands[0])).toBe(true);
    expect(restored.round.config).toBe(restored.config);
  });

  it.each<[string, unknown]>([
    ['a non-object', 'nope'],
    ['an unknown version', tampered((d) => Reflect.set(d, 'version', 2))],
    ['a missing round', tampered((d) => Reflect.deleteProperty(d.match, 'round'))],
    ['an unknown match status', tampered((d) => Reflect.set(d.match, 'status', 'PAUSED'))],
    ['an unknown round phase', tampered((d) => Reflect.set(d.match.round, 'phase', 'BIDDING'))],
    ['a bad dealer', tampered((d) => Reflect.set(d.match, 'dealer', 7))],
    ['a dealer mismatch', tampered((d) => (d.match.round.dealer = d.match.dealer === 0 ? 1 : 0))],
    ['bad totals', tampered((d) => Reflect.set(d.match, 'totals', [0, 0]))],
    ['bad history', tampered((d) => Reflect.set(d.match, 'history', {}))],
    [
      'a deck that no longer matches its commitment',
      tampered((d) => d.match.deal.deckOrder.reverse()),
    ],
    [
      'a duplicated card in a hand',
      tampered((d) => {
        const [first, second] = d.match.round.hands;
        first.splice(0, 1, ...second.slice(0, 1));
      }),
    ],
    ['unreadable hands', tampered((d) => Reflect.set(d.match.round, 'hands', null))],
  ])('rejects %s', (_, snapshot) => {
    expectEngineError(() => fromSnapshot(snapshot), 'INVALID_SNAPSHOT');
  });

  it('re-validates the house rules on load', () => {
    const bad = tampered((d) => (d.match.config.minCall = 0));
    expectEngineError(() => fromSnapshot(bad), 'INVALID_RULE_CONFIG');
  });
});
