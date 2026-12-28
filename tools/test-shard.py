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
    "test/form/fit_test.dart": {"male body": 68, "bodybuilder": 54},
    "test/form/clear_test.dart": {"the male": 54},
    "test/exercises/fit_exercises_test.dart": {"map open.*1.0x": 66, "map open": 66, "push_up|filter set": 62, "squat|face_pull": 48},
    "test/workout/fit_test.dart": {"GZCLP": 55, "T1 of 10|hidden": 51, "Swap|missed set": 73, "warm-ups|RPE shown": 63},
    "test/settings_ui/fit_test.dart": {"Build|science": 56},
    "test/app/track_menu_test.dart": {"only between words": 66, "finger dragged": 56},
}
SECONDS = {
    "test/workout/number_wheel_test.dart": 77,
    "test/workout/fit_test.dart": 72,
    "test/home/fit_test.dart": 66,
    "test/stretch_ui/fit_routine_test.dart": 66,
    "test/stretch_ui/fit_list_test.dart": 64,
    "test/stretch_ui/fit_default_test.dart": 61,
    "test/app/kept_tabs_test.dart": 59,
    "test/exercises/fit_exercises_test.dart": 56,
    "test/settings_ui/fit_test.dart": 54,
    "test/form/fit_test.dart": 53,
    "test/workout/next_set_bar_test.dart": 53,
    "test/onboarding/onboarding_test.dart": 52,
    "test/settings_ui/builder_test.dart": 52,
    "test/account/fit_film_test.dart": 51,
    "test/app/reminders_test.dart": 51,
    "test/form/clear_test.dart": 51,
    "test/history/fit_history_test.dart": 51,
    "test/cardio/fit_cardio_test.dart": 46,
    "test/log/load_test.dart": 44,
    "test/workout/flow_test.dart": 44,
    "test/exercises/ladder_test.dart": 41,
    "test/stretch_ui/fit_player_test.dart": 39,
    "test/app/status_edge_test.dart": 37,
    "test/app/workout_bar_content_test.dart": 33,
    "test/onboarding/onboarding_fit_test.dart": 33,
    "test/workout/fit_bar_test.dart": 33,
    "test/ui/fit_largest_test.dart": 32,
    "test/form/moves_test.dart": 31,
    "test/food_ui/fit_food_test.dart": 28,
    "test/workout/first_workout_test.dart": 27,
    "test/app/track_menu_test.dart": 26,
    "test/social/fit_test.dart": 26,
    "test/form/added_test.dart": 25,
    "test/onboarding/notice_action_test.dart": 25,
    "test/workout/fit_pick_time_test.dart": 25,
    "test/account/progress_photos_test.dart": 24,
    "test/app/shell_test.dart": 22,
    "test/exercises/muscle_rows_test.dart": 22,
    "test/stretch_ui/stretch_screen_test.dart": 20,
    "test/workout/record_badge_test.dart": 20,
    "test/account/photo_kill_test.dart": 19,
    "test/form_ui/ghost_test.dart": 19,
    "test/workout/tap_count_test.dart": 19,
    "test/exercises/exercises_screen_test.dart": 18,
    "test/exercises/figures_ahead_test.dart": 18,
    "test/form_ui/head_test.dart": 18,
    "test/account/fit_account_test.dart": 17,
    "test/form/sides_test.dart": 16,
    "test/form/steady_test.dart": 16,
    "test/home/meals_test.dart": 16,
    "test/app/pages_test.dart": 15,
    "test/home/train_at_home_ui_test.dart": 15,
    "test/stretch_ui/routine_screen_test.dart": 15,
    "test/app/back_test.dart": 13,
    "test/app/kotlin_bytes_test.dart": 13,
    "test/app/notice_log_test.dart": 13,
    "test/food_ui/food_test.dart": 13,
    "test/photos/edits_test.dart": 13,
    "test/app/closing_page_test.dart": 12,
    "test/app/keyboard_test.dart": 12,
    "test/log/rounding_test.dart": 12,
    "test/ui/controls_test.dart": 12,
    "test/proofs/motion/row_zoom_test.dart": 11,
    "test/settings_ui/settings_test.dart": 11,
    "test/app/page_below_test.dart": 10,
    "test/exercises/progress_switch_test.dart": 10,
    "test/history/pages_route_test.dart": 10,
    "test/onboarding/account_wiring_test.dart": 10,
    "test/stretch_ui/player_test.dart": 10,
    "test/account/auto_align_test.dart": 9,
    "test/app/back_stack_test.dart": 9,
    "test/exercises/fill_order_test.dart": 9,
    "test/history/history_screen_test.dart": 9,
    "test/onboarding/profile_test.dart": 9,
    "test/workout/missed_set_test.dart": 9,
    "test/exercises/exercises_test.dart": 8,
    "test/food_ui/fewer_taps_test.dart": 8,
    "test/history/playtest_display_test.dart": 8,
    "test/home/home_test.dart": 8,
    "test/log/commands_scripts_test.dart": 8,
    "test/photos/photos_shelf_test.dart": 8,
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
