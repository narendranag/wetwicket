// @ts-check
import { defineConfig } from 'astro/config';
import mdx from '@astrojs/mdx';
import sitemap from '@astrojs/sitemap';
import cloudflare from '@astrojs/cloudflare';

// Editorial pages are prerendered; data pages (matches, players, competitions, grounds) opt out
// with `export const prerender = false` and read from D1 at request time.
export default defineConfig({
  site: 'https://wetwicket.com',
  trailingSlash: 'always',
  adapter: cloudflare(),
  vite: {
    plugins: [
      {
        // Dev only: src/worker.ts answers /api/health in production, but the dev server doesn't run it,
        // and trailingSlash: 'always' 404s the bare path. Hand it to src/pages/api/health.ts instead.
        name: 'wetwicket:dev-health',
        // Astro puts its trailing-slash check at the front of the middleware stack in a post hook, so this
        // plugin runs after Astro's (enforce: 'post') and puts the rewrite in front of that.
        enforce: 'post',
        configureServer(server) {
          return () => {
            server.middlewares.stack.unshift({
              route: '',
              handle: (
                /** @type {import('node:http').IncomingMessage} */ req,
                /** @type {unknown} */ _res,
                /** @type {() => void} */ next,
              ) => {
                if (req.url === '/api/health') req.url = '/api/health/';
                next();
              },
            });
          };
        },
      },
    ],
  },
  integrations: [
    mdx(),
    // The Archive's sitemaps are served from D1 by src/pages/archive-[kind].xml.ts.
    sitemap({ customSitemaps: ['matches', 'players', 'places'].map((k) => `https://wetwicket.com/archive-${k}.xml`) }),
  ],
});
