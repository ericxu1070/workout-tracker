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
$R tap onboarding/01-account "Start fresh" --settle 2
$R tap onboarding/02-level "~(?s)Regular.*"
$R tap onboarding/02-level-next Continue --settle 1.5
$R tap onboarding/03-goal Stronger
$R tap onboarding/03-goal-next Continue --settle 1.5
$R tap onboarding/04-time "~(?s)Normal.*"
$R tap onboarding/04-time-next Continue --settle 1.5
$R tap onboarding/05-place Gym
$R tap onboarding/05-place-next Continue --settle 1.5
$R tap onboarding/06-plan "~(?s)Squat\n45 lb" --settle 1.5
$R swipe
$R tap onboarding/07-known "I know my 5RMs" --settle 1.5
$R swipe
$R tap onboarding/08-squat "Squat 5-rep max"
for w in 225 185 275 115; do $R type $w; $R key KEYCODE_ENTER; done
$R see onboarding/09-weights "~(?s)Squat\nT1 190 lb · T2 145 lb.*"
$R tap onboarding/10-done Done --settle 1.5
$R tap onboarding/11-later Later --settle 2
$R see onboarding/12-home "Next workout" --wait 10
$R shot onboarding/12-home
$R log-since onboarding/log --expect program_start

step workout
$R mark
$R tap workout/01-start "Start workout" --settle 2.5
$R tap workout/02-log-set "Log Squat set 1" --settle 1.5
$R shot workout/03-set-logged
$R log-since workout/log-set --expect session_start --expect set
$R tap workout/04-skip-rest "Skip rest" --settle 1.5
$R tap workout/05-buzz "Not now" --optional --settle 1.5
$R tap workout/06-skip-rest "Skip rest" --settle 1.5
$R tap workout/07-end "End workout" --settle 1.5
$R tap workout/08-confirm "End workout" --settle 2.5
$R see workout/09-home "Done for today"
$R shot workout/09-home
$R log-since workout/log --expect session_end

step quick-log
$R mark
$R tap quick-log/01-track Track --settle 1.5
$R tap quick-log/02-workout Workout --settle 1.5
$R tap quick-log/03-quick "Quick log" --settle 1.5
$R tap quick-log/04-search "Search exercises" --settle 1
$R type push-up
$R tap quick-log/05-pick "~Push-up\nChest" --settle 1.5
$R shot quick-log/06-sheet
$R tap quick-log/06-log "~Log \d+ × 10" --settle 1.5
$R see quick-log/07-saved "~Saved Push-up · \d+ × 10"
$R shot quick-log/07-logged
$R log-since quick-log/log --expect one_off

step water
$R mark
$R tap water/01-track Track --settle 1.5
$R tap water/02-food Food --settle 2
$R tap water/03-pill "~(?s)Log \d+ ml of water.*" --settle 1
$R see water/04-total "~(?s)Water intake\n250 / [\d,]+ ml"
$R shot water/04-total
$R log-since water/log --expect water

step history
$R mark
$R tap history/00-home Back --settle 1.5
$R tap history/01-tab Progress --settle 2
$R tap history/02-all All --settle 2
$R see history/03-list "~(?s)Quick log\n.*Push-up · \d+ × 10"
$R shot history/03-list
$R tap history/04-open "~(?s)Workout A1\n.*" --settle 2
$R see history/05-workout "~(?s)Set 1\n.*190 lb.*"
$R shot history/05-workout
$R log-since history/log

step done
echo "PASS: every feature in features/README.md, evidence in $RUN"
