import { EngineError } from '../../core/errors';
import { c } from '../../test-utils';
import { viewFor, type SeatView } from '../round';
import { assertSeatViewOnly, checkBotInput } from './bot';
import { roundFor } from './bot-test-helpers';

const hand = [c('spades', 14), c('hearts', 2)];
const round = roundFor(0, [
  ...hand,
  ...[3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13].map((rank) => c('clubs', rank)),
]);

describe('bot input (Engineering Standards §10)', () => {
  it('accepts a seat view built by viewFor', () => {
    expect(() => {
      assertSeatViewOnly(viewFor(round, 0));
    }).not.toThrow();
  });

  it.each(['hands', 'deal', 'deckOrder', 'salt'])('rejects an input carrying "%s"', (field) => {
    const leaky = { ...viewFor(round, 0), [field]: [] };
    expect(() => {
      assertSeatViewOnly(leaky);
    }).toThrow(EngineError);
  });

  it('rejects the full round state cast to a seat view (other hands inside)', () => {
    let error: unknown;
    try {
      assertSeatViewOnly(round as unknown as SeatView);
    } catch (caught) {
      error = caught;
    }
    expect((error as EngineError).code).toBe('INVALID_BOT_INPUT');
  });

  it('rejects an empty list of legal moves', () => {
    expect(() => {
      checkBotInput(viewFor(round, 0), []);
    }).toThrow(/no legal move/);
  });
});
