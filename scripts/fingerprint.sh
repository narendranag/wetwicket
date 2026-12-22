#!/usr/bin/env bash
# fingerprint.sh — one line: a hash of the code at a commit, so "this code already passed" can be remembered across
# commits that only changed content (docs/CI.md, "The local gate").
#
# Usage: scripts/fingerprint.sh [COMMIT]     (default HEAD)
#
# The hash covers every tracked path at the commit (mode, blob and path) except content: what CI_SKIP matches and
# CI_KEEP does not (.github/ci/config). It reads the committed tree only, never
# the working tree, and the whole repo (`--full-tree`) from any folder, so an app in a subfolder (CI_APP_DIR) counts
# its own code and everything else outside it. The sha, the message and the author are not in it: the same code is
# the same fingerprint, in any repo.
#
# Exit codes: 0 printed · 1 the commit is unknown, its tree is unreadable or it has no code · 3 git missing · 5 no .github/ci/config
set -uo pipefail
# shellcheck source=ci-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/ci-lib.sh"
ci_load_config

command -v git > /dev/null || { echo "fingerprint: git is not installed" >&2; exit "$EX_DEPS"; }
commit="${1:-HEAD}"
git rev-parse --verify -q "$commit^{commit}" > /dev/null || { echo "fingerprint: unknown commit '$commit'" >&2; exit "$EX_FAIL"; }

# `-z` entries are `<mode> <type> <blob><TAB><path>`; a path may hold spaces, so split at the tab. The if keeps a
# content path (ci_is_code returns 1) from ending the loop with a failing status. It fails closed: a tree git cannot
# read, or a tree with no code at all, is no fingerprint (a stamp for "nothing" would vouch for anything).
tmp="$(mktemp "${TMPDIR:-/tmp}/fingerprint.XXXXXX")" || { echo "fingerprint: cannot make a temporary file" >&2; exit "$EX_FAIL"; }
trap 'rm -f "$tmp"' EXIT
git ls-tree -r -z --full-tree "$commit" > "$tmp" || { echo "fingerprint: cannot read the tree of '$commit'" >&2; exit "$EX_FAIL"; }
code=""
while IFS= read -r -d '' rec; do
  meta="${rec%%$'\t'*}"
  path="${rec#*$'\t'}"
  if ci_is_code "$path"; then code="$code$meta"$'\t'"$path"$'\n'; fi
done < "$tmp"
[ -n "$code" ] || { echo "fingerprint: '$commit' has no code files (everything is content): no fingerprint" >&2; exit "$EX_FAIL"; }
hash="$(printf '%s' "$code" | git hash-object --stdin)" && [ -n "$hash" ] || { echo "fingerprint: cannot hash the code list" >&2; exit "$EX_FAIL"; }
printf '%s\n' "$hash"
