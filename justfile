# justfile — setup / test / lint / run are the contract every repo keeps (~/claude-computer/docs/DEV-GUIDELINES.md).

setup:
    git config core.hooksPath .githooks
    pnpm install --frozen-lockfile
    python3 -m venv .venv && .venv/bin/pip install -q -r requirements.txt

dev:
    pnpm dev

run: dev

build:
    pnpm build

# The ICC worked examples, in Python (pipeline) and in the site's JavaScript (public/assets/dl.js).
test:
    .venv/bin/python pipeline/test_rain_rules.py
    node scripts/test-dl.mjs

# Biome, the type check (`astro check`), the Markdown lint, docs in the documentation standard, and analytics.yaml well
# formed (offline: no Google call).
lint:
    pnpm lint
    pnpm typecheck
    rumdl check .
    docs-build --check docs
    ANALYTICS_OFFLINE=1 analytics sync --dry-run > /dev/null

# The full local suite, run in a clean worktree of HEAD by `just verify` (scripts/verify.sh), once per code
# fingerprint: both installs (the worktree has no .venv), lint and types, the ICC worked examples, the production build.
# There is no Playwright suite yet, so e2e-deploy.sh runs nothing and says E2E=none; it picks one up once it exists.
verify-suite:
    pnpm install --frozen-lockfile
    python3 -m venv .venv && .venv/bin/pip install -q -r requirements.txt
    just lint
    just test
    pnpm build
    E2E_PREBUILT=1 scripts/e2e-deploy.sh --force

# The full suite once for this code (HEAD, committed and clean): skipped when this code already passed, reruns with
# --force. `just deploy` calls it through scripts/ship-gate.sh.
verify *args:
    scripts/verify.sh {{ args }}

# Production: main, clean and pushed, with the full local suite passed for this code (scripts/ship-gate.sh prod), then
# the deploy and smoke. The site token comes from the store; scripts/deploy-ci.sh builds, and leaves routes and custom
# domains alone. The nightly job uses that script too and it takes no --var, so the gate's E2E_STATUS line is only printed.
# `just deploy --skip-verify` is the owner's alone (the gate refuses it in a Claude session): it skips the suite.
# The nightly job (.github/workflows/nightly.yml) also builds and deploys main's head, by itself and without this gate,
# on nights with new data: push to main only what is ready to go live.
deploy $skip_verify="":
    #!/usr/bin/env bash
    set -euo pipefail
    scripts/ship-gate.sh prod ${skip_verify:+"$skip_verify"}
    secrets exec --only CLOUDFLARE_API_TOKEN=env.wetwicket_cloudflare_api_token,CLOUDFLARE_ACCOUNT_ID=env.cloudflare_account_id -- scripts/deploy-ci.sh "just deploy $(git rev-parse --short HEAD)"
    just smoke

e2e-full:
    scripts/e2e-deploy.sh --force

# Production answers /api/health with ok: true (retries while a new version spreads).
smoke:
    curl -sf --retry 5 --retry-delay 3 --retry-all-errors https://wetwicket.com/api/health | jq -e '.ok == true'
