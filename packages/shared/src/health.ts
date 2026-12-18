import { z } from 'zod';

/**
 * `GET /health` — liveness plus the deployed build. The deploy workflow polls it until `version`
 * equals the commit it just shipped (Engineering Standards §9).
 */
export const HealthResponseSchema = z.object({
  status: z.literal('ok'),
  version: z.string().min(1),
});

export type HealthResponse = z.infer<typeof HealthResponseSchema>;
