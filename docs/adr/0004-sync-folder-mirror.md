# 4. The sync folder is an append-only mirror that never loses a log

Status: Accepted

## Context

The phone mirrors its log into a folder that Syncthing shares with a computer. A failed restore, a newer app setting a log aside, another device appending, or a folder that is briefly unreachable must never cost the user their training history.

## Decision

- Restored text is written exactly as read, so the folder's log stays a prefix of the phone's and syncing appends instead of stopping.
- A replaced log is saved aside under a name made from when it was replaced, with a suffix on a clash, so two restores in the same second never overwrite an earlier saved log.
- A folder picked to restore from becomes the sync folder only once its log has loaded, so Restore can be tried again with another folder.
- Sync detects a foreign append because the folder log's length no longer matches what this phone last wrote, and then refuses to overwrite. When the folder's log has lines this phone lacks, syncing stops, so Settings offers both-ways sync whether it was started or not.
- An empty phone log (a failed restore, or a log set aside as unreadable by a newer app) never empties the folder's log. A folder that comes back after a failed sync holding lines this phone never wrote is not treated as a rewrite.
- Restore accepts the endings a hand-edited or half-synced log can have: no final newline, blank lines, an unparseable line.
- The desktop app debounces reloads (250 ms) because Syncthing writes a temp file and renames it over the log, which fires a burst of events. It re-arms its watch on the file and on the nearest existing folder after every reload, because a rename drops the file from the watch and the Syncthing folder may not exist yet.

## Consequences

The mirror can only grow from the phone's side. Recovery from divergence is a deliberate user action, never an automatic overwrite.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/AppModel.kt`
- `app/src/main/java/dev/gzclp/tracker/log/Store.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Settings.kt`
- `app/src/test/java/dev/gzclp/tracker/sync/MirrorTest.kt`
- `desktop/src/backend.cpp`
- `desktop/tests/gzclp-desk_tests.cpp`
