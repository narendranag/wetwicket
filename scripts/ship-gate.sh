#!/usr/bin/env bash
# ship-gate.sh — the local deploy gate (docs/CI.md, "The local gate"). Never asks GitHub CI or its API; it fetches origin/main.
#
# Usage: scripts/ship-gate.sh prod|staging
#        scripts/ship-gate.sh prod --skip-verify
#   staging   the tree is clean; any branch, pushed or not. Nothing else: the suite is not run.
#   prod      the tree is clean, HEAD is origin/main (after `git fetch origin main`): only main, pushed, ships; and
#             the code of HEAD has passed the full suite (scripts/verify.sh runs it once, or finds its stamp) and
#             the stamp is of the real suite (`suite=just verify-suite`); then it checks again that nothing changed
#             while the suite ran (the tree is clean, HEAD is the commit it started with). The last line on stdout is
#             `E2E_STATUS=passed|none`, from the stamp (`e2e=`): `passed` only when the suite ran the E2E in deploy mode.
#             VERIFY_SUITE and VERIFY_TEST are unset before verify.sh runs: nothing in the environment stands in for
#             the suite.
#   prod --skip-verify   the owner's alone (`just deploy --skip-verify`): refused (exit 1) when CLAUDECODE is set and
#             non-empty, before anything else. Otherwise the same clean-tree and HEAD == origin/main checks, but the
#             suite is not run and no stamp is needed; it warns loudly on stderr, and the last line on stdout is
#             `E2E_STATUS=skipped` (`ops-check` flags a production build deployed so). Only `prod` takes the flag.
#
# Exit codes: 0 may ship · 1 refused · 2 usage · 3 git missing · 5 no .github/ci/config
set -uo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
# shellcheck source=ci-lib.sh
. "$here/ci-lib.sh"
ci_load_config

refuse() { echo "ship-gate: $*" >&2; exit "$EX_FAIL"; }

usage() { echo "usage: scripts/ship-gate.sh prod|staging | scripts/ship-gate.sh prod --skip-verify" >&2; exit "$EX_USAGE"; }
skip=0
case "${1:-}" in
  prod)
    mode=prod
    case "$#" in
      1) ;;
      2) [ "$2" = "--skip-verify" ] || usage; skip=1 ;;
      *) usage ;;
    esac ;;
  staging)
    mode=staging
    [ "$#" -eq 1 ] || usage ;;
  *) usage ;;
esac

# The owner's alone, and before anything else: not after a fetch, a tree check or the suite.
if [ "$skip" = 1 ] && [ -n "${CLAUDECODE:-}" ]; then
  refuse "--skip-verify is the owner's alone: a Claude Code session never skips the suite"
fi

command -v git > /dev/null || { echo "ship-gate: git is not installed" >&2; exit "$EX_DEPS"; }
[ -z "$(git status --porcelain)" ] || refuse "uncommitted changes (edited, staged or untracked files); commit first"
head="$(git rev-parse HEAD)"

if [ "$mode" = staging ]; then
  echo "ship-gate: staging ok ${head:0:12}"
  exit 0
fi

git fetch -q origin main 2> /dev/null || refuse "cannot fetch origin/main"
main="$(git rev-parse origin/main)"
[ "$head" = "$main" ] ||
  refuse "HEAD ${head:0:12} is not origin/main ${main:0:12}: deploy main, pushed (git switch main; git pull)"
if [ "$skip" = 1 ]; then
  echo "ship-gate: WARNING --skip-verify: the full suite is SKIPPED for ${head:0:12}; production will report E2E_STATUS=skipped" >&2
  echo "ship-gate: prod ok ${head:0:12} (suite skipped)"
  echo "E2E_STATUS=skipped"
  exit 0
fi
# Nothing in the caller's environment may stand in for the suite.
unset VERIFY_SUITE VERIFY_TEST
"$here/verify.sh" || refuse "the full suite has not passed for ${head:0:12}: nothing ships"
# The suite ran for a while: what was verified must still be what would ship.
[ -z "$(git status --porcelain)" ] || refuse "the tree changed while the suite ran (uncommitted changes); nothing ships"
now="$(git rev-parse HEAD)"
[ "$now" = "$head" ] || refuse "HEAD moved while the suite ran (${head:0:12} to ${now:0:12}); nothing ships"
fp="$("$here/fingerprint.sh" HEAD)" || refuse "cannot fingerprint HEAD"
common="$(git rev-parse --path-format=absolute --git-common-dir)" && [ -n "$common" ] || refuse "cannot find the git directory"
stamp="$common/fleet-verify/$fp"
[ -f "$stamp" ] && [ "$(sed -n 's/^result=//p' "$stamp")" = passed ] && [ "$(sed -n 's/^suite=//p' "$stamp")" = "just verify-suite" ] ||
  refuse "no stamp of the full suite (just verify-suite) for ${head:0:12}: nothing ships"
e2e="$(sed -n 's/^e2e=//p' "$stamp")"
[ "$e2e" = passed ] || e2e=none
echo "ship-gate: prod ok ${head:0:12}"
echo "E2E_STATUS=$e2e"
