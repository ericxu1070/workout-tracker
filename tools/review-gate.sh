#!/usr/bin/env bash
set -uo pipefail

usage="usage: tools/review-gate.sh [--base <branch or ref>] [--head <ref>]
Prints review or green, with the reason, for this worktree's change against origin/<base>
(default main; a ref with no origin/ copy, such as HEAD^1, is used as is). Committed,
uncommitted and untracked files all count, and a rename counts as both its paths. With --head,
the change is base..<ref> instead, read from git without checking it out. Review: the change
touches a path in .github/protected-paths, read from the base, or from the head when the base
has none. An entry ending in / covers everything under it. File names are printed escaped.
Exit 0 for green, 1 for review, 2 for a usage error or a failing git command."

base=main
head=
while [ $# -gt 0 ]; do
  case "$1" in
    --base) [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }; base="$2"; shift 2 ;;
    --head) [ $# -ge 2 ] || { echo "$usage" >&2; exit 2; }; head="$2"; shift 2 ;;
    -h|--help) echo "$usage"; exit 0 ;;
    *) echo "$usage" >&2; exit 2 ;;
  esac
done

cd "$(git rev-parse --show-toplevel)" || exit 2
ref="origin/$base"
git rev-parse -q --verify "$ref^{commit}" >/dev/null || ref="$base"
git rev-parse -q --verify "${head:-HEAD}^{commit}" >/dev/null || { echo "review: no commit $head"; exit 1; }
from="$(git merge-base "$ref" "${head:-HEAD}")" || { echo "review: no merge base with $ref"; exit 1; }

list="$(git show "$ref:.github/protected-paths" 2>/dev/null)" ||
  if [ -n "$head" ]; then list="$(git show "$head:.github/protected-paths" 2>/dev/null)"; else list="$(cat .github/protected-paths 2>/dev/null)"; fi ||
  { echo "review: no .github/protected-paths in $ref or ${head:-this worktree}"; exit 1; }
g() { git -c core.quotePath=false "$@"; }
if [ -n "$head" ]; then
  mapfile -d '' files < <(g diff -z --name-only --no-renames "$from" "$head" | sort -zu)
else
  mapfile -d '' files < <({ g diff -z --name-only --no-renames "$from" && g ls-files -z -o --exclude-standard; } | sort -zu)
fi
wait $! || { echo "review-gate: could not list the changed files" >&2; exit 2; }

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

if [ ${#hits[@]} -gt 0 ]; then echo "review: $(printf '%q ' "${hits[@]}")(protected against $ref)"; exit 1; fi
echo "green: ${#files[@]} files changed, none protected against $ref"
