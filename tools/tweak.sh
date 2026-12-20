#!/usr/bin/env bash
set -uo pipefail

usage="usage: tools/tweak.sh start [-d <device>] | reload [--restart] | shot | stop
Keeps this worktree's app running under flutter run for quick UI tweaks.
  start   runs the app in the background: on the phone if adb lists one, else -d linux.
          Waits until the app is up. Does nothing if it already runs.
  reload  hot reload (SIGUSR1), or hot restart with --restart (SIGUSR2). Waits for flutter's
          Reloaded or Restarted line and prints it.
  shot    saves a screenshot of the running app and prints its path.
  stop    stops the app.
State and the flutter log live in flutter/build/tweak/ (log: flutter/build/tweak/run.log)."

top="$(git rev-parse --show-toplevel)" || exit 2
dir="$top/flutter/build/tweak" pid="$top/flutter/build/tweak/flutter.pid" log="$top/flutter/build/tweak/run.log"
mkdir -p "$dir"
command -v flutter >/dev/null || eval "$(mise env -s bash)"
adb="$(command -v adb || echo "${ANDROID_HOME:-$HOME/Android/Sdk}/platform-tools/adb")"

running() { [ -s "$pid" ] && kill -0 "$(cat "$pid")" 2>/dev/null; }
wait_log() {
  local pattern="$1" from="$2" limit="$3" t0=$SECONDS
  while [ $((SECONDS - t0)) -lt "$limit" ]; do
    tail -n +"$from" "$log" | grep -m1 -E "$pattern" && return 0
    pgrep -f -- "--pid-file $pid" >/dev/null || { echo "flutter run exited; tail of $log:" >&2; tail -20 "$log" >&2; return 1; }
    sleep 1
  done
  echo "timed out after $limit s waiting for /$pattern/ in $log" >&2
  return 1
}
descendants() { local c; for c in $(ps -o pid= --ppid "$1"); do echo "$c"; descendants "$c"; done; }

case "${1:-}" in
  start)
    if running; then echo "already running: $(cat "$dir/device")"; exit 0; fi
    device=""
    [ "${2:-}" = -d ] && device="${3:-}"
    if [ -z "$device" ]; then
      device="$("$adb" devices 2>/dev/null | awk 'NR > 1 && $2 == "device" { print $1; exit }')"
      [ -n "$device" ] || device=linux
    fi
    echo "$device" >"$dir/device"
    rm -f "$pid"
    : >"$log"
    (cd "$top/flutter" && setsid flutter run -d "$device" --pid-file "$pid" </dev/null >"$log" 2>&1 &)
    t0=$SECONDS
    until [ -s "$pid" ]; do
      [ $((SECONDS - t0)) -lt 600 ] || { echo "app not up after 600 s; see $log" >&2; exit 1; }
      sleep 2
      [ $((SECONDS - t0)) -lt 5 ] || pgrep -f -- "--pid-file $pid" >/dev/null || { echo "flutter run exited; tail of $log:" >&2; tail -20 "$log" >&2; exit 1; }
    done
    echo "running on $device after $((SECONDS - t0)) s (log: $log)"
    ;;
  reload)
    running || { echo "not running: tools/tweak.sh start" >&2; exit 1; }
    from=$(($(wc -l <"$log") + 1))
    if [ "${2:-}" = --restart ]; then sig=USR2 want='Restarted application'; else sig=USR1 want='Reloaded [0-9]+ of'; fi
    kill -"$sig" "$(cat "$pid")"
    wait_log "$want|Error|error:" "$from" 120 | grep -E "$want" || { echo "reload failed; tail of $log:" >&2; tail -20 "$log" >&2; exit 1; }
    ;;
  shot)
    running || { echo "not running: tools/tweak.sh start" >&2; exit 1; }
    out="$dir/shot-$(date +%Y%m%d-%H%M%S).png" device="$(cat "$dir/device")"
    if [ "$device" = linux ]; then
      win="$(hyprctl clients -j | jq -r --argjson pids "[$(descendants "$(cat "$pid")" | paste -sd,)]" \
        '[.[] | select(.pid as $p | $pids | index($p))][0].stableId // empty')"
      [ -n "$win" ] || { echo "no window found for the app" >&2; exit 1; }
      grim -T "$win" "$out" || exit 1
    else
      "$adb" -s "$device" exec-out screencap -p >"$out" || exit 1
    fi
    echo "$out"
    ;;
  stop)
    if running; then
      p="$(cat "$pid")"
      kill -- -"$p" 2>/dev/null || kill "$p"
      for _ in $(seq 20); do kill -0 "$p" 2>/dev/null || break; sleep 0.5; done
      kill -0 "$p" 2>/dev/null && kill -9 "$p"
    fi
    rm -f "$pid"
    echo stopped
    ;;
  *) echo "$usage" >&2; exit 2 ;;
esac
