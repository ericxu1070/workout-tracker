# 44. The Gradle mirror init script runs after settings

Status: Accepted

## Context

`tools/gradle-mirror.init.gradle` (#268) puts Google's mirror of Maven Central first in every Gradle build of the Flutter job, including the Flutter SDK's own included build (`flutter_tools/gradle`), which declares no plugin repositories and so gets the plugin portal. To keep that portal, the script added `gradlePluginPortal()` when a build's plugin repositories were empty.

It ran in `beforeSettings`, before any settings file is read, so every build looked empty. `flutter/android` then searched the plugin portal second, ahead of Google. The portal answers the Android Gradle plugin's marker with a redirect to `repo.maven.apache.org`, which answers GitHub's runners with HTTP 429 now and then (#187, #268). After three tries Gradle disables that repository and stops the search, so Google is never asked, and the settings `plugins {}` block reports the error as `Plugin [id: 'com.android.application', ...] was not found` (#274).

## Decision

The script runs in `settingsEvaluated`. A build's own settings `plugins {}` block resolves from the repositories the build declared, in its order (Google first in `flutter/android`). The script then sees the real list: it adds the portal only to a build that declared none, and puts the mirror first everywhere, as before.

## Consequences

- No lookup for an artifact hosted on Google goes through the portal or Central first.
- Moving the hook back to `beforeSettings` brings #274 back. Its reproduction is in #274's PR: a local portal that answers 429 for `/com/android/` fails the build before this change and passes after it.
- The job still downloads the Android Gradle plugin from Google in every run: no cache a pull request into `kotlintodart` can read holds it.
