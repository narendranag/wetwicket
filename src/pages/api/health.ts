// /api/health/ for the dev server, where src/worker.ts isn't the entry (see src/lib/health.ts).
// In production the Worker answers /api/health and /api/health/ before this route is reached.
import { env } from 'cloudflare:workers';
import { type HealthEnv, health } from '../../lib/health';

export const prerender = false;

export const GET = () => health(env as unknown as HealthEnv);
