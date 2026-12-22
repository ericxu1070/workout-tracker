---
name: verify-repsilon
description: "Drive the Repsilon Android app (debug build, dev.gzclp.tracker.debug) on a USB phone or an emulator over adb, the way a user taps it, and capture a screenshot, the UI dump it drove from, and the event-log lines each action wrote. Use to prove a change works in the real app: onboarding, a lifting workout, quick log, water on the Food tab, History."
---

# Verify Repsilon on a device

Repsilon is a Flutter Android app. The surface is the phone screen. This skill drives the debug build, `dev.gzclp.tracker.debug` ("Repsilon test"), which installs beside the release app with its own data. Every user action lands as one line in the app's event log, `files/gzclp-log.jsonl` in the debug app's private storage, so each step has a side effect to read back (`docs/log-format.md` is the line contract).

The helper is `scripts/repsilon.py` in this folder (Python 3, standard library only). It finds a node by its text, content description or resource ID in an `adb shell uiautomator dump`, taps its center, and saves the dump next to a screenshot and the new log lines. Flutter exposes each number and search field’s spoken label as its resource ID.

```bash
R=.claude/skills/verify-repsilon/scripts/repsilon.py
$R --help
```

## Safety rules

- Never touch the release app `dev.gzclp.tracker`: no install, uninstall, `pm clear`, or `run-as`. It holds Eric's real training log. The helper hardcodes the debug package and has no flag to change it.
- `tap` and `see` match only nodes owned by the debug app. If another app is in front (the release app, the launcher), they fail instead of driving it. `--permission` matches the system permission dialog (`*.permissioncontroller`) instead, such as the notification permission prompt.
- Wipe the debug app only with `$R reset`. It copies the existing debug log into the run folder first (`pre-reset-log.jsonl`), then runs `pm clear`. Never run `pm clear` by hand, because the debug log can hold a copy of Eric's real history (README: "To try one with your log").
- Every command but `start` and `doctor` refuses to run when several devices are attached and `ANDROID_SERIAL` names none, and `reset` refuses until `ANDROID_SERIAL` is set. Export it before installing the APK too.
- `reset` refuses to run twice in one RUN, so a rerun never overwrites the only copy of the old log. A rerun after a failure starts with `eval "$($R start)"` for a fresh RUN.
- The repo is public. `pre-reset-log.jsonl` never goes in a commit: `start` writes a `.gitignore` into each run folder that keeps it (and `.mark`) out, and `chain.txt` records how many lines it held. Before committing evidence, open every screenshot. A notification banner with personal text stays out of the commit unless Eric says otherwise.

## Launch

1. Prepare the worktree once: `tools/worktree-setup.sh`.
2. Pick the device and pin it:
   - Phone: plug it in with USB debugging on, run `adb devices -l`, accept the prompt on the phone if the state is `unauthorized`.
   - Emulator: `tools/emu.sh start` prints this worktree's serial. If it fails with `emulator/emulator: No such file or directory`, `ANDROID_HOME` names an SDK without the emulator: run it as `ANDROID_HOME="$(sed -n 's/^sdk.dir=//p' flutter/android/local.properties)" tools/emu.sh start`, and the same for `stop`.
   - Then `export ANDROID_SERIAL=<serial>`.
3. From the repo root, build and install the Flutter debug app with `(cd flutter && flutter build apk --debug) && adb install -r flutter/build/app/outputs/flutter-apk/app-debug.apk`. It never touches the release app.
4. Make a run folder and record the device: `eval "$($R start)"` (or `eval "$($R start --root pr-shots/verify-repsilon)"` for a run that goes in a PR), then `$R doctor`. A proof that claims the real phone runs `$R doctor --phone`, which fails on an emulator, and its `device.txt` names the phone's model and Android version, never its serial.
5. Start from an empty debug app: `$R reset`. Ready means the dump shows the onboarding title: `$R see 00-ready "Have a log already?" --wait 15`.

`reset` wipes the debug app's data, so onboarding runs again. To drive an app that is already set up, skip `reset` and run `$R launch`.

## Doctor

`$R doctor` is read-only. Run it first, and again whenever a step fails oddly. It checks:

- Exactly one ready device (or the one `ANDROID_SERIAL` names), its model, and whether it is an emulator or a real phone. With `RUN` set it writes `device.txt` into the run folder.
- `dev.gzclp.tracker.debug` is installed, with its version and install time. An old install time means the new APK did not reach this device.
- The screen is awake and unlocked. A locked phone needs a person to unlock it.
- The focused window and the debug log's line count.

## Drive

The features run as one chain from an empty app, in this order. Each later feature needs the state the earlier ones left. The recipes are in `features/`:

1. [Onboarding](features/onboarding.md): start fresh, answer the plan questions, enter four 5RMs, leave setup. Writes `program_start`.
2. [Lifting workout](features/workout.md): Start workout, log one set, End workout. Writes `session_start`, `set`, `session_end`.
3. [Quick log](features/quick-log.md): log push-ups outside a workout. Writes one `one_off` line per set.
4. [Water](features/water.md): Track, Food, the water pill. Writes `water`.
5. [History](features/history.md): Progress, All. Reads what steps 2 and 3 wrote. Writes nothing.

`scripts/chain.sh` runs the whole chain, from `doctor` and `reset` to History, exactly as the feature files write it, and stops at the first failure. It needs `ANDROID_SERIAL` and `RUN`. `PHONE=1` adds `doctor --phone`:

```bash
export ANDROID_SERIAL=<serial>
eval "$($R start)"
PHONE=1 .claude/skills/verify-repsilon/scripts/chain.sh
```

`chain.sh` stops at the first failure. Fix the cause, then rerun from `eval "$($R start)"`: a fresh RUN, because `reset` refuses a RUN it already reset.

When a feature file changes, change `chain.sh` with it. To check one feature, run its file's commands by hand from the state the chain leaves before it.

The helper's verbs:

| Command | What it does |
| --- | --- |
| `$R tap <step> <handle>` | Dump the screen into `RUN/<step>.xml`, tap the first debug-app node whose text, content-desc or resource-id equals `<handle>`. `~<regex>` matches by full regex (`~(?s)` lets `.` cross a newline). `@EditText` matches a clickable text field by class, for fields with no label; pick one with `--index N`. `--index N` picks a later match, `--scroll N` swipes up while looking, `--wait S` keeps looking for S seconds, `--optional` succeeds without a tap when the node never shows, `--permission` matches the permission dialog instead of the debug app. |
| `$R see <step> <handle>` | The same lookup, no tap: proves the node is on screen. |
| `$R dump [step]` | Print every node with text, content-desc or resource-id (`*` marks clickable). Read this when a handle is not found. |
| `$R type <text>` | Type into the focused field. |
| `$R swipe` | Swipe the page up once. |
| `$R key <KEYCODE>` | Send a key, such as `KEYCODE_ENTER` (the keyboard's Done on the last field). |
| `$R shot <step>` | Save the screen as `RUN/<step>.png`. |
| `$R mark` | Remember the log's length. |
| `$R log-since <name> --expect <type>` | Save the log lines written since the mark as `RUN/<name>.jsonl`, move the mark, and fail unless a new line has each expected `type`. |

Step names may hold a folder, such as `workout/03-logged`, so each feature's evidence sits in its own folder.

## Evidence

A feature passes when its folder holds:

- the UI dump each tap drove from (`*.xml`),
- a screenshot of the resulting state (`*.png`),
- `log.jsonl`, the lines the feature wrote, and `log-since` exited 0 on the expected types.

Proof standards:

- Drive the real user path only: taps and typing on screen. No debug activities, no writing the log by hand, no `am broadcast`.
- Capture the action and the state after it, not only the last screen.
- The side effect is the log line. A screen that looks right with no line in `log.jsonl` is a fail.
- A missing precondition fails the feature with its reason in the run notes. Never shorten a journey to make it pass.

## Cleanup

- Leave the debug app installed and its data as the run left it. The next run's `reset` saves that log before clearing it.
- `tools/emu.sh stop` if you started an emulator. Kill only what you started.
- The run folder is the evidence: cleanup never deletes it. Runs default to `~/.cache/verify-repsilon/<time>/`. A PR run uses `pr-shots/verify-repsilon/<time>/`, which the repo removes before merge.
- After cleanup, check the evidence survived: `find "$RUN" -name '*.png' | wc -l` and `find "$RUN" -name log.jsonl`.

## Keeping the map honest

The map in `features/` names screen text that changes with the app. When a handle stops matching, fix the feature file in the same PR as the UI change. `/pstack:maintain-verification-skill` audits the whole map against the code.
