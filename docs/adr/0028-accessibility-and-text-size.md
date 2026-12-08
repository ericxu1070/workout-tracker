# 28. Screen readers hear one of everything, and large text never cuts a label

Status: Accepted

## Context

Users run TalkBack and large font sizes. Animated pages, duplicated labels and fixed-width rows easily produce two Back buttons, a reader landing on decoration, or a label cut off.

## Decision

- Selection is never color alone: the current tab's label is heavier as well as brighter.
- One Back: when the small bar holds the page's Back after the title scrolls under it, the page's own Back is hidden from TalkBack. On an exercise page TalkBack starts on the title before Back as the page grows in, then reads what the exercise is, the two ways to log it, then the numbers; the title hands over to the row's name as the page closes. A traversal index orders nodes only within one traversal group, so title and Back share a group.
- Decoration is silent: the celebration overlay has no semantics but a test tag, and the words reach the reader through an announcement. The start menu tells TalkBack a pane opened and can be dismissed. A day that already has an exercise is still its own item to a reader though it takes no tap.
- Large text: tab labels widen with their size, with a floor of 10 sp at 100%. Labels beside steppers may take two lines; a celebration's needs list is one annotated text so it wraps rather than being cut; rows that will show a 5RM reserve two lines so their height does not jump. No-break spaces keep a short date and "set 3" whole when text wraps.

## Consequences

Accessibility tests check reading order and that every reachable control says what it is.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/ui/Celebration.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Components.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Exercises.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Format.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Library.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Screens.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/LibraryTest.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/StartMenuTest.kt`
