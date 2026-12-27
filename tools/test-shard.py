#!/usr/bin/env python3
"""Print the test files of one CI shard, balanced by measured seconds.

Usage, from flutter/: ../tools/test-shard.py INDEX TOTAL
"""
import pathlib
import subprocess
import sys

DEFAULT = 3
SECONDS = {
    "test/exercises/fit_exercises_test.dart": 1038,
    "test/workout/fit_test.dart": 434,
    "test/settings_ui/fit_test.dart": 318,
    "test/stretch_ui/fit_list_test.dart": 272,
    "test/stretch_ui/fit_default_test.dart": 252,
    "test/home/fit_test.dart": 184,
    "test/history/fit_history_test.dart": 164,
    "test/app/track_menu_test.dart": 157,
    "test/form/fit_test.dart": 150,
    "test/stretch_ui/fit_routine_test.dart": 132,
    "test/app/reminders_test.dart": 91,
    "test/workout/number_wheel_test.dart": 90,
    "test/cardio/fit_cardio_test.dart": 77,
    "test/settings_ui/builder_test.dart": 69,
    "test/food_ui/fit_food_test.dart": 67,
    "test/onboarding/onboarding_fit_test.dart": 67,
    "test/account/fit_film_test.dart": 63,
    "test/social/fit_test.dart": 62,
    "test/app/kept_tabs_test.dart": 58,
    "test/onboarding/onboarding_test.dart": 52,
    "test/log/load_test.dart": 50,
    "test/workout/next_set_bar_test.dart": 50,
    "test/stretch_ui/fit_player_test.dart": 46,
    "test/workout/flow_test.dart": 43,
    "test/exercises/ladder_test.dart": 39,
    "test/form/moves_test.dart": 38,
    "test/app/status_edge_test.dart": 38,
    "test/ui/fit_largest_test.dart": 37,
    "test/account/fit_account_test.dart": 34,
    "test/app/workout_bar_content_test.dart": 32,
    "test/workout/fit_bar_test.dart": 30,
    "test/form/added_test.dart": 29,
    "test/workout/first_workout_test.dart": 26,
    "test/workout/fit_pick_time_test.dart": 24,
    "test/exercises/exercises_screen_test.dart": 23,
    "test/ui/controls_test.dart": 23,
    "test/onboarding/notice_action_test.dart": 23,
    "test/stretch_ui/stretch_screen_test.dart": 21,
    "test/exercises/muscle_rows_test.dart": 21,
    "test/workout/record_badge_test.dart": 20,
    "test/stretch_ui/routine_screen_test.dart": 20,
    "test/form/sides_test.dart": 20,
    "test/account/progress_photos_test.dart": 19,
    "test/exercises/figures_ahead_test.dart": 17,
    "test/log/rounding_test.dart": 17,
    "test/app/shell_test.dart": 17,
    "test/home/meals_test.dart": 16,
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
    print(f"Shard {index} of {total}: {len(shards[index])} of {len(files)} files, weight {load[index]}.", file=sys.stderr)
    print("\n".join(shards[index]))


main()
