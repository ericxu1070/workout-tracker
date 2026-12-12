#!/usr/bin/env bash
set -euo pipefail

if [ $# -lt 2 ] || [ $# -gt 3 ]; then
  echo "usage: oracle/run.sh IN_DIR WORK_DIR [TODAY]" >&2
  exit 2
fi

root=$(cd "$(dirname "$0")/.." && pwd)
in=$(realpath "$1")
work=$(realpath -m "$2")
today=${3:-2030-03-15}

rm -rf "$work/kotlin" "$work/dart"
mkdir -p "$work/kotlin" "$work/dart"

(cd "$root" && ./gradlew -q :app:testDebugUnitTest --tests '*oracle.OracleDigestTest' --rerun \
  -PgzclpOracleIn="$in" -PgzclpOracleOut="$work/kotlin" -PgzclpOracleToday="$today")

dart_ran=0
if [ -f "$root/flutter/tool/oracle_digest.dart" ]; then
  (cd "$root/flutter" && dart run tool/oracle_digest.dart "$in" "$work/dart" --today "$today")
  dart_ran=1
else
  echo "Dart digest skipped: flutter/tool/oracle_digest.dart does not exist yet"
fi

inputs=0
differ=()
for f in "$in"/*.jsonl; do
  [ -e "$f" ] || continue
  inputs=$((inputs + 1))
  name=$(basename "$f" .jsonl)
  [ -s "$work/kotlin/$name.digest" ] || { echo "no Kotlin digest for $name" >&2; exit 1; }
  if [ "$dart_ran" = 1 ] && ! cmp -s "$work/kotlin/$name.digest" "$work/dart/$name.digest"; then
    differ+=("$name")
  fi
done

if [ "$dart_ran" = 1 ]; then
  echo "inputs=$inputs differ=${#differ[@]}"
  [ ${#differ[@]} -eq 0 ] || printf '%s\n' "${differ[@]}"
  [ ${#differ[@]} -eq 0 ]
else
  echo "inputs=$inputs kotlin=$inputs"
fi
