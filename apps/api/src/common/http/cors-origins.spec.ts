import { createCorsOriginCheck, isValidCorsOrigin } from './cors-origins';

const PREVIEW_PATTERN = 'https://lamma-app-*-my-team.vercel.app';

describe('isValidCorsOrigin', () => {
  it.each([
    'http://localhost:3000',
    'https://lamma-app.vercel.app',
    PREVIEW_PATTERN,
    'https://*-preview.example.com',
  ])('accepts %s', (origin) => {
    expect(isValidCorsOrigin(origin)).toBe(true);
  });

  it.each([
    ['not a URL', 'not-a-url'],
    ['no scheme', 'lamma-app.vercel.app'],
    ['another scheme', 'ftp://lamma-app.vercel.app'],
    ['a path', 'https://lamma-app.vercel.app/'],
    ['credentials', 'https://user@lamma-app.vercel.app'],
    ['an upper-case host', 'https://Lamma-web.vercel.app'],
    ['an underscore', 'https://lamma_web.vercel.app'],
    ['any subdomain', 'https://*.vercel.app'],
    ['a bare wildcard label', 'https://*-.example.com'],
    ['a wildcard outside the first label', 'https://lamma.*.example.com'],
    ['a wildcard on a two-label host', 'https://lamma-*.app'],
    ['two wildcards', 'https://*-web-*.example.com'],
    ['a wildcard in the port', 'https://lamma.example.com:*'],
  ])('rejects %s', (_case, origin) => {
    expect(isValidCorsOrigin(origin)).toBe(false);
  });
});

describe('createCorsOriginCheck', () => {
  const isAllowed = createCorsOriginCheck(['https://lamma-app.vercel.app', PREVIEW_PATTERN]);

  it('allows exact origins', () => {
    expect(isAllowed('https://lamma-app.vercel.app')).toBe(true);
  });

  it('lets requests without an Origin header through (not a CORS request)', () => {
    expect(isAllowed(undefined)).toBe(true);
  });

  it.each([
    'https://lamma-app-git-doc-4-my-team.vercel.app',
    'https://lamma-app-a1b2c3d4e-my-team.vercel.app',
  ])('allows the preview origin %s', (origin) => {
    expect(isAllowed(origin)).toBe(true);
  });

  it.each([
    'https://evil.example',
    'http://lamma-app.vercel.app',
    'https://lamma-app-x-my-team.vercel.app.evil.example',
    'https://evil.lamma-app-x-my-team.vercel.app',
    'https://lamma-app-a.b-my-team.vercel.app',
    'https://lamma-app--my-team.vercel.app',
    'https://lamma-app-my-team.vercel.app',
  ])('rejects %s', (origin) => {
    expect(isAllowed(origin)).toBe(false);
  });
});
