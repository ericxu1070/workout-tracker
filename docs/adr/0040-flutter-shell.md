# 40. The Flutter shell keeps its tabs in place and lays the undo bar in the page

Status: Accepted. ADR 44 amends when the Exercises tab is built.

## Context

The Flutter app's tab bar (Home, Progress, Exercises, Account and a raised Track button, #246) first pushed Progress and Exercises as pages, left Account empty and gave Track nothing to do. The Kotlin undo bar floats over the page, so after logging water it covers Take photo and Choose photo, and after a weigh-in it covers Log weight. Eric asked for real tabs, an Account tab, a Track menu, and an undo bar that covers nothing (2026-12-13).

## Decision

- The tabs sit in one `Stack` in `main.dart`, each in `Offstage`, `TickerMode` and `ExcludeFocus`, keyed by tab. Switching pushes no route and moves nothing, so each tab keeps its scroll and state. A tab is built the first time it is chosen, not 400 ms after launch as Kotlin does (ADR 24): a hidden tab costs nothing until it is wanted, and no timer is left running in widget tests.
- Back is a `PopEntry` on the root route. When a sheet or another entry holds Back, the shell does nothing; otherwise Back closes the Track menu, then goes to Home, then leaves the app. A `PopScope`-style entry, not a binding observer, so Android's predictive back reaches it.
- A `Sheet` inside a tab is drawn through an `OverlayPortal` above the root route, which holds the tab bar, and below pushed pages, so a tab's sheet covers the bar and takes every tap over it (ADR 23). A sheet in a hidden tab draws nothing and lets Back go.
- The Track options are one list in `main.dart` (`_trackOptions`), so swapping one is a one-line change. A tap or a hold opens the bubbles; with a hold, the finger's moves and lift reach the menu through a `Listener` around the button.
- `UndoBar` takes its own height as it rises. Pages with bottom controls (Food, Body weight, Exercises, the workout) lay it in their column above those controls; the shell's bar, after a weigh-in from Home or Track, sits above the tab bar, and the shell measures it and adds its height to each tab's bottom padding and to the Track bubbles' lift, so a tab's last row and the bubbles stay clear of it. Elsewhere it floats above the screen's bottom inset, over scrolling content only. A swipe down or its close button dismisses it and keeps the change. Above 130% text its buttons go under the text, so the message is never cut.
- The Account tab compares with friends as one row per friend: the score and the lead sentence, opening the friend's page. `SocialModel.compare` reads each friend's lifts once a session, the first time the tab shows (at most 50 friends), and again only when the account refreshes as the app comes to the front. A row shows the name at once and a quiet placeholder until its read lands. There is no pull-to-refresh: the app has no such control yet.

## Consequences

- A page that adds bottom controls lays `undoBar()` in its own column and passes `undo: false` to `deleteLayers`.
- History, a lift's page and Strength still float the bar over their lists' ends while it shows; they have no bottom controls.
- A friend's lifts logged while the app stays in front show on the Account tab only after the app comes back to the front or the person signs in again.
