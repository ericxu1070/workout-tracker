#!/usr/bin/env python3
"""Print the test files of one CI shard, balanced by measured seconds.

Usage, from flutter/: ../tools/test-shard.py INDEX TOTAL
"""
import pathlib
import subprocess
import sys
import urllib.parse

DEFAULT = 3
# Files whose slow tests run apart, in another shard than the rest: a pattern for each part.
PARTS = {
    "test/exercises/fit_exercises_test.dart": {"muscle map open": 144, "push_up|squat|face_pull": 109},
    "test/workout/fit_test.dart": {"GZCLP|T1 of 10|hidden": 106, "Swap|RPE shown|missed set": 135, "warm-ups|one-sided set": 88},
    "test/settings_ui/fit_test.dart": {"Build|science": 112},
    "test/stretch_ui/fit_routine_test.dart": {"Add move": 86},
    "test/app/track_menu_test.dart": {"only between words": 110, "finger dragged": 80},
}
SECONDS = {
    "test/form/fit_test.dart": 150,
    "test/home/fit_test.dart": 133,
    "test/app/reminders_test.dart": 128,
    "test/workout/number_wheel_test.dart": 127,
    "test/exercises/fit_exercises_test.dart": 104,
    "test/app/kept_tabs_test.dart": 103,
    "test/stretch_ui/fit_list_test.dart": 101,
    "test/stretch_ui/fit_default_test.dart": 100,
    "test/account/fit_film_test.dart": 95,
    "test/settings_ui/builder_test.dart": 92,
    "test/history/fit_history_test.dart": 89,
    "test/settings_ui/fit_test.dart": 85,
    "test/cardio/fit_cardio_test.dart": 80,
    "test/onboarding/onboarding_test.dart": 79,
    "test/form/moves_test.dart": 77,
    "test/log/load_test.dart": 75,
    "test/workout/next_set_bar_test.dart": 69,
    "test/workout/fit_test.dart": 66,
    "test/stretch_ui/fit_routine_test.dart": 63,
    "test/app/status_edge_test.dart": 61,
    "test/ui/fit_largest_test.dart": 59,
    "test/app/workout_bar_content_test.dart": 58,
    "test/exercises/ladder_test.dart": 58,
    "test/form/added_test.dart": 53,
    "test/food_ui/fit_food_test.dart": 53,
    "test/social/fit_test.dart": 52,
    "test/workout/flow_test.dart": 51,
    "test/stretch_ui/fit_player_test.dart": 48,
    "test/app/track_menu_test.dart": 48,
    "test/workout/fit_bar_test.dart": 47,
    "test/onboarding/onboarding_fit_test.dart": 47,
    "test/stretch_ui/stretch_screen_test.dart": 36,
    "test/ui/controls_test.dart": 35,
    "test/account/progress_photos_test.dart": 34,
    "test/form/sides_test.dart": 33,
    "test/workout/first_workout_test.dart": 32,
    "test/account/fit_account_test.dart": 32,
    "test/exercises/exercises_screen_test.dart": 31,
    "test/account/photo_kill_test.dart": 30,
    "test/stretch_ui/routine_screen_test.dart": 29,
    "test/home/meals_test.dart": 26,
    "test/log/rounding_test.dart": 26,
    "test/onboarding/notice_action_test.dart": 24,
    "test/proofs/motion/row_zoom_test.dart": 23,
    "test/form/steady_test.dart": 23,
    "test/app/shell_test.dart": 22,
    "test/exercises/figures_ahead_test.dart": 21,
    "test/workout/record_badge_test.dart": 20,
    "test/app/notice_log_test.dart": 20,
    "test/workout/fit_pick_time_test.dart": 19,
    "test/app/kotlin_bytes_test.dart": 18,
    "test/app/keyboard_test.dart": 18,
    "test/app/closing_page_test.dart": 18,
    "test/app/back_test.dart": 18,
    "test/history/playtest_display_test.dart": 16,
}


def arg(file, part):
    """The part's tests are those its pattern finds and no earlier one did; part None is the rest."""
    if file not in PARTS:
        return file
    parts = list(PARTS[file])
    earlier = "".join(f"(?!.*({p}))" for p in (parts[:parts.index(part)] if part else parts))
    return f"{file}?name={urllib.parse.quote('^' + earlier + (f'.*({part})' if part else ''))}"


def split(files, total):
    work = {(f, part): s for f in files for part, s in [*PARTS.get(f, {}).items(), (None, SECONDS.get(f, DEFAULT))]}
    shards = [[] for _ in range(total)]
    load = [0] * total
    for item in sorted(work, key=lambda w: (-work[w], str(w))):
        # Two parts of a file in one flutter test would run in one process.
        i = min((i for i in range(total) if item[0] not in [f for f, _ in shards[i]]), key=lambda i: load[i])
        shards[i].append(item)
        load[i] += work[item]
    return shards, load


def main():
    index, total = map(int, sys.argv[1:])
    files = {p.as_posix() for p in pathlib.Path("test").rglob("*_test.dart")}
    tracked = subprocess.check_output(["git", "ls-files", "test"], text=True).split()
    missed = {f for f in tracked if f.endswith("_test.dart")} - files
    shards, load = split(files, total)
    if len(files) <= 5 or missed or sorted(f for s in shards for f, part in s if part is None) != sorted(files):
        sys.exit(f"::error::Bad split of {len(files)} test files, missed {sorted(missed)}.")
    print(f"Shard {index} of {total}: {len(shards[index])} of {len(files)} files, weight {load[index]}.", file=sys.stderr)
    print("\n".join(arg(*item) for item in shards[index]))


main()
