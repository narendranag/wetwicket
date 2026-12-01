# Wet Wicket

A loving exploration of cricket, by cricket lovers, for cricket lovers. Live at https://wetwicket.com.
Co-created by Narendra Nag and Avirook Sen. Repo: github.com/narendranag/wetwicket (public).

This brain follows the fleet's standard: how projects are built is in
`~/claude-computer/docs/DEV-GUIDELINES.md` (secrets, docs, analytics, tasks), and the tools on the PATH
are in `~/claude-computer/claude-global/CLAUDE.md`. Start with `TASKS.md` (what's next), then
`docs/llms.txt` and `docs/01-information-architecture.md` before adding content or pages. No open
hand-offs (`docs/HANDOFF-2026-10-04-analytics.md` was completed on 2026-10-24).

## Status

**Live** at https://wetwicket.com. `www` redirects to the apex with a 301, and `http://` to `https://` (Cloudflare "Always Use HTTPS", zone setting).

- **Home and series:** front page, `/series/`, and the Rain Rules series hub.
- **Rain Rules part 1:** *Rain Stopped Play* (`/scorebook/rain-hit-matches/`). 2,282 rain-hit
  matches, filterable by format, country, year and gender. Refreshed nightly.
- **Rain Rules part 2:** *Who Wins When It Rains* (`/numbers/who-wins-when-it-rains/`). 15,781
  rain-free chases replayed under ARR, MPO, D/L 2002, the D/L Professional Edition (ICC average
  and real average) and a modern refit. Rebuilt by hand.
- **The Archive:** `/matches/`, `/players/`, `/competitions/` and `/grounds/`, covering all
  22,983 Cricsheet matches and 18,554 Register people, served from D1.
- **Rain Rules part 3** (published 2026-10-01): the Long Room essay *Someone, Somewhere*
  (`/long-room/how-duckworth-lewis-came-to-be/`).
- **Rain Rules parts 4 to 6** (published 2026-10-01): the D/L calculator
  (`/scorebook/dl-calculator/`), *Beat the Par* (`/nets/beat-the-par/`) and the Durban 2003
  classic *The Wrong Number* (`/classics/2003-durban/`). Data from `pipeline/build_pieces.py`.
- **Supporting pages:** `/data/` (Cricsheet credit and licence), `/about/`, author pages for
  Narendra Nag and Avirook Sen, RSS and sitemap.
- **Search:** wetwicket.com is a verified Domain property in Google Search Console (DNS TXT
  record in Cloudflare; don't remove it). `sitemap-index.xml` is submitted and lists the editorial
  sitemap plus three D1-backed Archive sitemaps (`src/pages/archive-[kind].xml.ts`), about 40,600
  URLs. `public/robots.txt` points to it.
- **Nightly job** at 00:30 UTC, with secrets set. Verified: a cold-cache rebuild with a D1 update,
  and a warm-cache no-op. The "new matches arrive" path (D1 delta, deploy, commit of rain.json)
  ran for real on 2026-10-08 and 2026-10-15. Cricsheet publishes in batches, so several quiet
  nights in a row (`No new matches since the last run`) are normal; compare with the
  `Last-Modified` of `recently_added_7_json.zip` before suspecting the job.
- **Deploy on push:** verified working.
- **Analytics** (live 2026-10-24): GA4 property `properties/556072136` (`G-H14P5LK5VK`) through Tag
  Manager `GTM-NJSJFFP6` (version 2 published), with Consent Mode v2 Advanced: consent denied before
  the container loads (cookieless `gcs=G100` pings), analytics granted only on the banner's Allow
  (`G101`, `_ga` cookies), "No thanks" clears them; the answer is in localStorage `ww-consent`, and
  the footer's "Cookie choice" reopens the banner. The four interactive pieces send `use_interactive`
  once per page view via `window.useInteractive(piece)` (defined in `Base.astro`). Check a container
  change with `analytics preview --url … --consent '[data-consent=granted]'` before `analytics publish`.
- **Provisional matches** (live 2026-10-24): recent matches Cricsheet hasn't published, from
  CricketData.org (free plan), ids `cd-<uuid>`, badge "Provisional", `noindex`, out of the sitemaps
  and of every dataset; Cricsheet's record replaces each one (see Nightly, step 5).

## Architecture

- **Site:** Astro 7 with the `@astrojs/cloudflare` adapter, deployed as a Cloudflare Worker
  (`wrangler.jsonc`). Editorial pages are prerendered. Archive pages set
  `export const prerender = false` and read from D1 at request time.
- **Database:** Cloudflare D1 `wetwicket` (binding `DB`), about 230 MB. The schema is in
  `db/schema.sql`. Ball-by-ball detail is pre-aggregated into JSON columns (`overs_json`,
  `fow_json`, `partnerships_json`), so no raw deliveries are stored.
- **Data:** Cricsheet match JSON and the Cricsheet Register. `pipeline/ingest.py` loads them into
  `data/wetwicket.sqlite`, and `pipeline/export_d1.py` writes SQL for D1, either a full seed or a
  nightly delta.
- **Nightly:** `.github/workflows/nightly.yml` runs at 00:30 UTC.
  1. `pipeline/update.py` makes conditional downloads of the 7-day zip and the Register.
  2. It ingests them into the cached SQLite and writes `data/d1/delta.sql`.
  3. The workflow applies the delta to D1 and redeploys.
  4. It commits `public/data/rain.json`.
  5. Between the ingest and the cache save, `pipeline/fetch_recent.py` makes one call to
     CricketData.org's `cricScore` (last 7 days), keeps finished matches Cricsheet hasn't published in a
     `provisional` table in the cached SQLite (60 days at most), and writes `data/d1/provisional.sql`:
     ids `cd-<uuid>`, results and innings totals (result only for multi-day matches), marked
     provisional; Cricsheet's record replaces each one the night it arrives. Afghanistan men's matches
     are skipped, as Cricsheet withholds them. Needs the `CRICKETDATA_API_KEY` Actions secret
     (`cricketdata.api_key` in the store).
- **CI and deploy** (fleet-ci 2, 2026-12-01): `.github/workflows/ci.yml` runs `just test` and the build on every
  code push (content-only pushes start nothing); `deploy.yml` deploys once `ci` is green on main. By hand:
  `just deploy` (refuses unless CI vouches for HEAD on main), then `just smoke`.
- **Health:** `src/worker.ts` is the Worker's entry: it answers `GET /api/health` (`{ok, version, db}`)
  before Astro, whose `trailingSlash: 'always'` would redirect it, and hands everything else to Astro.
- **Rain Rules analysis:** `pipeline/rain_rules.py`, `simulate.py`, `analyze.py` and
  `build_site.py` produce `public/data/replay.json`. It is rebuilt by hand, not nightly.
- **Piece data:** `pipeline/build_pieces.py [match id …]` writes the D/L table
  (`public/data/dl-se.json`), the Beat the Par chases (`public/data/par-game.json`) and one
  `src/data/classics/<id>.json` per match id. Rebuilt by hand.
- **D/L in the browser:** `public/assets/dl.js` is a port of the Standard Edition functions in
  `rain_rules.py`. Keep the two in step.
- **Search:** `@astrojs/sitemap` covers prerendered pages. `src/pages/archive-[kind].xml.ts`
  serves the Archive's sitemaps from D1, and `astro.config.mjs` lists them in `sitemap-index.xml`.
  wetwicket.com is a verified Domain property in Google Search Console.

## Layout

```
src/content/{pieces/<section>/<slug>.mdx, series/, authors/}   editorial content (content.config.ts)
src/pages/[section]/…, series/, tags/, authors/                 editorial routes
src/pages/{matches,players,competitions,grounds}/               the Archive (D1, on-demand)
src/components/apps/                                            interactive pieces (JS in public/assets/)
src/components/classics/                                        Classics pieces: MatchStrip, ParChase, ParSheet, Moments
src/data/classics/<match id>.json                               match data for a Classics piece (build_pieces.py)
src/components/data/                                            Archive components (Worm, Manhattan, MatchRow…)
src/lib/{sections,db,cricket,career}.ts                         helpers
pipeline/                                                       Python: ingest, update, export, rain-rule analysis
db/schema.sql · data/reference/ (D/L 2002 table + SOURCES.md) · scripts/deploy-ci.sh
```

## Commands

```sh
npm run dev                         # local site; Archive pages need the local D1 (below)
npm run build

# Local database (Python venv at .venv; install with: .venv/bin/pip install -r requirements.txt)
.venv/bin/python pipeline/ingest.py --register data/raw/register --matches data/raw/all_json
.venv/bin/python pipeline/export_d1.py --full && npm run db:local
.venv/bin/python pipeline/update.py              # what the nightly job does
.venv/bin/python pipeline/test_rain_rules.py     # ICC worked examples; must pass
node scripts/test-dl.mjs                         # the same examples against public/assets/dl.js
.venv/bin/python pipeline/build_pieces.py 65272  # data for the calculator, the game and a classic

# Cloudflare (always use the site token)
eval "$(secrets env --only WETWICKET_CLOUDFLARE_API_TOKEN)"; export CLOUDFLARE_API_TOKEN="$WETWICKET_CLOUDFLARE_API_TOKEN"
scripts/deploy-ci.sh "message"                   # deploy a new version without touching routes
npx wrangler d1 execute wetwicket --remote --file data/d1/delta.sql --yes
```

## Conventions

- **Licensing (2026-10-01): Wet Wicket is a product, not open source.** The repo is public so the
  data can be picked up. `LICENSE` reserves all rights in the code, pipeline, design, charts and
  writing; `LICENSE-DATA.md` puts Cricsheet's data and the datasets derived from it under ODC-By
  1.0. `data/reference/` is third-party and excluded. Never describe the code as MIT or open
  source, and keep README, `/data` and both licence files in agreement.
- **Credit Cricsheet** (Stephen Rushe, ODC Attribution License 1.0) on every page that uses its
  data: use `<DataCredit />`. Cricsheet has no per-match pages, so link matches to our own
  `/matches/<id>/`.
- **Voice:** "Wet Wicket" is the masthead. Pieces are signed and written in the author's first
  person. Section names are vernacular with plain subtitles: The Numbers (Data), Classics,
  The Nets (Games), The Long Room (Essays), Scorebook (Tools), The Archive.
- **Permanent URLs:** a piece keeps its URL under its section. Series only order pieces.
- **Styling:** shared tokens are in `src/styles/global.css`, with light and dark themes.
  - The chart palette is fixed: `--r-se`, `--r-arr`, `--r-refit`, `--r-mpo`, `--r-pro`, `--r-proavg`.
  - Team 1 is blue and Team 2 is orange on match charts.
- **Formats:** Test, ODI, T20I, First-class, One-day (other), T20 league and The Hundred, which
  has five-ball sets and is kept separate.
- **Commits:** end with `Co-Authored-By: Claude Opus 5.5 (1M context) <noreply@anthropic.com>`.

## Fleet conventions

- **Tasks:** `TASKS.md` with `## Now / ## Next / ## Later / ## Done`; `tasks-sync` copies them to the
  vault. Decisions go in `DECISIONS.md` (`- [<host>] [YYYY-MM-DD] <decision> — <why>`), append-only.
- **justfile:** `just setup | test | lint | run | build`. `just lint` checks the docs and `analytics.yaml`.
- **Docs:** `docs/` follows the documentation standard — Markdown with front matter, rebuilt with
  `docs-build docs` after every change; never edit `docs/index.html`, `docs/llms.txt` or `docs/data/`.
- **Analytics:** GA4 + Tag Manager are defined in `analytics.yaml`; change it, then `analytics sync`,
  then the site. Marketing events only. Never `analytics publish` without asking Narendra.
- **Secrets:** from the fleet's sops store with `secrets exec --only NAME,… -- <cmd>` or
  `eval "$(secrets env --only NAME,…)"` (see Commands); never in a file.

## Gotchas

- **MDX frontmatter:** `layout:` is reserved by MDX, so pieces use `presentation: app | article`.
- **Season URLs:** seasons like "2023/24" appear as `2023-24` (`seasonSlug` / `seasonFromSlug`).
- **Deploying:** plain `wrangler deploy` needs zone permissions for the custom-domain routes,
  which the site token lacks. Use `scripts/deploy-ci.sh`.
  - The original `CLOUDFLARE_API_TOKEN` has zone and Registrar access. It created the `www` →
    apex redirect rule and bought the domain.
- **Env vars:** use `eval "$(secrets env --only NAME,…)"` (exports them) or `secrets exec --only NAME,… -- <cmd>`, or Python won't see the vars.
- **zsh:** in shell loops, never name a variable `path` (it wipes `PATH`), and quote paths
  containing `[...]`.
- **The Professional Edition** in the replay analysis is Chris Baker's 2011 reconstruction, not
  the official ICC version. Say so wherever it's shown. The current DLS is not public.
- **Deploy triggers:** `deploy.yml` only runs for changes under `src/`, `public/` and a few config
  files. A push that touches only `.github/`, `pipeline/` or docs deploys nothing.
- **Local D1** starts empty. Archive pages and the Archive sitemaps return 500 in `npm run dev`
  until it is seeded (see Commands).
- **Dev server:** `astro dev` runs in the background (`npx astro dev stop | status | logs`). After
  a change to `astro.config.mjs` it can fail to restart; stop it, delete `node_modules/.vite`, and
  start it again.
- **Drafts:** `draft: true` pieces show in dev and are left out of production builds.
- **Preview server:** `npx astro preview` also runs as a daemon and keeps serving the old build after
  a rebuild: `npx astro preview stop`, then start it again. It runs the Worker on workerd with the
  local D1, so it is the way to test Archive pages and middleware.
- **CricketData.org:** use `/v1/cricScore` (every match of the last 7 days, one call). `/v1/matches`
  is 17k matches grouped by series, not by date, and can't find recent results on the free plan.
  Scorecards and ball-by-ball cost 10 calls each on the free plan. The cricScore feed has no venue or
  toss, `t1` isn't always the side that batted first, multi-day matches show one innings a side, and a
  Test at "Day 1: Stumps" is listed with `ms: result`; `fetch_recent.py` handles all of these.
- **Edge cache** (`src/middleware.ts`, live 2026-10-24): D1 pages are cached per data centre for 6 h, keyed
  by the Worker version, so any deploy empties it. A night with provisional changes but no Cricsheet
  matches doesn't deploy, so Archive pages can lag that night's provisional update by up to 6 h.
  `X-Edge-Cache: HIT|MISS` shows which.
- **Cricbuzz:** not a data source. Its `robots.txt` disallows every non-search crawler and its terms
  forbid scraping (DECISIONS 2026-10-24).
- **DNS:** the apex TXT record `google-site-verification=…` keeps the Search Console property
  verified. Don't remove it.
- **Errors** (live 2026-11-24): the Worker's Tail Worker is `crashyard` (`tail_consumers` in `wrangler.jsonc`), so uncaught exceptions land at crashyard.marain.space, project `wetwicket`. It is a non-versioned setting; `scripts/deploy-ci.sh`'s `versions deploy` applies it. No Sentry SDK; if one is added, run `crashyard project set wetwicket --no-worker-exceptions`.
- **Be polite to Cricsheet:** conditional requests, an identifying User-Agent, and no bulk HEAD scans.
