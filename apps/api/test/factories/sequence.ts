let counter = 0;

/** Monotonic number for unique test values (usernames, codes, tokens) within one test file. */
export function nextSequence(): number {
  counter += 1;
  return counter;
}
