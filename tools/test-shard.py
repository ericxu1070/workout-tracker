#!/usr/bin/env python3
"""Print the test files of one CI shard, balanced by measured seconds.

Usage, from flutter/: ../tools/test-shard.py INDEX TOTAL
"""
import pathlib
import subprocess
import sys

# Seconds a file adds to a CI run, from the gaps between results in the Test
# logs. Only files of 8 s and up; a new or unlisted file counts as DEFAULT, so
# stale numbers only cost balance, never a test.
DEFAULT = 2
SECONDS = {
    "test/workout/fit_test.dart": 208,
    "test/stretch_ui/fit_default_test.dart": 141,
    "test/settings_ui/fit_test.dart": 127,
    "test/history/fit_history_test.dart": 100,
    "test/home/fit_test.dart": 97,
    "test/exercises/fit_exercises_test.dart": 86,
    "test/account/fit_film_test.dart": 47,
    "test/stretch_ui/fit_routine_test.dart": 41,
    "test/food_ui/fit_food_test.dart": 35,
    "test/onboarding/onboarding_fit_test.dart": 29,
    "test/stretch_ui/fit_player_test.dart": 28,
    "test/ui/fit_largest_test.dart": 23,
    "test/form/moves_test.dart": 21,
    "test/app/reminders_test.dart": 20,
    "test/social/fit_test.dart": 20,
    "test/workout/fit_bar_test.dart": 20,
    "test/app/kept_tabs_test.dart": 19,
    "test/cardio/fit_cardio_test.dart": 19,
    "test/workout/next_set_bar_test.dart": 19,
    "test/workout/number_wheel_test.dart": 19,
    "test/app/workout_bar_content_test.dart": 18,
    "test/workout/first_workout_test.dart": 15,
    "test/exercises/exercises_screen_test.dart": 14,
    "test/exercises/figures_ahead_test.dart": 14,
    "test/workout/fit_pick_time_test.dart": 13,
    "test/app/track_menu_test.dart": 12,
    "test/exercises/muscle_rows_test.dart": 12,
    "test/account/account_cases_test.dart": 11,
    "test/app/shell_test.dart": 11,
    "test/onboarding/notice_action_test.dart": 11,
    "test/account/progress_photos_test.dart": 10,
    "test/workout/flow_test.dart": 10,
    "test/workout/record_badge_test.dart": 9,
    "test/log/rounding_test.dart": 8,
    "test/settings_ui/builder_test.dart": 8,
    "test/settings_ui/settings_test.dart": 8,
    "test/stretch_ui/routine_screen_test.dart": 8,
}


def split(files, total):
    shards = [[] for _ in range(total)]
    load = [0] * total
    for f in sorted(files, key=lambda f: (-SECONDS.get(f, DEFAULT), f)):
        i = load.index(min(load))
        shards[i].append(f)
        load[i] += SECONDS.get(f, DEFAULT)
    return shards, load


def main():
    index, total = map(int, sys.argv[1:])
    files = {p.as_posix() for p in pathlib.Path("test").rglob("*_test.dart")}
    tracked = subprocess.check_output(["git", "ls-files", "test"], text=True).split()
    missed = {f for f in tracked if f.endswith("_test.dart")} - files
    shards, load = split(files, total)
    if len(files) <= 5 or missed or sorted(sum(shards, [])) != sorted(files):
        sys.exit(f"::error::Bad split of {len(files)} test files, missed {sorted(missed)}.")
    print(f"Shard {index} of {total}: {len(shards[index])} of {len(files)} files, about {load[index]} s.", file=sys.stderr)
    print("\n".join(shards[index]))


main()
