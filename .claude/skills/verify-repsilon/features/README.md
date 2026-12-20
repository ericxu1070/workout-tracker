# Repsilon verification map

This folder is the maintained recipe for proving Repsilon's user-facing features on a device. Read `../SKILL.md` first for launch, doctor and safety rules, then use the matching feature file.

## Baseline preconditions

- The debug app `dev.gzclp.tracker.debug` is the Flutter build of this checkout, installed on the device.
- `ANDROID_SERIAL` names the one device to drive, and `$R doctor` passes.
- `RUN` is set by `eval "$($R start)"`.
- The chain starts from `$R reset`, which saves the old debug log and clears the app, so onboarding shows.
- `R=.claude/skills/verify-repsilon/scripts/repsilon.py`.

## Driving conventions

- Run the features in the order below. Each one starts from the state the one before it left.
- Drive by visible text or content description only (`$R tap`, `$R see`). Never tap coordinates.
- Before each feature, run `$R mark`. After its action, run `$R log-since <feature>/log --expect <type>`.
- When a handle is not found, run `$R dump` and read what is on screen before changing anything.

## Proof and skip reporting

- Each feature folder in `RUN` holds the dumps the taps read, at least one screenshot of the end state, and `log.jsonl`.
- A feature passes only when `log-since` exits 0 on its expected types and the screenshot shows the end state named in its file.
- History writes no line. Its proof is the screen listing what the workout and quick log steps wrote, with those lines cited.
- Report a feature that could not run with the command that failed and the unmet precondition. Never report a skipped feature as passed.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph describing the user-visible behavior, then exactly four H2 sections in this order: `Sub-features`, `How to get to it (user POV)`, `Driving it with repsilon.py`, `Gotchas`.

## Features

1. [Onboarding](./onboarding.md) sets up a new install: started fresh, plan answers given, 5RMs entered, setup left on Home.
2. [Lifting workout](./workout.md) starts the next program workout from Home, logs one set and ends the workout.
3. [Quick log](./quick-log.md) logs sets outside any workout.
4. [Water](./water.md) logs a cup of water from Track, Food.
5. [History](./history.md) lists the workout and the quick log under Progress, All.

Out of scope: the Social tab (needs Google sign-in), sign-in and backup restore, and the features cut in #227 (Health Connect, push and Firebase, Challenges, Loaded motion, Social feed).
