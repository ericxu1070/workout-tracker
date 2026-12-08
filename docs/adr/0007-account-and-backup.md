# 7. The account is optional and never costs the user their session or log

Status: Accepted

## Context

A Supabase account backs up the log and shares a lift summary with friends (`supabase/README.md`). The app must work the same without it, and a server outage must not sign anyone out or lose data.

## Decision

- The Supabase URL, publishable key and Google web client id are committed in the build file: all three are public by design. Debug builds never use the real project; they reach the local stack at `10.0.2.2` with its publishable key.
- A token refresh refused outright (revoked, used, signed out elsewhere, account deleted) ends the session. A 429, a server error, or an answer the app cannot parse only waits; it is treated as the server's fault.
- Signing in clears everything saved about a previous account's backup, lifts and social state.
- With no Google account on the phone, sign-in falls back to the full Sign in with Google screen so one can be added.
- The session token lives in its own file, never in the log or the sync folder's copy.
- Backup upload: on `log_gap` (another phone changed the server copy) it restarts from the new head, a few times. On `log_conflict` the result is "diverged" with an unknown count, since knowing it would take another request. A full server still allows reads, so a restore is never blocked.
- Lift summaries: a row is the heaviest set, the sets with reps (a missed set is not done) and the best Epley estimate. The map of sent hashes is saved however the run ends, so rows already uploaded are not resent. A batch refused with 400 is retried row by row to find the refused row, whose hash is recorded so it is not resent until it changes, since every refused row leaves the server dead space to clear.
- Delete backup also removes the lifts friends see.
- The account page clears its notice when the page goes; hides "Keep this phone's log" when nothing was logged here (it would only delete the backup); and hides restore when the backup was deleted here.

## Consequences

Error handling is split by who is at fault: only an explicit refusal changes account state.

## Code paths

- `app/build.gradle.kts`
- `app/src/main/java/dev/gzclp/tracker/account/Account.kt`
- `app/src/main/java/dev/gzclp/tracker/account/AccountModel.kt`
- `app/src/main/java/dev/gzclp/tracker/account/Backup.kt`
- `app/src/main/java/dev/gzclp/tracker/account/GoogleSignIn.kt`
- `app/src/main/java/dev/gzclp/tracker/account/Lifts.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Account.kt`
- `app/src/test/java/dev/gzclp/tracker/account/AccountModelTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/LiftsTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/LocalStackTest.kt`
