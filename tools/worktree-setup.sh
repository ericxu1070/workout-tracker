#!/usr/bin/env bash
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"

install -m 755 tools/pre-push "$(git rev-parse --path-format=absolute --git-common-dir)/hooks/pre-push"

command -v flutter >/dev/null || eval "$(mise env -s bash)"
(cd flutter && flutter pub get >/dev/null) ||
  echo "flutter pub get failed (fine if an agent is mid-edit); the worktree is ready." >&2

echo "Ready. Emulator for this worktree: tools/emu.sh start (prints its serial), tools/emu.sh stop when done."
