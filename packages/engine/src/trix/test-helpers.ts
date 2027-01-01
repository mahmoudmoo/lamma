import { type Card, type Seat } from '../core/cards';
import { type Hands } from '../core/deal';
import { EngineError, type EngineErrorCode } from '../core/errors';
import { type DealSource } from '../core/fair-deal';
import { SeededRng } from '../testing/seeded-rng';
import { DEFAULT_TRIX_RULE_CONFIG, resolveTrixRuleConfig, type TrixRuleConfig } from './config';
import { type TrixContract } from './contracts';
import {
  applyTrixRound,
  createTrixRound,
  type TrixAction,
  type TrixRoundState,
  type TrixRoundStep,
} from './round';

/** A repeatable deal source, salt included (test helper). */
export function seededSource(seed: number): DealSource {
  const rng = new SeededRng(seed);
  return {
    rng,
    saltSource: (size) => Uint8Array.from({ length: size }, () => rng.randomInt(256)),
  };
}

/** The step of a legal move; fails the test with the engine's reason otherwise. */
export function legalStep<T extends object>(outcome: T | EngineError): T {
  if (outcome instanceof EngineError) throw new Error(`${outcome.code}: ${outcome.message}`);
  return outcome;
}

/** Asserts that a move was refused with `code` (moves return errors, they do not throw them). */
export function expectRefused(outcome: object, code: EngineErrorCode): void {
  expect(outcome).toBeInstanceOf(EngineError);
  expect((outcome as EngineError).code).toBe(code);
}

export const choose = (contract: TrixContract): TrixAction => ({
  type: 'CHOOSE_CONTRACT',
  contract,
});
export const double = (...cards: Card[]): TrixAction => ({ type: 'DOUBLE', cards });
export const play = (card: Card): TrixAction => ({ type: 'PLAY_CARD', card });
export const PASS: TrixAction = { type: 'PASS' };

export const SEATS: readonly Seat[] = [0, 1, 2, 3];
export const SOLO = DEFAULT_TRIX_RULE_CONFIG;
export const COMPLEX = resolveTrixRuleConfig({ complex: true });
export const NO_DOUBLING = resolveTrixRuleConfig({ doubling: false });

/** One suit per seat: seat 0 holds the clubs, 1 the diamonds, 2 the hearts, 3 the spades. */
export const ONE_SUIT_EACH = [0, 13, 26, 39].map((first) =>
  Array.from({ length: 13 }, (_, i) => first + i),
) as unknown as Hands;

/** A round where `king` (dealer 3) is about to choose. */
export function roundOf(
  hands: Hands,
  {
    king = 0,
    played = [],
    config = SOLO,
  }: {
    king?: Seat;
    played?: readonly TrixContract[];
    config?: TrixRuleConfig;
  } = {},
): TrixRoundState {
  return createTrixRound(3, king, played, hands, config);
}

/** Applies moves in order, each by the seat whose turn it is. */
export function moves(state: TrixRoundState, ...actions: TrixAction[]): TrixRoundStep {
  let step: TrixRoundStep = { state, events: [] };
  for (const action of actions) {
    step = legalStep(applyTrixRound(step.state, step.state.turn ?? 0, action));
  }
  return step;
}

/** `value`, which the test knows is there; fails the test otherwise. */
export function must<T>(value: T | undefined): T {
  if (value === undefined) throw new Error('Expected a value');
  return value;
}
