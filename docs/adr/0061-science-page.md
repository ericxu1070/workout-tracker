# 61. Settings shows the science behind each rule, from one data file

Status: Accepted. Adds to the Flutter port on purpose (Eric, 2026-12-14); the Kotlin app is unchanged.

## Context

Eric asked for "the research papers for everything behind the app, each formula and each reason", so that Repsilon reads as a research-backed lifting app. `docs/formulas.md` already checks 21 formulas against published sources, but only for whoever reads the repo. The app had no page that tells a user why it does what it does, and no way to open a web link: no `url_launcher`, and no `ACTION_VIEW` on the Android side.

## Decision

- **Where.** Settings' root gains a row, "The science behind Repsilon", in a group of its own under Appearance. It opens a Settings page of that title (`SettingsPage.science`), so the page shares Settings' frame, back stack, fit sweep and stills.
- **What it holds.** A short note, then one group per area: Strength, Recovery and volume, Cardio, Stretching, Water and food, Body weight. Each row gives one rule in plain words and its source as a short citation in the accent color. A tap anywhere on the row opens the source in the browser.
- **One data file.** Every row lives in `scienceRules` (`flutter/lib/settings/science.dart`): its group, the rule, the citation, the link, and the sections of `docs/formulas.md` it stands for. `flutter/test/settings_ui/science_test.dart` fails when a row has no citation or no `https` link, when a row names a section the doc lacks, or when a section of the doc has no row. A new section in the doc therefore needs a row before the suite passes.
- **Rules with no source still get a row and a link.** Where no paper sets the number, the row says it is the app's own setting ("a nudge the app chose"), and links the nearest source that was read, which the doc's section names as context only. A row never claims more support than its section's verdict.
- **Links open through a new channel.** `dev.gzclp.tracker/links` (`flutter/lib/platform/links.dart`, `Links.kt`) takes one method, `open`, with an `https` URL, and starts an `ACTION_VIEW` intent. It answers false when no app can open the link or the platform has no channel (tests, desktop), so a tap there does nothing rather than throw. No new dependency.
- **Mismatches are not fixed here.** Where a source points to another value, the doc lists the proposed value for Eric, and the row states the rule as the app runs it.

## Consequences

- A change to a rule in the code needs its row and its section of `docs/formulas.md` changed too. Nothing checks the row's wording against the code, only that each section has a row.
- Links are PubMed, PMC, DOI or publisher pages; a page that moves breaks its row's tap until the link is updated.

## Code paths

- `flutter/lib/settings/science.dart` (`scienceRules`, `ScienceGroup`, `scienceNote`)
- `flutter/lib/settings_ui/science_rows.dart`, `flutter/lib/settings_ui/settings_screen.dart` (`SettingsPage.science`)
- `flutter/lib/platform/links.dart`, `flutter/android/app/src/main/kotlin/dev/gzclp/tracker/Links.kt`, `MainActivity.kt`
- `docs/formulas.md`
