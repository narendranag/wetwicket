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

# Docs in the documentation standard, and analytics.yaml well formed (offline: no Google call).
lint:
    docs-build --check docs
    ANALYTICS_OFFLINE=1 analytics sync --dry-run > /dev/null

# Ships only main, pushed, with CI green on it (ci-green.sh); the E2E gate passes until a Playwright suite exists.
# The site token comes from the store; scripts/deploy-ci.sh leaves routes and custom domains alone.
deploy skip_e2e="":
    scripts/ci-green.sh
    scripts/e2e-deploy.sh {{ skip_e2e }}
    secrets exec --only CLOUDFLARE_API_TOKEN=env.wetwicket_cloudflare_api_token,CLOUDFLARE_ACCOUNT_ID=env.cloudflare_account_id -- scripts/deploy-ci.sh "just deploy $(git rev-parse --short HEAD)"
    just smoke

e2e-full:
    scripts/e2e-deploy.sh --force

# Production answers /api/health with ok: true (retries while a new version spreads).
smoke:
    curl -sf --retry 5 --retry-delay 3 --retry-all-errors https://wetwicket.com/api/health | jq -e '.ok == true'
