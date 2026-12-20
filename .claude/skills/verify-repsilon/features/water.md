# Water

The Food tab's `Water intake` row has a pill that logs one cup (250 ml by default) for the day. The row's `<intake> / <goal> ml` line and its ring grow at once.

## Sub-features

- `water-pill` logs one cup from the Food tab.
- `water-total` updates the day's intake line.

## How to get to it (user POV)

- Tab bar, `Track`, `Food`, the `Water intake` row's `+250 ml` pill.

## Driving it with repsilon.py

Preconditions:

- Onboarding ran, no water is logged today, and the workout page from quick log is open.

- **Open Food.** Run `$R mark`, `$R tap water/00-home Back --settle 1.5` (Home), `$R tap water/01-track Track --settle 1.5`, then `$R tap water/02-food Food --settle 2`. The `Water intake` row reads `0 / <goal> ml`.
- **Log a cup.** Run `$R tap water/03-pill "~(?s)Log \d+ ml of water.*" --settle 1`. The pill's description is `Log 250 ml of water\n+250 ml` at the default cup size.
- **Proof.** Run `$R see water/04-total "~(?s)Water intake\n250 / [\d,]+ ml"`, `$R shot water/04-total` and `$R log-since water/log --expect water`. The intake line reads `250 / 2,500 ml` (the goal follows body weight), and the log holds one `water` line with `"ml":250`.

## Gotchas

- `Food` is a page opened from the `Track` menu, not a tab.
- A second run on the same day starts above 0 ml. Match the total the new cup makes, not `250`. Thousands carry a comma (`2,500`).
- A fast second tap on the pill within 400 ms is dropped by design (ADR 0034).
- At text sizes over 130% the pill moves under the labels. The handle is the same.
