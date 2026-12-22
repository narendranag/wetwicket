#!/usr/bin/env bash
# e2e-deploy.sh — the full E2E suite, in deploy mode, before anything ships (docs/CI.md, "The deploy gate" 3-5).
#
# Usage: scripts/e2e-deploy.sh [--force] [--skip-e2e]
#   (none)       run `playwright test` with E2E_DEPLOY=1, unless this commit already passed (the stamp)
#   --force      run even when the stamp says it passed (`just e2e-full` uses it)
#   --skip-e2e   the owner's alone: refused in a Claude Code session (CLAUDECODE is set). Prints a loud line and
#                records E2E=skipped; nothing ships on it. The deploy's escape hatch is `just deploy --skip-verify`
#                (scripts/ship-gate.sh), which reports E2E_STATUS=skipped to production.
#
# Deploy mode (playwright.config.ts): a fresh server on its own port E2E_PORT (default: the first free from 4319), never one already
# running; forbidOnly always. Workers come from FLEET_E2E_WORKERS (default 4, the fleet's setting for mini).
# One suite at a time per machine: a lock directory ${TMPDIR:-/tmp}/fleet-e2e.lock; a second run waits with a message
# (FLEET_E2E_LOCK_WAIT seconds between looks, default 5; FLEET_E2E_LOCK_TIMEOUT seconds in all, default 1800).
# After a passing run the skip check runs (scripts/skip-check.sh, next to this script) on Playwright's JSON report, which this mode
# asks for itself (--reporter=list,json, written to playwright-report/results.json in the app's folder, whatever the
# config's reporters say): a skipped test that e2e/skip-allowlist.json does not list fails the run, and so does a run that
# left no report, since its skips could not be checked. Either way no stamp is written and no E2E=passed is printed.
# The stamp, .git/e2e-stamp, records HEAD's sha, the Playwright version and `result=passed`: a retried deploy skips
# the suite, and so does a deploy where everything since the stamped commit is content (.github/ci/config). It is
# written only for a clean tree, since a dirty one tested something no commit holds.
# The result of this run (passed, stamped, skipped, or none when there is no playwright.config.* and so nothing ran) is
# written to .git/e2e-status and printed as the last line, E2E=<result>.
#
# An app in a subfolder (CI_APP_DIR in .github/ci/config) keeps this script in <dir>/scripts/ and runs it from <dir>/ (its
# justfile does): ci-lib.sh and the config are the repo's, at the root; the stamp and status are the repo's .git files.
#
# Exit codes: 0 passed, stamped or skipped · 1 the suite failed, an unlisted skip or no report, a lock timeout or --skip-e2e refused · 2 usage ·
# 3 pnpm missing · 5 no .github/ci/config
set -euo pipefail
# ci-lib.sh is next to this script, or, for an app in a subfolder (<dir>/scripts/), in the repo's own scripts/.
ci_dir="$(dirname "${BASH_SOURCE[0]}")"
[ -f "$ci_dir/ci-lib.sh" ] || ci_dir="$(git -C "$ci_dir" rev-parse --show-toplevel)/scripts"
# shellcheck source=/dev/null
. "$ci_dir/ci-lib.sh"
ci_load_config

force=0 skip=0
for a in "$@"; do
  case "$a" in
    --force) force=1 ;;
    --skip-e2e) skip=1 ;;
    *) echo "usage: scripts/e2e-deploy.sh [--force] [--skip-e2e]" >&2; exit "$EX_USAGE" ;;
  esac
done

stamp="$(git rev-parse --git-path e2e-stamp)"
status="$(git rev-parse --git-path e2e-status)"
say() { echo "e2e-deploy: $*" >&2; }
record() { printf '%s\n' "$1" >"$status"; echo "E2E=$1"; }

if [ "$skip" -eq 1 ]; then
  if [ -n "${CLAUDECODE:-}" ]; then
    say "--skip-e2e is the owner's alone, never a Claude Code session's: refused"
    exit "$EX_FAIL"
  fi
  say "!!!! SKIPPING THE E2E SUITE: this deploy ships without it, and production will say E2E_STATUS=skipped !!!!"
  record skipped
  exit 0
fi

command -v pnpm >/dev/null || { say "pnpm is not installed"; exit "$EX_DEPS"; }
[ -n "$(ls playwright.config.* 2>/dev/null)" ] || { say "no playwright.config.*: no suite to run, so no E2E ran (E2E=none)"; record none; exit 0; }

head="$(git rev-parse HEAD)"
clean=0
[ -z "$(git status --porcelain)" ] && clean=1
pw="$(pnpm exec playwright --version | awk '{print $NF}')"
[ -n "$pw" ] || { say "could not read the Playwright version"; exit "$EX_FAIL"; }

# Does the stamp vouch for HEAD: the same commit, or only content since the stamped one, on this Playwright version.
stamped() {
  [ -f "$stamp" ] || return 1
  local s p r f
  s="$(sed -n 's/^sha=//p' "$stamp")" p="$(sed -n 's/^playwright=//p' "$stamp")" r="$(sed -n 's/^result=//p' "$stamp")"
  [ "$r" = passed ] && [ "$p" = "$pw" ] && [ -n "$s" ] || return 1
  [ "$s" = "$head" ] && return 0
  git merge-base --is-ancestor "$s" "$head" 2>/dev/null || return 1
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if ci_is_code "$f"; then return 1; fi
  done < <(git diff --name-only --no-renames "$s" "$head")
  return 0
}
# Exits 0 with the result recorded when the stamp already vouches for this commit (and it is not --force).
skip_if_stamped() {
  if [ "$force" -eq 0 ] && [ "$clean" -eq 1 ] && stamped; then
    say "the full suite already passed for this commit ($(sed -n 's/^sha=//p' "$stamp" | cut -c1-9), Playwright $pw): not run again"
    record passed
    exit 0
  fi
}
skip_if_stamped
# A failed run: no status, and no older stamp left to vouch for this same code.
fail_run() { rm -f "$status"; if [ "$clean" -eq 1 ] && stamped; then rm -f "$stamp"; fi; }

# One suite at a time on this machine.
lock="${TMPDIR:-/tmp}/fleet-e2e.lock"
wait_s="${FLEET_E2E_LOCK_WAIT:-5}" limit="${FLEET_E2E_LOCK_TIMEOUT:-1800}" waited=0
until mkdir "$lock" 2>/dev/null; do
  holder="$(cat "$lock/pid" 2>/dev/null || true)"
  if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
    say "removing the lock of a suite that is gone (pid $holder)"
    rm -rf "$lock"
    continue
  fi
  [ "$waited" -lt "$limit" ] || { say "still locked by pid ${holder:-?} after ${limit}s: giving up"; exit "$EX_FAIL"; }
  say "another E2E suite is running (pid ${holder:-?}); waiting for $lock"
  sleep "$wait_s"
  waited=$((waited + wait_s))
done
echo "$$" >"$lock/pid"
trap 'rm -rf "$lock"' EXIT
# The suite that held the lock may have stamped this very commit while this one waited.
skip_if_stamped

# The first free port from 4319: another repo's dev server or a plain `playwright test` takes no lock, and one on this
# port failed three gates before any test ran (2026-12-22).
if [ -z "${E2E_PORT:-}" ]; then
  E2E_PORT=4319
  while (exec 3<>"/dev/tcp/127.0.0.1/$E2E_PORT") 2>/dev/null || (exec 3<>"/dev/tcp/::1/$E2E_PORT") 2>/dev/null; do E2E_PORT=$((E2E_PORT + 1)); done
fi
export E2E_PORT
say "running the full suite on ${head:0:9}: Playwright $pw, ${FLEET_E2E_WORKERS:-4} workers, port $E2E_PORT"
h=() # one heavy run per machine through bin/heavy when it is on the PATH, never in CI (2026-12-01)
# HEAVY_ON=local: the run and its JSON report stay on this Mac (a thin client would send it to the Studio), as verify.sh does.
if command -v heavy >/dev/null 2>&1 && [ -z "${CI:-}" ]; then h=(env HEAVY_ON=local heavy --); fi
report="playwright-report/results.json"
rm -f "$report" # a report left by an earlier run must not vouch for this one
if E2E_DEPLOY=1 PLAYWRIGHT_JSON_OUTPUT_NAME="$report" ${h[@]+"${h[@]}"} pnpm exec playwright test --workers "${FLEET_E2E_WORKERS:-4}" --reporter=list,json; then
  # A skipped test must be on e2e/skip-allowlist.json (it ran only in GitHub CI before); no report means no way to check.
  skip_check="$(dirname "${BASH_SOURCE[0]}")/skip-check.sh"
  [ -x "$skip_check" ] || { fail_run; say "no scripts/skip-check.sh next to this script (run ci-sync): the skips cannot be checked, so nothing ships"; exit "$EX_FAIL"; }
  if ! "$skip_check" "$report"; then
    fail_run
    say "the skip check failed: nothing ships"
    exit "$EX_FAIL"
  fi
  if [ "$clean" -eq 1 ]; then
    printf 'sha=%s\nplaywright=%s\nresult=passed\n' "$head" "$pw" >"$stamp"
  else
    say "the tree is not clean: the suite passed, but no stamp is written"
  fi
  record passed
else
  fail_run
  say "the full suite failed: nothing ships"
  exit "$EX_FAIL"
fi
