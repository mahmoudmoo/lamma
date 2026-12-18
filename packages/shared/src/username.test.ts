import {
  UpdateProfileBodySchema,
  UsernameAvailabilityQuerySchema,
  UsernameAvailabilitySchema,
  UsernameUnavailableReason,
  UsernameSchema,
  isReservedUsername,
} from './username';

describe('UsernameSchema', () => {
  it.each(['abc', 'mahmoud_10', 'a.b', 'x'.repeat(20), '_ab', 'a1_'])('accepts %s', (name) => {
    expect(UsernameSchema.safeParse(name).success).toBe(true);
  });

  it('trims and lower-cases', () => {
    expect(UsernameSchema.parse('  Mahmoud_10 ')).toBe('mahmoud_10');
  });

  it.each(['ab', 'x'.repeat(21), '.abc', 'abc.', 'a b c', 'اسم_عربي', 'a-b-c', ''])(
    'rejects %j',
    (name) => {
      expect(UsernameSchema.safeParse(name).success).toBe(false);
    },
  );
});

describe('isReservedUsername', () => {
  it('matches reserved names case-insensitively', () => {
    expect(isReservedUsername('Admin')).toBe(true);
    expect(isReservedUsername('lamma')).toBe(true);
    expect(isReservedUsername('mahmoud')).toBe(false);
  });
});

describe('UpdateProfileBodySchema', () => {
  it('normalizes the username and trims the display name', () => {
    expect(UpdateProfileBodySchema.parse({ username: ' Nour.S ', displayName: ' نور ' })).toEqual({
      username: 'nour.s',
      displayName: 'نور',
    });
  });

  it('rejects reserved names, empty and over-long display names', () => {
    expect(UpdateProfileBodySchema.safeParse({ username: 'Admin', displayName: 'x' }).success).toBe(
      false,
    );
    expect(UpdateProfileBodySchema.safeParse({ username: 'nour', displayName: '  ' }).success).toBe(
      false,
    );
    expect(
      UpdateProfileBodySchema.safeParse({ username: 'nour', displayName: 'x'.repeat(41) }).success,
    ).toBe(false);
  });
});

describe('UsernameAvailabilitySchema', () => {
  it('accepts the answers the API sends', () => {
    expect(UsernameAvailabilitySchema.safeParse({ available: true }).success).toBe(true);
    expect(
      UsernameAvailabilitySchema.safeParse({ available: false, reason: 'TAKEN' }).success,
    ).toBe(true);
  });
});

describe('UsernameAvailabilityQuerySchema', () => {
  it('requires the u parameter and bounds its length', () => {
    expect(UsernameAvailabilityQuerySchema.safeParse({ u: 'nour' }).success).toBe(true);
    expect(UsernameAvailabilityQuerySchema.safeParse({}).success).toBe(false);
    expect(UsernameAvailabilityQuerySchema.safeParse({ u: 'x'.repeat(101) }).success).toBe(false);
  });
});

describe('UsernameUnavailableReason', () => {
  it('uses the key as the wire value and matches the response schema', () => {
    for (const [key, value] of Object.entries(UsernameUnavailableReason)) {
      expect(value).toBe(key);
      expect(
        UsernameAvailabilitySchema.safeParse({ available: false, reason: value }).success,
      ).toBe(true);
    }
  });
});
