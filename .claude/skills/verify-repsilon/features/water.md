# Water

The Food tab's `Water intake` row has a pill that logs one cup (250 ml by default) for the day. The row's `<intake> / <goal> ml` line and its ring grow at once.

## Sub-features

- `water-pill` logs one cup from the Food tab.
- `water-total` updates the day's intake line.

## How to get to it (user POV)

- Tab bar, `Food`, the `Water intake` row's `+250 ml` pill.

## Driving it with repsilon.py

Preconditions:

- Onboarding ran, no water is logged today, and no workout is in progress.

- **Open Food.** Run `$R mark`, then `$R tap water/01-tab Food --settle 1.5`. The `Water intake` row shows `0 / <goal> ml`.
- **Log a cup.** Run `$R tap water/02-pill "~Log \d+ ml of water"`. The pill's content description is `Log 250 ml of water` at the default cup size.
- **Proof.** Run `$R see water/03-total "~250 / \d+ ml"`, `$R shot water/03-total` and `$R log-since water/log --expect water`. The intake line reads `250 / 2500 ml` (the goal follows body weight), and the log holds one `water` line with `"ml":250`.

## Gotchas

- `Food` shows twice once the tab is open: the tab bar label and the page title. Tap it from another tab.
- A second run on the same day starts above 0 ml. Match the total the new cup makes, not `250`.
- A fast second tap on the pill within 400 ms is dropped by design (ADR 0034).
- At text sizes over 130% the pill moves under the labels. The handle is the same.
