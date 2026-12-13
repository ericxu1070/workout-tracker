#!/usr/bin/env bash
set -euo pipefail
dir="${1:?usage: tools/cutover.sh CHECKOUT (replaces its asset symlinks with copies, then deletes its app/ and desktop/)}"
cd "$dir"
root="$(pwd -P)"
[ -d flutter ] && [ -d app ] || { echo "$root is not a checkout before cutover" >&2; exit 1; }

for asset in food form; do
  link="flutter/assets/$asset"
  [ -L "$link" ] || { echo "$link is not a symlink" >&2; exit 1; }
  src="$(readlink -f "$link")"
  case "$src" in "$root"/app/*) ;; *) echo "$link points outside app/: $src" >&2; exit 1 ;; esac
  rm "$link"
  cp -r "$src" "$link"
done

rm -rf app desktop

dangling="$(find flutter -type l ! -exec test -e {} \; -print)"
[ -z "$dangling" ] || { echo "Symlinks left dangling: $dangling" >&2; exit 1; }
echo "Cut over $root: flutter/assets/food and flutter/assets/form are copies; app/ and desktop/ are gone."
