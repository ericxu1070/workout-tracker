# 29. Onboarding resumes safely and never walks past a restore

Status: Accepted

## Context

First run asks for starting weights and a program, offers to restore a backup or a sync folder, and can be killed at any step.

## Decision

- A saved step name this version no longer has restarts setup rather than skipping it.
- Continue waits for the backup lookup, so a new phone cannot walk past the offer to restore.
- While a chosen folder's log is being read, the buttons are held, because a long read would race starting fresh. That flag is not saved, so a process killed mid-read comes back with every button free; after a failed read nothing stays held.
- A step's notice is cleared when the step goes, so it does not follow the user into Settings.
- The weigh-in step reads its saved weigh-in once as it opens, because the one it saves would recenter the scale under the slider while the step slides away.
- Settings and first-run setup share one definition of the handlers they both need, so they cannot drift.

## Consequences

Every onboarding step must be safe to resume after a kill.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/MainActivity.kt`
- `app/src/main/java/dev/gzclp/tracker/ui/Onboarding.kt`
- `app/src/testDebug/java/dev/gzclp/tracker/ui/OnboardingTest.kt`
