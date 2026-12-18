import { ApiErrorSchema, ErrorCode } from './errors';

describe('ErrorCode', () => {
  it('uses the key as the wire value so codes are greppable end to end', () => {
    for (const [key, value] of Object.entries(ErrorCode)) {
      expect(value).toBe(key);
    }
  });
});

describe('ApiErrorSchema', () => {
  const valid = { error: { code: 'NOT_FOUND', message: 'Not found', requestId: 'req-1' } };

  it('accepts the error envelope', () => {
    expect(ApiErrorSchema.parse(valid)).toEqual(valid);
  });

  it('accepts field-level validation details', () => {
    const withDetails = {
      error: { ...valid.error, details: [{ path: 'username', message: 'Too short' }] },
    };
    expect(ApiErrorSchema.parse(withDetails)).toEqual(withDetails);
  });

  it.each([
    ['an empty code', { error: { ...valid.error, code: '' } }],
    ['a missing requestId', { error: { code: 'X', message: 'm' } }],
    ['a bare string', 'boom'],
  ])('rejects %s', (_label, body) => {
    expect(ApiErrorSchema.safeParse(body).success).toBe(false);
  });

  it('strips unknown keys so internals cannot ride along', () => {
    const parsed = ApiErrorSchema.parse({ error: { ...valid.error, stack: 'at foo()' } });
    expect(parsed.error).not.toHaveProperty('stack');
  });
});
