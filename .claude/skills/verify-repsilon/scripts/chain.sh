#!/usr/bin/env bash
set -euo pipefail
R="$(dirname "$0")/repsilon.py"
: "${ANDROID_SERIAL:?export ANDROID_SERIAL first}"
: "${RUN:?eval \"\$($R start)\" first}"
step() { echo "== $1"; }

step reset
$R doctor ${PHONE:+--phone}
$R reset
$R see 00-ready "Have a log already?" --wait 15

step onboarding
$R mark
$R tap onboarding/01-account Skip
$R tap onboarding/02-program Continue
$R tap onboarding/03-squat "Squat 5-rep max"; $R type 225
$R tap onboarding/04-bench "Bench press 5-rep max"; $R type 185
$R tap onboarding/05-deadlift "Deadlift 5-rep max"; $R type 275
$R tap onboarding/06-ohp "Overhead press 5-rep max"; $R type 115; $R key KEYCODE_ENTER
$R tap onboarding/07-weights Continue
$R tap onboarding/08-body Continue --settle 1.5
$R tap onboarding/09-weight Skip
$R tap onboarding/10-goals Continue
$R tap onboarding/11-reminders Continue
$R tap onboarding/12-look "Finish setup"
$R see onboarding/13-workout-tab "Start or log" --wait 10
$R shot onboarding/13-workout-tab
$R log-since onboarding/log --expect program_start

step workout
$R mark
$R tap workout/01-menu "Start or log"
$R tap workout/02-start "Start workout" --settle 1.5
$R tap workout/03-starting-weight "Save and continue" --settle 1.5
$R tap workout/04-permission "~Don.t allow" --any-app --optional
$R tap workout/05-log-set "Log Squat set 1"
$R shot workout/06-set-logged
$R log-since workout/log-set --expect session_start --expect set
$R tap workout/07-skip-rest "Skip rest"
$R tap workout/08-end "End workout"
$R tap workout/09-confirm "End workout" --settle 2
$R see workout/10-ended "Workout B1"
$R shot workout/10-ended
$R log-since workout/log --expect session_end

step quick-log
$R mark
$R tap quick-log/01-menu "Start or log"
$R tap quick-log/02-quick "Quick log"
$R tap quick-log/03-search "Search exercises"; $R type push
$R tap quick-log/04-pick Push-up
$R shot quick-log/05-sheet
$R tap quick-log/05-log "~Log 3 × 10" --settle 1.5
$R shot quick-log/06-logged
$R log-since quick-log/log --expect one_off

step water
$R mark
$R tap water/01-tab Food --settle 1.5
$R tap water/02-pill "~Log \d+ ml of water"
$R see water/03-total "~250 / \d+ ml"
$R shot water/03-total
$R log-since water/log --expect water

step history
$R mark
$R tap history/01-tab History --settle 1.5
$R tap history/02-all All --settle 1.5
$R see history/03-list "~.*Push-up · 3 × 10"
$R shot history/03-list
$R tap history/04-open "Workout A1" --settle 1.5
$R see history/05-workout "Set 1"
$R shot history/05-workout
$R log-since history/log

step done
echo "PASS: every feature in features/README.md, evidence in $RUN"
