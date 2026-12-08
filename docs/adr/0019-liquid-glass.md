# 19. Liquid Glass: panes over a glowing wallpaper, never glass on glass

Status: Accepted

## Context

Liquid Glass is a look (on the phone and on the desktop) where bars and controls are translucent panes over a soft wallpaper and the content that scrolls under them. It must stay legible and cheap to draw.

## Decision

- The wallpaper is three soft glows of the accent and its warmer and cooler neighbors on the hue wheel, saturated at the peak strength the look was tuned with, at fixed places (high left, midway right, low left). It is drawn once behind the page, and each pane paints its own patch, so it is not recorded into the backdrop. The desktop reproduces the phone's wallpaper so panes match.
- The page is flat, so only the content over it is blurred. Blur runs at a quarter size and is scaled up: a blur this wide looks the same at a sixteenth of the cost. A lens records a rim's width more on every side so its edge gathers what lies just outside the pane. A GPU leaves stale texture (a band of colored noise) where an effect reads past its clip, so the lens is drawn into an offscreen frame of its whole size and clipped afterwards. A `RenderEffect` is built per frame because it captures its uniforms when made. Label halos are recorded with room so the glow is not cut at the edges.
- Controls: every filled control is a lit pane; primary and destructive are stained glass and the rest clear glass. On a glass sheet controls are solid, because glass on glass is not used; the start menu's pill is solid on its pane, its stain deepening into it on the way open. A card over a scrim is solid, because see-through would show the list under it.
- Layout: pages run up under a floating header, which is measured first so its height pads the pages from the first frame. The bottom bar floats over the page, which scrolls under it and the tab bar. One scroll edge runs from above the bar to the screen's edge, so the floating tab bar sits on the wallpaper rather than a second pane, and it replaces the hairline. The page fades out behind the lower half of the tab bar, because rows readable around the gesture handle pulled the eye. The start menu's scrim stops below the header, which dims itself.
- The desktop's contrast search tries the strongest glow first, then the clearest sheets that still read under it, and checks against the wallpaper at its plainest and brightest. A desktop pane's position binding depends only on its own geometry because the backdrop never moves, and each tab page keeps its top clear of the floating switch so content scrolls under the glass.

## Consequences

New chrome must say whether it is a pane, a stained control or solid, and must never put glass on glass.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Glass.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Lens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Pages.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/StartMenu.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Stretch.kt`
- `desktop/src/GlassPane.qml`
- `desktop/src/TabPage.qml`
- `desktop/src/Wallpaper.qml`
- `desktop/src/palette.cpp`
