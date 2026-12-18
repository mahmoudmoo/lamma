import { HealthResponseSchema } from './health';

describe('HealthResponseSchema', () => {
  it('accepts a healthy response with a commit SHA', () => {
    const body = { status: 'ok', version: '3f2c1ab' };
    expect(HealthResponseSchema.parse(body)).toEqual(body);
  });

  it.each([
    ['another status', { status: 'down', version: '1' }],
    ['an empty version', { status: 'ok', version: '' }],
    ['a missing version', { status: 'ok' }],
  ])('rejects %s', (_label, body) => {
    expect(HealthResponseSchema.safeParse(body).success).toBe(false);
  });
});
