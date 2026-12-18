import { EngineError, type EngineErrorCode } from './errors';

/** Asserts that `fn` throws an {@link EngineError} with the given code (test helper). */
export function expectEngineError(fn: () => unknown, code: EngineErrorCode): void {
  let error: unknown;
  try {
    fn();
  } catch (caught) {
    error = caught;
  }
  expect(error).toBeInstanceOf(EngineError);
  expect((error as EngineError).code).toBe(code);
}
