import { z } from 'zod';

import { isValidCorsOrigin } from '../common/http/cors-origins';

const LOG_LEVELS = ['fatal', 'error', 'warn', 'info', 'debug', 'trace', 'silent'] as const;

/** A commit SHA or release tag; the character set keeps arbitrary text out of /health. */
const BuildId = z
  .string()
  .trim()
  .regex(/^[\w.+-]{1,64}$/, 'must be 1-64 letters, digits or . _ + -');

const Port = z.coerce.number().int().min(1).max(65_535);

/**
 * Every environment variable the API reads. Validated once at boot so a misconfigured deploy
 * crashes immediately instead of failing on first use. Feature issues add their variables here
 * and in `.env.example`.
 */
export const EnvSchema = z
  .object({
    NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
    API_PORT: Port.default(4000),
    // Render (like most PaaS) assigns the port through PORT; when set it wins over API_PORT.
    PORT: Port.optional(),
    // Required, no default: an API that silently allowed no (or every) origin would either break
    // the Flutter web app or open it to cross-site reads (Standards §10).
    CORS_ORIGINS: z
      .string()
      .min(1)
      .transform((value) =>
        value
          .split(',')
          .map((origin) => origin.trim())
          .filter((origin) => origin.length > 0),
      )
      .pipe(
        z
          .array(
            z.string().refine(isValidCorsOrigin, {
              error:
                'must be an http(s) origin; one "*" is allowed inside the first host label only',
            }),
          )
          .min(1),
      ),
    // Required, no default: the API must never silently talk to some other database. Locally it
    // comes from .env.example (docker-compose `db`); in production from Render (Neon, pooled).
    DATABASE_URL: z.url({ protocol: /^postgres(ql)?$/, error: 'must be a postgres:// URL' }),
    LOG_LEVEL: z.enum(LOG_LEVELS).default('info'),
    // Global request budget per client IP and minute (in-memory: v1 runs a single API instance,
    // Standards §9). Auth has its own budget below; search and upload limits come with their features.
    RATE_LIMIT_PER_MINUTE: z.coerce.number().int().min(1).max(10_000).default(120),
    // Threat: credential stuffing and password brute force. Per-IP budget of each auth route
    // (register, login, refresh, logout) per minute (Standards §10: 5).
    AUTH_RATE_LIMIT_PER_MINUTE: z.coerce.number().int().min(1).max(10_000).default(5),
    // HS256 signing key of access tokens. Required, no default: a guessable key lets anyone mint
    // tokens for any user. 32+ random characters carry well over 128 bits of entropy.
    JWT_SECRET: z.string().min(32, 'must be at least 32 characters'),
    // Access-token lifetime. Short on purpose: a stolen access token works for at most this long.
    JWT_ACCESS_TTL_SECONDS: z.coerce.number().int().min(10).max(3600).default(900),
    // Refresh-token lifetime; every refresh rotates the token and starts a new window.
    REFRESH_TOKEN_TTL_DAYS: z.coerce.number().int().min(1).max(90).default(30),
    // OAuth client ids (web + Android) whose Google ID tokens the API accepts as `aud`. Optional
    // so a deploy without them still boots: Google sign-in then answers 503
    // GOOGLE_SIGN_IN_DISABLED while email sign-in keeps working.
    GOOGLE_CLIENT_IDS: z
      .string()
      .default('')
      .transform((value) =>
        value
          .split(',')
          .map((id) => id.trim())
          .filter((id) => id.length > 0),
      )
      .pipe(
        z.array(
          z.string().regex(/^[\w.-]+\.apps\.googleusercontent\.com$/, {
            error: 'must be OAuth client ids ending in .apps.googleusercontent.com',
          }),
        ),
      ),
    // `fake` swaps Google's verifier for a deterministic test double (integration tests and the
    // Flutter journeys). Refused outside NODE_ENV=test below: it would accept forged tokens.
    GOOGLE_TOKEN_VERIFIER: z.enum(['google', 'fake']).default('google'),
    // Build identifier reported by GET /health. The deploy workflow sets it to the deployed
    // commit SHA; Render's own deploys expose RENDER_GIT_COMMIT.
    APP_VERSION: BuildId.optional(),
    RENDER_GIT_COMMIT: BuildId.optional(),
    // Set to "true" by the Render runtime, which sits exactly one proxy hop in front of the app.
    RENDER: z.string().optional(),
  })
  .superRefine((env, ctx) => {
    // Threat: the fake verifier trusts any well-formed token, i.e. anyone could sign in as anyone.
    // Only the test harnesses may turn it on; dev and production always verify with Google.
    if (env.GOOGLE_TOKEN_VERIFIER === 'fake' && env.NODE_ENV !== 'test') {
      ctx.addIssue({
        code: 'custom',
        path: ['GOOGLE_TOKEN_VERIFIER'],
        message: 'can only be "fake" when NODE_ENV=test',
      });
    }
  })
  .transform(({ APP_VERSION, RENDER_GIT_COMMIT, RENDER, PORT, API_PORT, ...env }) => ({
    ...env,
    // The port the API listens on: PORT when the platform sets it, else API_PORT.
    API_PORT: PORT ?? API_PORT,
    // Trust exactly one proxy hop, and only on Render. Threat: trusting X-Forwarded-For anywhere
    // else would let a client pick a fresh "IP" per request and dodge the per-IP rate limits.
    TRUST_PROXY_HOPS: RENDER === 'true' ? 1 : 0,
    // Undefined locally: /health then falls back to the package version.
    APP_VERSION: APP_VERSION ?? RENDER_GIT_COMMIT,
  }));

export type Env = z.infer<typeof EnvSchema>;

/**
 * `ConfigModule` validate hook.
 *
 * @throws Error listing every invalid/missing variable by name. Values are never echoed back
 * because they may be secrets that would end up in deploy logs.
 */
export function validateEnv(raw: Record<string, unknown>): Env {
  const result = EnvSchema.safeParse(raw);
  if (!result.success) {
    const problems = result.error.issues
      .map((issue) => `  - ${issue.path.join('.') || '(root)'}: ${issue.message}`)
      .join('\n');
    throw new Error(`Invalid environment variables:\n${problems}`);
  }
  return result.data;
}
