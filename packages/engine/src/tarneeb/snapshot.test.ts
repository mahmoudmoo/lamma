import { gameFor } from '../registry';
import { expectEngineError } from '../test-utils';
import { DEFAULT_TARNEEB_RULE_CONFIG } from './config';
import { createTarneebMatch } from './match';
import { fromTarneebSnapshot, type TarneebSnapshot, toTarneebSnapshot } from './snapshot';
import { seededSource } from './test-helpers';

const newMatch = () => createTarneebMatch(DEFAULT_TARNEEB_RULE_CONFIG, seededSource(9), 1).state;

type Mutable<T> = T extends object ? { -readonly [K in keyof T]: Mutable<T[K]> } : T;

/** A fresh snapshot edited by `edit`, as a corrupted row would be. */
function tampered(edit: (data: Mutable<TarneebSnapshot>) => void): unknown {
  const data = toTarneebSnapshot(newMatch()) as Mutable<TarneebSnapshot>;
  edit(data);
  return data;
}

describe('Tarneeb snapshots', () => {
  it('restores an equal, frozen match from plain JSON', () => {
    const match = newMatch();
    const restored = fromTarneebSnapshot(JSON.parse(JSON.stringify(toTarneebSnapshot(match))));
    expect(restored).toEqual(match);
    expect(Object.isFrozen(restored.round.hands[0])).toBe(true);
  });

  it.each<[string, unknown]>([
    ['a non-object', 'nope'],
    ['a snapshot without its game', tampered((d) => Reflect.deleteProperty(d, 'game'))],
    ['an unknown version', tampered((d) => Reflect.set(d, 'version', 2))],
    ['a missing round', tampered((d) => Reflect.deleteProperty(d.match, 'round'))],
    ['an unknown status', tampered((d) => Reflect.set(d.match, 'status', 'PAUSED'))],
    ['a phase of another game', tampered((d) => Reflect.set(d.match.round, 'phase', 'CALLING'))],
    ['a status that denies its phase', tampered((d) => (d.match.status = 'ENDED'))],
    ['a dealer mismatch', tampered((d) => (d.match.round.dealer = 0))],
    ['totals per seat', tampered((d) => Reflect.set(d.match, 'totals', [0, 0, 0, 0]))],
    ['a deck that breaks its commitment', tampered((d) => d.match.deal.deckOrder.reverse())],
    [
      'a card held twice',
      tampered((d) => d.match.round.hands[0].splice(0, 1, d.match.round.hands[1][0] ?? 0)),
    ],
  ])('refuses %s', (_, snapshot) => {
    expectEngineError(() => fromTarneebSnapshot(snapshot), 'INVALID_SNAPSHOT');
  });

  it('checks the house rules again', () => {
    const bad = tampered((d) => (d.match.config.minBid = 0));
    expectEngineError(() => fromTarneebSnapshot(bad), 'INVALID_RULE_CONFIG');
  });

  it('neither game loads a match of the other', () => {
    const [estimation, tarneeb] = [gameFor('ESTIMATION'), gameFor('TARNEEB')];
    const source = seededSource(2);
    const saved = estimation.toSnapshot(estimation.start(undefined, source, 0).state);
    expectEngineError(() => tarneeb.fromSnapshot(saved), 'INVALID_SNAPSHOT');
    expectEngineError(
      () => estimation.fromSnapshot(toTarneebSnapshot(newMatch())),
      'INVALID_SNAPSHOT',
    );
  });
});
