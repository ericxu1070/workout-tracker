#!/usr/bin/env bash
set -uo pipefail

usage="usage: tools/review-gate.sh [--base <branch or ref>]
Prints review or green, with the reason, for this worktree's change against origin/<base>
(default main; a ref with no origin/ copy, such as HEAD^1, is used as is). Committed,
uncommitted and untracked files all count, and a rename counts as both its paths. Review: the
change touches a path in .github/protected-paths, read from the base, or from this worktree
when the base has none. An entry ending in / covers everything under it. Exit 0 for green,
1 for review, 2 for a usage error."

base=main
while [ $# -gt 0 ]; do
  case "$1" in
    --base) base="$2"; shift 2 ;;
    -h|--help) echo "$usage"; exit 0 ;;
    *) echo "$usage" >&2; exit 2 ;;
  esac
done

cd "$(git rev-parse --show-toplevel)" || exit 2
ref="origin/$base"
git rev-parse -q --verify "$ref^{commit}" >/dev/null || ref="$base"
from="$(git merge-base "$ref" HEAD)" || { echo "review: no merge base with $ref"; exit 1; }

list="$(git show "$ref:.github/protected-paths" 2>/dev/null)" || list="$(cat .github/protected-paths 2>/dev/null)" ||
  { echo "review: no .github/protected-paths in $ref or this worktree"; exit 1; }
mapfile -t files < <({ git diff --name-only --no-renames "$from"; git ls-files -o --exclude-standard; } | sort -u)

hits=()
for f in "${files[@]}"; do
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    case "$p" in
      */) [[ "$f" == "$p"* ]] && { hits+=("$f"); break; } ;;
      *) [ "$f" = "$p" ] && { hits+=("$f"); break; } ;;
    esac
  done <<<"$list"
done

if [ ${#hits[@]} -gt 0 ]; then echo "review: ${hits[*]} (protected against $ref)"; exit 1; fi
echo "green: ${#files[@]} files changed, none protected against $ref"
