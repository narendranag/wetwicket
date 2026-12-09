// The Worker's entry: Astro's handler, with /api/health answered first. Astro's trailingSlash: 'always'
// would redirect /api/health to /api/health/ before any route or middleware runs, and the fleet's
// ops-check and `just smoke` expect a 200 at /api/health itself.
import { handle } from '@astrojs/cloudflare/handler';
import { type HealthEnv, health } from './lib/health';

export default {
  async fetch(request, env, ctx) {
    const { pathname } = new URL(request.url);
    if (pathname === '/api/health' || pathname === '/api/health/') return health(env as HealthEnv);
    return handle(request, env, ctx);
  },
} satisfies ExportedHandler<Env>;
