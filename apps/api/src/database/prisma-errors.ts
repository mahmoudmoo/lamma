import { Prisma } from '../generated/prisma/client';

/** SQLSTATE of a unique-constraint violation. */
export const PG_UNIQUE_VIOLATION = '23505';

/**
 * Reads the Postgres SQLSTATE behind a Prisma error. With the `pg` driver adapter, the original
 * code travels in `meta.driverAdapterError.cause.originalCode`.
 */
export function postgresErrorCode(error: Prisma.PrismaClientKnownRequestError): string | undefined {
  const adapterError: unknown = error.meta?.driverAdapterError;
  if (typeof adapterError !== 'object' || adapterError === null || !('cause' in adapterError)) {
    return undefined;
  }
  const { cause } = adapterError;
  if (typeof cause !== 'object' || cause === null || !('originalCode' in cause)) {
    return undefined;
  }
  return typeof cause.originalCode === 'string' ? cause.originalCode : undefined;
}

/** True for a unique-constraint violation, however the driver adapter reports it. */
export function isUniqueViolation(error: unknown): boolean {
  return (
    error instanceof Prisma.PrismaClientKnownRequestError &&
    (error.code === 'P2002' || postgresErrorCode(error) === PG_UNIQUE_VIOLATION)
  );
}
