/**
 * Machine-readable reasons the engine rejects an input. The API maps them to error responses.
 *
 * - Construction errors (`INVALID_*` except `INVALID_ACTION`) are programming errors and are thrown.
 * - Move errors (LAM-55, GAME_RULES §3–§4) are a player trying something illegal; `apply` returns
 *   them instead of throwing, so the gateway can answer the client without a try/catch.
 */
export type EngineErrorCode =
  | 'INVALID_CARD'
  | 'INVALID_DECK'
  | 'INVALID_SEAT'
  | 'INVALID_RNG_BOUND'
  | 'INVALID_RULE_CONFIG'
  | 'INVALID_ROUND_RESULT'
  | 'INVALID_SNAPSHOT'
  // LAM-57 — a bot was handed more than its own seat view (Engineering Standards §10).
  | 'INVALID_BOT_INPUT'
  // Move errors — GAME_RULES §3–§5.
  | 'INVALID_ACTION'
  | 'WRONG_PHASE'
  | 'NOT_YOUR_TURN'
  | 'ALREADY_PASSED'
  | 'CALL_TOO_LOW'
  | 'CALL_NOT_HIGHER'
  | 'MUST_CALL'
  | 'DASH_CALL_NOT_ALLOWED'
  | 'DASH_CALL_LIMIT'
  | 'ESTIMATE_OUT_OF_RANGE'
  | 'RISK_TOTAL_13'
  | 'CARD_NOT_IN_HAND'
  | 'MUST_FOLLOW_SUIT'
  // Tarneeb's bidding — TARNEEB_RULES §3.1–§3.2.
  | 'BID_TOO_LOW'
  | 'BID_NOT_HIGHER'
  | 'NO_ROUND_IN_PROGRESS'
  | 'ROUND_IN_PROGRESS'
  | 'MATCH_OVER'
  // LAM-70 — the game contract.
  | 'MATCH_NOT_OVER'
  | 'UNKNOWN_GAME';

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
