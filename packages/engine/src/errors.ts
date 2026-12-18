/** Machine-readable reasons the engine rejects an input. The API maps them to error responses. */
export type EngineErrorCode =
  'INVALID_CARD' | 'INVALID_DECK' | 'INVALID_SEAT' | 'INVALID_RNG_BOUND' | 'INVALID_RULE_CONFIG';

/**
 * The only error the engine throws on bad input. A typed code (instead of message matching) lets the
 * API and the tests tell an illegal move from a programming error without parsing strings.
 */
export class EngineError extends Error {
  public override readonly name = 'EngineError';

  public constructor(
    public readonly code: EngineErrorCode,
    message: string,
  ) {
    super(message);
  }
}
