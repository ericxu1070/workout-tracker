# 9. Challenges are counted in the challenge's own time zone

Status: Accepted

## Context

Friends run challenges (days lifted, strength gain) over a date range. Members live in different zones, the server's day is UTC, and daylight saving shifts midnight. The server decides every rule; the app shows what it says.

## Decision

- A challenge has one zone, the starter's. Its start date must be today or later in that zone, wherever the server's day is. Days lifted counts the days in that zone that have a lifts row: two sessions on one day are one day, and a minute either side of midnight are two days. The window is half-open: its first minute counts, the minute before it and the midnight ending the last day do not. A week across the end of daylight saving lasts 7 days and an hour.
- Zones: every zone id `start_challenge` accepts must read in `AT TIME ZONE` as the zone itself, which never takes an abbreviation. A fixed-offset phone zone is sent as an `Etc/GMT` id; a half-hour offset has none, so it is sent as is and the server refuses it with `bad_time_zone` rather than the client rounding it.
- Strength gain is the percent rise of the best `e1rm_lb` during the challenge over a baseline: the best of the 14 days before the start (the window opening at midnight 14 days before), else the last session before. A baseline with no session yet scores 0%, a weaker one scores negative, and with no baseline the score is absent rather than a division by zero. The server takes the lift from the starter's own backed-up rows, so a lift never backed up is refused.
- Joining closes at the midnight ending the start date; until then the challenge is running and invitees can join, and too few members calls it off. Leaving before then removes the member, and the starter leaving cancels it for everyone. Leaving afterward removes them from board and list but still counts as started toward their limits.
- Limits: 20 members, 10 challenges per user that have not ended, and 30 kept per starter in any state, because a challenge nobody joins is called off at midnight and frees its place among the 10, so a starter could otherwise hop zones and keep thousands. The limit of 10 holds under concurrent starts and joins. A join racing the starter's cancel ends cancelled with no one in it either way round.
- Removing a friend does not remove them from a joined challenge, but stops new invites; an unanswered invite is good only while both are friends. `delete_backup` drops a member's lifts and so their score; `delete_account` removes a member's rows and a starter's challenges for everyone.
- When the database is nearly full, new challenges are refused while everything else about existing ones goes on.
- The app: a lapsed invite the server no longer lists leaves the list but keeps its notice, and the row goes even if the re-read still has it. A joined challenge under way counts as news again; an upcoming one does not.

## Consequences

Every date the app shows for a challenge must be computed in the challenge's zone, not the phone's.

## Code paths

- `app/src/main/java/dev/gzclp/tracker/account/ChallengesModel.kt`
- `app/src/test/java/dev/gzclp/tracker/account/ChallengesLocalStackTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/ChallengesModelTest.kt`
- `app/src/test/java/dev/gzclp/tracker/account/ChallengesTest.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/ChallengesShots.kt`
- `app/src/test/java/dev/gzclp/tracker/ui/ChallengesUiTest.kt`
- `supabase/smoke.sh`
- `supabase/tests/challenges_full_test.sql`
- `supabase/tests/challenges_test.sql`
