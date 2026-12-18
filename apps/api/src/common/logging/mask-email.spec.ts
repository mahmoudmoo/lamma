import { maskEmail } from './mask-email';

describe('maskEmail', () => {
  it('keeps the first letter and the domain only', () => {
    expect(maskEmail('nour.s@lamma.example')).toBe('n***@lamma.example');
  });

  it.each(['', 'no-at-sign', '@domain-only.example'])('fully masks %j', (value) => {
    expect(maskEmail(value)).toBe('***');
  });
});
