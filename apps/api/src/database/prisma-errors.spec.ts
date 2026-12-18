import { Prisma } from '../generated/prisma/client';
import { isUniqueViolation, postgresErrorCode } from './prisma-errors';

function knownError(code: string, meta?: Record<string, unknown>) {
  return new Prisma.PrismaClientKnownRequestError('boom', {
    code,
    clientVersion: 'test',
    ...(meta === undefined ? {} : { meta }),
  });
}

describe('prisma-errors', () => {
  it('reads the SQLSTATE carried by the driver adapter', () => {
    const error = knownError('P2010', {
      driverAdapterError: { cause: { originalCode: '23505' } },
    });

    expect(postgresErrorCode(error)).toBe('23505');
  });

  it.each([
    [undefined],
    [{ driverAdapterError: 'text' }],
    [{ driverAdapterError: { cause: null } }],
    [{ driverAdapterError: { cause: { originalCode: 42 } } }],
    [{ driverAdapterError: { cause: {} } }],
  ])('returns undefined without a usable SQLSTATE (%j)', (meta) => {
    expect(postgresErrorCode(knownError('P2010', meta))).toBeUndefined();
  });

  it('recognizes unique violations by Prisma code or SQLSTATE', () => {
    expect(isUniqueViolation(knownError('P2002'))).toBe(true);
    expect(
      isUniqueViolation(
        knownError('P2010', { driverAdapterError: { cause: { originalCode: '23505' } } }),
      ),
    ).toBe(true);
    expect(isUniqueViolation(knownError('P2025'))).toBe(false);
    expect(isUniqueViolation(new Error('P2002'))).toBe(false);
  });
});
