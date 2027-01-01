import { estimationGame } from './estimation/game';
import { GAME_TYPES, gameFor, isGameType } from './registry';
import { tarneebGame } from './tarneeb/game';
import { expectEngineError } from './test-utils';
import { trixGame } from './trix/game';

import type { GameType } from './contract/game';

describe('game registry', () => {
  it('finds every game by its own type', () => {
    expect(GAME_TYPES).toEqual(['ESTIMATION', 'TARNEEB', 'TRIX']);
    for (const type of GAME_TYPES) expect(gameFor(type).type).toBe(type);
    expect(gameFor('ESTIMATION')).toBe(estimationGame);
    expect(gameFor('TARNEEB')).toBe(tarneebGame);
    expect(gameFor('TRIX')).toBe(trixGame);
  });

  it.each(['HAND', 'trix', 'estimation', 'tarneeb', '', 'constructor', '__proto__'])(
    'has no game "%s"',
    (type) => {
      expect(isGameType(type)).toBe(false);
      expectEngineError(() => gameFor(type as GameType), 'UNKNOWN_GAME');
    },
  );

  it('recognises a game type in untyped input', () => {
    expect(isGameType('ESTIMATION')).toBe(true);
    expect(isGameType(undefined)).toBe(false);
    expect(isGameType(['ESTIMATION'])).toBe(false);
  });
});
