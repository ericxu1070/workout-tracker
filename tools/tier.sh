#!/usr/bin/env bash
set -uo pipefail

usage="usage: tools/tier.sh [--base <branch or ref>]
Prints quick or normal, with the reason, for this worktree's change against origin/<base>
(default kotlintodart; a ref with no origin/ copy, such as HEAD, is used as is). Committed,
uncommitted and untracked files all count. Quick: at most 2 changed files, all screen or widget
code under flutter/lib. Regenerated goldens (flutter/test/**/goldens/*.png) and pr-shots/ do not
count. Exit 0 for quick, 1 for normal, 2 for a usage error."

base=kotlintodart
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
from="$(git merge-base "$ref" HEAD)" || { echo "normal: no merge base with $ref"; exit 1; }

mapfile -t files < <({ git diff --name-only "$from"; git ls-files -o --exclude-standard; } |
  grep -vE '^flutter/test/(.*/)?goldens/[^/]+\.png$|^pr-shots/' | sort -u)

deny='^flutter/lib/(ui|log|engine|settings|platform|demo|remind)/|^flutter/lib/main\.dart$|^flutter/lib/app/(shell_nav|pages|app_model|startup|log_file|mirror|reminders)\.dart$|^flutter/lib/settings_ui/settings_nav\.dart$|^flutter/lib/desktop/(palette|style|format|log|metrics|watch)\.dart$|(_model|_math|store|prefs)\.dart$'

if [ ${#files[@]} -eq 0 ]; then echo "normal: no changes against $ref"; exit 1; fi
if [ ${#files[@]} -gt 2 ]; then echo "normal: ${#files[@]} files changed (quick allows 2)"; exit 1; fi
for f in "${files[@]}"; do
  case "$f" in flutter/lib/*.dart) ;; *) echo "normal: $f is not Dart under flutter/lib"; exit 1 ;; esac
  if grep -qE "$deny" <<<"$f"; then echo "normal: $f is theme, shared UI, model, engine, storage or navigation"; exit 1; fi
  if [ ! -f "$f" ]; then echo "normal: $f is deleted"; exit 1; fi
  if ! grep -qE "^import 'package:flutter/(material|widgets|cupertino)\.dart';" "$f"; then echo "normal: $f has no widget code"; exit 1; fi
done
echo "quick: ${files[*]} (screen or widget code against $ref)"
