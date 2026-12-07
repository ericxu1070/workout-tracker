# 20. Every palette is fitted so text reads at 4.5:1 on every surface

Status: Accepted

## Context

The app ships many themes, including ones derived from the live Omarchy theme on a laptop, and the desktop dashboard reuses the phone's palette. Colors come from themes that were not designed for this app, so legibility is computed, not assumed.

## Decision

- Every text token reads at 4.5:1 on every surface it sits on, flat and in glass; accent marks (selected segment, switch on, slider fill, current chart series), a short set's red check on its red tint, and the current set's accent ring need 3:1. onAccent and onRed text need 4.5:1 on the fills they label (primary pills, the selected segment, active week days, stretch chips, the Delete pill, the edit-mode minus).
- fg tints the fills it sits on, so each fg candidate is checked against the surfaces that candidate produces (as tertiary text and as a label under a control's sheen on its own fill or clear glass). A destructive label must read on its red at the top of the sheen. Glass labels are checked at the top of the sheen on every backdrop, where they are weakest.
- Tokens: the tertiary alpha is the faintest that reads, found by bisection that matches a scan from the faintest up; the separator is fg at 10%. A dim secondary is lifted toward fg until it reads. The step pill is accent-tinted in every theme. The resting segment pill is one shade off the bar in fg's own hue, never the accent. The slider knob is white, with an fg3 ring where white cannot clear 3:1. Bars are clearer than sheets, tinted the theme's own color, at most 65% opaque in the Liquid Glass theme. Under a bar only the page and cards are checked; brighter blocks are left to the labels' halo, a judgment made on the phone.
- Controls: a disabled primary goes neutral so it never reads as live. `danger` is a neutral pill with a red label, for a Delete that asks first. In a dark non-glass theme the bar steps a shade above the cards it floats over.
- Omarchy themes: some roles are spelled two ways (background or bg), so the first key present wins. Omarchy resolves a missing `lighter_background` or `dark_foreground` to the background or foreground, so an elevated color equal to bg is treated as missing and replaced by a step toward fg. The theme's readable `text_accent` is preferred when it exists, since accent is also used as text. With no red key the phone's danger red is used, lifted until it reads. A theme whose own colors already read (Tokyo Night) passes through unchanged. Lift hues are picked from the theme in order, skipping hues too close to the accent, background or an already taken hue, relaxing the threshold until four are found, since some themes are monochrome; lines are labeled by name too.
- Surface luminances are computed once, because a luminance costs a few hundred nanoseconds and this runs on the first frame. The desktop's binary search relies on its predicate being monotonic.

## Consequences

A new color token or surface needs a contrast check in `PaletteContrastTest` and, for the desktop, in its palette tests.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Theme.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/PaletteContrastTest.kt`
- `desktop/src/Roles.qml`
- `desktop/src/palette.cpp`
- `desktop/src/palette.h`
- `desktop/tests/gzclp-desk_tests.cpp`
