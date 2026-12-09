// The health answer ({ok, version, db}) that ops-check and `just smoke` read. In production src/worker.ts
// returns it before Astro runs; in `cf dev` / `astro dev` the Worker entry isn't used, so
// src/pages/api/health.ts returns the same thing (astro.config.mjs rewrites /api/health to it in dev).
export type HealthEnv = { DB: D1Database; CF_VERSION_METADATA?: { id: string } };

export async function health(env: HealthEnv): Promise<Response> {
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
