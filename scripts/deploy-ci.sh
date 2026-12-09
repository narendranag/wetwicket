#!/usr/bin/env bash
# Deploy a new Worker version with Cloudflare's `cf` CLI (2026-12-09), without touching routes or custom domains.
# `cf deploy` would also attach the domains in cloudflare.config.ts, which needs zone permissions the site token
# doesn't have; uploading a version and then deploying it at 100% changes only the Worker's code and bindings.
# Needs CLOUDFLARE_API_TOKEN and CLOUDFLARE_ACCOUNT_ID. Wrangler is no longer used here (only for D1 SQL files).
set -euo pipefail
export CF_SEND_TELEMETRY=false
cf() { pnpm exec cf "$@"; }

cf build
# cf logs progress to stderr, the "Worker Version ID: <uuid>" line among it, so both streams are read.
out=$(cf workers versions create --prebuilt --message "${1:-CI deploy}" 2>&1) || { echo "$out" >&2; exit 1; }
echo "$out"
vid=$(printf '%s\n' "$out" | grep -oE 'Worker Version ID:[[:space:]]+[0-9a-f-]{36}' | awk '{print $NF}' | tail -1 || true)
[ -n "$vid" ] || { echo "deploy-ci: no version id in cf's output; nothing deployed" >&2; exit 1; }
cf workers deployments create --worker wetwicket --strategy percentage \
  --versions "[{\"version_id\":\"$vid\",\"percentage\":100}]"
echo "deploy-ci: version $vid deployed at 100%"
