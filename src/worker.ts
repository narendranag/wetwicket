// The Worker's entry: Astro's handler, with /api/health answered first. Astro's trailingSlash: 'always'
// would redirect /api/health to /api/health/ before any route or middleware runs, and the fleet's
// ops-check and `just smoke` expect a 200 at /api/health itself.
import { handle } from '@astrojs/cloudflare/handler';

type HealthEnv = Env & { DB: D1Database; CF_VERSION_METADATA?: { id: string } };

async function health(env: HealthEnv): Promise<Response> {
  let db = 'ok';
  try {
    await env.DB.prepare('SELECT 1').first();
  } catch {
    db = 'error';
  }
  const ok = db === 'ok';
  return Response.json(
    { ok, version: env.CF_VERSION_METADATA?.id ?? 'dev', db },
    { status: ok ? 200 : 503, headers: { 'Cache-Control': 'no-store' } },
  );
}

export default {
  async fetch(request, env, ctx) {
    const { pathname } = new URL(request.url);
    if (pathname === '/api/health' || pathname === '/api/health/') return health(env as HealthEnv);
    return handle(request, env, ctx);
  },
} satisfies ExportedHandler<Env>;
