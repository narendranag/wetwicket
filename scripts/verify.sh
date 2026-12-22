#!/usr/bin/env bash
# verify.sh — the full suite, once per code fingerprint (docs/CI.md, "The local gate").
#
# Usage: scripts/verify.sh [--force]
#   (none)    run the suite unless the code of HEAD already passed (a stamp for its fingerprint)
#   --force   run it even so; a forced run that fails removes the passed stamp: the code fails now
#
# The suite is `just verify-suite`, run in a clean detached worktree of HEAD under ${TMPDIR:-/tmp}, never in this
# tree: what passes is exactly what is committed. The worktree is removed on every exit. The suite goes through
# `heavy --` (with HEAVY_ON=local: the suite runs here, never on another machine) when heavy is on the PATH, not in CI.
# VERIFY_SUITE replaces the command (run by sh) only together with VERIFY_TEST=1, a switch for this script's own tests:
# outside them an environment variable cannot make a stamp.
# A pass is stamped in <git common dir>/fleet-verify/<fingerprint> (sha, fingerprint, result=passed, at, suite, e2e).
# Only a stamp of `suite=just verify-suite` is ever reused. `e2e=passed` says the LAST `E2E=<x>` line the suite printed is `E2E=passed`
# (the E2E run in deploy mode; scripts/ship-gate.sh passes it on as E2E_STATUS), else `e2e=none`. The fingerprint
# (scripts/fingerprint.sh) leaves content out, so a later commit that changes only content is already verified; every
# worktree of the repo shares the stamps. A stamp that cannot be written is a failure. One run at a time per repo: a
# kernel lock on fleet-verify/lock, which goes with the process that holds it, however it ends; a second run waits, then
# reuses the stamp if its code passed, and gives up after VERIFY_LOCK_TIMEOUT seconds (default 1800). A dirty tree
# (edited, staged or untracked files) is refused: it holds code no commit has.
#
# Exit codes: 0 passed or already passed · 1 the suite failed, the stamp was not written, the lock wait timed out, or the tree is dirty ·
# 2 usage · 3 git or lockf missing · 5 no .github/ci/config
set -uo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=ci-lib.sh
. "$here/ci-lib.sh"
ci_load_config

say() { echo "verify: $*"; }
refuse() { echo "verify: $*" >&2; exit "$EX_FAIL"; }

force=0
for a in "$@"; do
  case "$a" in
    --force) force=1 ;;
    -h | --help) sed -n '2,/^set /p' "${BASH_SOURCE[0]}" | sed '$d;s/^# \{0,1\}//'; exit 0 ;;
    *) echo "usage: scripts/verify.sh [--force]" >&2; exit "$EX_USAGE" ;;
  esac
done

command -v git > /dev/null || { echo "verify: git is not installed" >&2; exit "$EX_DEPS"; }
[ -z "$(git status --porcelain)" ] || refuse "uncommitted changes (edited, staged or untracked files); commit first"
head="$(git rev-parse HEAD)"
fp="$("$here/fingerprint.sh" HEAD)" || refuse "cannot fingerprint HEAD"
common="$(git rev-parse --path-format=absolute --git-common-dir)" && [ -n "$common" ] || refuse "cannot find the git directory"
dir="$common/fleet-verify"
stamp="$dir/$fp"
lock="$dir/lock"
real="just verify-suite"

# A stamp that vouches: passed, and of the real suite (a stamp with another suite=, or none, is never reused).
stamp_ok() { [ -f "$stamp" ] && [ "$(sed -n 's/^result=//p' "$stamp")" = passed ] && [ "$(sed -n 's/^suite=//p' "$stamp")" = "$real" ]; }
reuse() { say "${fp:0:12} already passed ($(sed -n 's/^sha=//p' "$stamp" | cut -c1-12)); not run again"; exit 0; }

wt="" outf=""
cleanup() {
  if [ -n "$wt" ]; then
    git worktree remove --force "$wt" > /dev/null 2>&1 || true
    rm -rf "$wt"
    git worktree prune > /dev/null 2>&1 || true
  fi
  [ -z "$outf" ] || rm -f "$outf"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

if [ "$force" -eq 0 ] && stamp_ok; then reuse; fi

mkdir -p "$dir" 2> /dev/null || true
[ -d "$dir" ] && [ -w "$dir" ] || refuse "cannot write the stamp to $dir: stamp not written, and the suite is not run for nothing"
limit="${VERIFY_LOCK_TIMEOUT:-1800}"
case "$limit" in '' | *[!0-9]*) echo "verify: VERIFY_LOCK_TIMEOUT must be a whole number of seconds, not '$limit'" >&2; exit "$EX_USAGE" ;; esac
command -v lockf > /dev/null || { echo "verify: lockf is not installed" >&2; exit "$EX_DEPS"; }
# Descriptor 9 holds the lock. The suite and tee do not inherit it (9>&- below): a server it leaves behind must not keep it.
exec 9>> "$lock" || refuse "cannot open the lock $lock"
start=$SECONDS said=0
while :; do
  rc=0; lockf -s -t 1 9 || rc=$?
  [ "$rc" -ne 0 ] || break
  [ "$rc" -eq 75 ] || refuse "lockf failed (exit $rc) on $lock" # 75: held by another process
  if [ "$force" -eq 0 ] && stamp_ok; then reuse; fi
  holder="$(cat "$lock")"
  [ $((SECONDS - start)) -lt "$limit" ] || refuse "timed out after ${limit}s waiting for the lock $lock, held by pid ${holder:-?} (VERIFY_LOCK_TIMEOUT); nothing is stamped"
  [ "$said" -eq 1 ] || say "another run in this repo holds the lock (pid ${holder:-?}); waiting for it"
  said=1
done
echo "$$" > "$lock"
# The run that held the lock may have stamped while this one waited.
if [ "$force" -eq 0 ] && stamp_ok; then reuse; fi

# The real suite, unless this script's own tests say otherwise (VERIFY_TEST=1).
suite="$real"
cmd=(just verify-suite)
if [ -n "${VERIFY_SUITE:-}" ] && [ "${VERIFY_TEST:-}" = 1 ]; then
  suite="$VERIFY_SUITE"
  cmd=(sh -c "$VERIFY_SUITE")
fi
h=() # one heavy run per machine through bin/heavy when it is on the PATH, never in CI; here, never elsewhere
if command -v heavy > /dev/null 2>&1 && [ -z "${CI:-}" ]; then h=(env HEAVY_ON=local heavy --); fi

wt="$(mktemp -d "${TMPDIR:-/tmp}/fleet-verify.XXXXXX")" || { wt=""; refuse "cannot make a temporary folder"; }
outf="$(mktemp "${TMPDIR:-/tmp}/fleet-verify-out.XXXXXX")" || { outf=""; refuse "cannot make a temporary file"; }
git worktree add -q --detach "$wt" "$head" || refuse "cannot make a worktree of ${head:0:12}"

say "running '$suite' on ${head:0:12} (fingerprint ${fp:0:12}) in a clean worktree"
rc=0
# tee shows the suite's output as it comes and keeps it, to look for the E2E result line; pipefail keeps the suite's status.
(cd "$wt/${CI_APP_DIR:-}" && "${h[@]+"${h[@]}"}" "${cmd[@]}") 9>&- | tee "$outf" 9>&- || rc=$?

if [ "$rc" -ne 0 ]; then
  if [ "$force" -eq 1 ]; then rm -f "$stamp"; fi
  refuse "the suite failed (exit $rc) on ${head:0:12}: nothing is stamped"
fi
e2e=none
# Only the LAST result line counts: an earlier E2E=passed followed by anything else is not a pass.
if [ "$(grep -x 'E2E=.*' "$outf" | tail -n 1)" = "E2E=passed" ]; then e2e=passed; fi
tmp="$stamp.$$"
if printf 'sha=%s\nfingerprint=%s\nresult=passed\nat=%s\nsuite=%s\ne2e=%s\n' "$head" "$fp" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$suite" "$e2e" > "$tmp" 2> /dev/null &&
  mv -f "$tmp" "$stamp" 2> /dev/null; then
  say "passed ${fp:0:12}"
else
  rm -f "$tmp"
  refuse "the suite ran, but the stamp was not written (cannot write to $dir): nothing is stamped"
fi
