import { expectEngineError } from '../test-utils';
import { assertNoSecrets, SECRET_FIELDS } from './secrets';

describe('assertNoSecrets (Engineering Standards §10)', () => {
  it('accepts a view with only its own hand', () => {
    expect(() => {
      assertNoSecrets({ seat: 0, hand: [1, 2, 3], turn: 0 });
    }).not.toThrow();
  });

  it.each(SECRET_FIELDS)('rejects a view carrying "%s"', (field) => {
    expectEngineError(() => {
      assertNoSecrets({ seat: 0, hand: [], [field]: [] });
    }, 'INVALID_BOT_INPUT');
  });
});
