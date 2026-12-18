/**
 * The Postgres SQLSTATE behind a rejected Prisma query. With the `pg` driver adapter, the original
 * code travels in `meta.driverAdapterError.cause.originalCode`; unique violations also surface as
 * Prisma's own P2002.
 */
export function sqlStateOf(error: unknown): string | undefined {
  if (typeof error !== 'object' || error === null) return undefined;
  const meta: unknown = (error as { meta?: unknown }).meta;
  if (typeof meta !== 'object' || meta === null) return undefined;
  const adapterError: unknown = (meta as { driverAdapterError?: unknown }).driverAdapterError;
  if (typeof adapterError !== 'object' || adapterError === null) return undefined;
  const cause: unknown = (adapterError as { cause?: unknown }).cause;
  if (typeof cause !== 'object' || cause === null) return undefined;
  const code: unknown = (cause as { originalCode?: unknown }).originalCode;
  return typeof code === 'string' ? code : undefined;
}

export const UNIQUE_VIOLATION = '23505';
export const CHECK_VIOLATION = '23514';

/** Awaits a query that must fail and returns its SQLSTATE. */
export async function rejectionSqlState(query: Promise<unknown>): Promise<string | undefined> {
  try {
    await query;
  } catch (error) {
    return sqlStateOf(error);
  }
  throw new Error('Expected the query to be rejected by the database');
}
