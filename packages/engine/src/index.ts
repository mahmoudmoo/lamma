/**
 * Estimation rules engine (pure TypeScript, no I/O). The rules arrive issue by issue, starting
 * with cards, the fair shuffle and the deal in LAM-54; every rule cites its GAME_RULES section.
 */

/** GAME_RULES §1 — four seats around the table, always (bots fill empty seats). */
export const SEAT_COUNT = 4;

/** GAME_RULES §1 — one standard 52-card deck. */
export const DECK_SIZE = 52;

/** GAME_RULES §2 — each seat is dealt exactly 13 cards, so there are 13 tricks per round. */
export const HAND_SIZE = DECK_SIZE / SEAT_COUNT;
