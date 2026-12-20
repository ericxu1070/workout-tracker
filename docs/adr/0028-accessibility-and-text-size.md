# 28. Screen readers hear one of everything, and large text never cuts a label

Status: Accepted

## Context

Users run TalkBack and large font sizes. Animated pages, duplicated labels and fixed-width rows easily produce two Back buttons, a reader landing on decoration, or a label cut off.

## Decision

- Flutter's `NumberField` and `SearchField` merge the label and the editable control into one focusable node. Flutter maps the label to Android's `hintText` on an `EditText`. The phone's `uiautomator dump` omits that hint and shows an empty `content-desc`. Give the same node the label as its semantics identifier so adb can use its `resource-id` even after typing. The field's text stays the user's input.
- TalkBack [skips hints on filled fields](https://github.com/google/talkback/blob/229212fdf5842191d0a93fc95d9ca1423b346866/talkback/src/main/java/com/google/android/accessibility/talkback/compositor/AccessibilityNodeFeedbackUtils.java#L519-L554) and [appends a distinct tooltip](https://github.com/google/talkback/blob/229212fdf5842191d0a93fc95d9ca1423b346866/talkback/src/main/java/com/google/android/accessibility/talkback/compositor/roledescription/TreeNodesDescription.java#L213-L229). Only filled Android fields get the name as a semantics tooltip. Empty fields keep their spoken hint and iOS keeps its label, each heard once.
- Selection is never color alone: the current tab's label is heavier as well as brighter.
- One Back: when the small bar holds the page's Back after the title scrolls under it, the page's own Back is hidden from TalkBack. On an exercise page TalkBack starts on the title before Back as the page grows in, then reads what the exercise is, the two ways to log it, then the numbers; the title hands over to the row's name as the page closes. A traversal index orders nodes only within one traversal group, so title and Back share a group.
- Decoration is silent: the celebration overlay has no semantics but a test tag, and the words reach the reader through an announcement. The start menu tells TalkBack a pane opened and can be dismissed. A day that already has an exercise is still its own item to a reader though it takes no tap.
- Large text: tab labels widen with their size, with a floor of 10 sp at 100%. Labels beside steppers may take two lines; a celebration's needs list is one annotated text so it wraps rather than being cut; rows that will show a 5RM reserve two lines so their height does not jump. No-break spaces keep a short date and "set 3" whole when text wraps.

## Consequences

Accessibility tests check reading order and that every reachable control says what it is.

## Code paths

- `flutter/lib/ui/components/fields.dart`, `flutter/test/ui/field_labels_test.dart`, `.claude/skills/verify-repsilon/scripts/repsilon.py`
- `app/src/main/java/dev/gzclp/tracker/ui/Celebration.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Format.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Library.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/LibraryTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StartMenuTest.kt`
