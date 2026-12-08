# Repsilon backend

Supabase holds five things for a signed-in user: a copy of their log, a profile with a friend code, a short summary of their lifts that accepted friends can read, the challenges they run with friends, and, once push is on, a token for each of their phones. Nothing here changes what the app does on its own.

The phone's log and its Syncthing mirror stay the source of truth. The Supabase copy is a backup, and on the Free plan Supabase keeps no backups of it. A paused or unreachable project stops backup and friends, never the app: the phone keeps logging and catches up when the project is back.

Everything is in this folder:

- `config.jsonc`: the local stack (`supabase init` output, with email sign-in off and Google on).
- `migrations/`: every table, rule and function. `20261128000000_accounts_backup_friends.sql` holds accounts, backup, friends and lifts; `20261130000000_challenges.sql` holds challenges; `20261204000000_push.sql` holds push tokens and the triggers that send pushes.
- `functions/push/`: the Edge Function that sends pushes through Firebase Cloud Messaging (see "Push").
- `tests/*.sql`: pgTAP tests, run by `supabase test db`. `tests/fixture.psql` is the shared cast of users.
- `smoke.sh`: the phone's requests sent over HTTP to the local stack, checking each answer. It also sends pairs of requests at the same moment, which a pgTAP test (one connection) cannot. Last, it serves the push function with `supabase functions serve` and sends a friend request through to `fake_fcm.py`, a stand-in for FCM run in a container on the stack's network.

## Run it locally

Needs Docker and the Supabase CLI (CI uses 3.4.0).

```sh
supabase start            # database, auth and the Data API on http://127.0.0.1:54321
supabase test db          # the pgTAP tests
supabase/smoke.sh         # the HTTP requests below, against the running stack (needs curl, jq, psql, python3, openssl, docker)
supabase db reset         # drop everything and apply the migration again
supabase status           # the local URL and keys
supabase stop
```

`smoke.sh` works only against the local stack: it makes its users in SQL and signs their tokens with the local stack's JWT secret. It is safe to run again, since it first removes the two users it makes.

From the Android emulator the host is `10.0.2.2`, so the debug build uses `http://10.0.2.2:54321` and the local publishable key from `supabase status`. Debug builds never point at the real project.

To try Google sign-in locally, put the client ids and secret in `supabase/.env` (git-ignored):

```sh
SUPABASE_AUTH_EXTERNAL_GOOGLE_CLIENT_ID=<web client id>,<release android id>,<debug android id>
SUPABASE_AUTH_EXTERNAL_GOOGLE_SECRET=<web client secret>
```

Without them the stack still starts; only Google sign-in fails.

## Who can do what

Every table has row level security on and nothing is allowed unless a policy says so. The signed-out role (`anon`) can read, write and call nothing. `tests/security_test.sql` checks the whole list of grants, so a table or function added later without its rules fails CI.

| Data | Owner | Accepted friend | Pending (either side) | Removed friend, stranger | Signed out |
|---|---|---|---|---|---|
| `profiles` (display name) | read, create once, rename | read | the addressee reads the requester's name; the requester reads nothing | nothing | nothing |
| `friend_codes` | read own code | nothing | nothing | nothing | nothing |
| `friendships` | read rows they are in; the addressee accepts; either side deletes | same | same | nothing | nothing |
| `log_lines` | read own; append | nothing | nothing | nothing | nothing |
| `lifts` | read, insert, update, delete own | read | nothing | nothing | nothing |
| `push_tokens` | read own tokens, insert (the token only), delete own | nothing | nothing | nothing | nothing |
| `request_friend(code)` | call | call | call | call | refused |
| `delete_backup()`, `delete_account()` | call (acts on the caller only) | | | | refused |
| `start_challenge`, `join_challenge`, `leave_challenge`, `my_challenges`, `challenge_board` | call; what each answers is under "Challenges" | call | call | call | refused |

No table a client can read holds an email address or anything from Google. For the app's privacy note: Supabase Auth itself stores the Google account's email address and name in `auth.users` (with its sign-in records), which no client can read.

An accepted friend reads your `lifts` rows and your display name, and nothing else: for each session, when it started and how long it lasted, and for each exercise in it the top set, the number of sets and the estimated 1RM. Never food, water, body weight, RPE, rest times or anything else from the log. Sharing goes both ways: once a request is accepted, each of the two reads the other's lifts.

Before a user accepts a request, the app shows this one sentence with the requester's name:

> Ben will see when you train and for how long, and for each exercise your best set, how many sets you did and your estimated 1RM, but never your food, water or body weight.

Before a user sends a request, the app shows the same sentence without a name ("The person with this code will see ..."): the server gives the sender no name for a code until that person accepts, so the app has none to show. The exercises named in the sentence include the names the user gave their own exercises: friends read `lifts.name` as typed.

Friends cannot read the columns Postgres keeps on every row either: `xmin` (the transaction that wrote the row) and `ctid` (where it sits in the table) tell anyone who compares them with rows of their own when each row was written, and in what order, in every table. Reading them takes `select` on the whole table, so every `select` here is granted on named columns only, and `select=xmin` answers 403.

### profiles

`user_id` (defaults to the caller), `display_name` (1 to 40 characters, no leading or trailing spaces, no control characters).

- Create: `POST /rest/v1/profiles {"display_name":"Ada"}`. A friend code is made at the same time.
- Rename: `PATCH /rest/v1/profiles?user_id=eq.<me> {"display_name":"..."}`. Only the name can change.
- No delete: the profile goes with the account.

### friend_codes

`user_id`, `code`: 8 characters from `0123456789ABCDEFGHJKMNPQRSTVWXYZ` (Crockford base 32), made from random bytes. Each user reads only their own: `GET /rest/v1/friend_codes?select=code`. There is no way to list codes or look one up except `request_friend`.

### friendships

`requester`, `addressee`, `status` (`pending` or `accepted`). At most one row per pair, in either direction.

- No one inserts rows directly. A request is made only through `request_friend`.
- Accept: the addressee sends `PATCH /rest/v1/friendships?requester=eq.<them>&addressee=eq.<me> {"status":"accepted"}`.
- Decline, cancel or remove: either side sends `DELETE /rest/v1/friendships?requester=eq.<a>&addressee=eq.<b>`. Sharing stops at once.

### request_friend(friend_code text) returns text

`POST /rest/v1/rpc/request_friend {"friend_code":"7K3M-9QAZ"}`. Case, spaces and dashes are ignored, and `O`, `I`, `L` are read as `0`, `1`, `1`. It answers one word:

| Answer | Meaning |
|---|---|
| `requested` | A pending request now exists (or already did). |
| `friends` | Already friends, or they had asked you, so this accepts their request. |
| `not_found` | No such code. Counts toward the limit below. |
| `own_code` | That is your own code. |
| `too_many_pending` | You have 20 requests no one has answered. |
| `rate_limited` | 10 codes not found in the last hour. Try later. |

It raises `not signed in` with no user in the token, and `no profile` when the caller has not made one. If two people send each other a request in the same instant, one of the two calls fails with HTTP 409 (`23505`); send it again and it answers `friends`. A wrong code reveals nothing: the answer is the same `not_found` whether or not the code ever existed. It answers POST only: a GET runs read-only, could not record a miss, and is refused (405).

What guessing costs. There are 32^8 = 2^40 codes, about 1.1 x 10^12, so with N users a guess finds one of them with chance N / 2^40. At 10 misses an hour one account gets 240 guesses a day: with 200 users that is 1 chance in 23 million a day of finding anyone, and 1 in 4.6 billion of finding one chosen person. The limit is per account, not per person: the count goes with the account, so deleting it and signing in again starts a new one. Supabase Auth then is the limit, at 30 to 150 sign-ins per five minutes from one address by its defaults (which of its two limits a Google ID token falls under was not tested). At the higher figure someone working at it gets 432,000 guesses a day, 1 chance in 12,700 a day of finding anyone among 200 users. A hit earns a pending request and nothing else: the person found sees a name the guesser chose and must accept before anything is shared. What protects a user is the size of the code space and that accept; the limit only keeps guessing slow. A code cannot be changed, so a user whose code was posted in public can be sent requests until they delete the account.

### log_lines

`user_id` (defaults to the caller), `seq` (from 1), `line` (the log line's exact text). Key: (`user_id`, `seq`).

- A line is at most 16,384 bytes and must be a JSON object whose own `"seq"` equals the row's `seq`.
- A user holds at most 100,000 lines and 20,000,000 bytes of line text.
- No one can edit, delete or overwrite a single line, not even its owner. The only ways to remove lines are `delete_backup()` and `delete_account()`, which remove all of them.
- An upload that would leave a hole in `seq` is refused, so the server copy is always lines 1 to N of one log.

Errors (HTTP 400, the word is in `message`):

| `message` | Meaning |
|---|---|
| `log_conflict` | A line in the batch has the same `seq` as a stored line but different text. The batch is refused whole. |
| `log_gap` | After the batch, some `seq` from 1 up would be missing. |
| `log_full` | The batch would pass 100,000 lines or 20,000,000 bytes. |
| `server_full` | The whole database is nearly full, for every user. Also sent for `lifts` inserts and updates, and for `start_challenge`. Nothing is wrong with this phone's data: keep it, stop asking for a few hours, and do not tell the user their own backup is full. See "When the database is full". |

Resending a line already stored with the same text is not an error; it is skipped. So a batch that failed halfway can be sent again as it is.

### lifts

One row per session and exercise that has a set with reps. Key: (`user_id`, `session_id`, `exercise`). At most 10,000 rows per user (`lifts_full` past that). The owner writes them; the owner and accepted friends read them.

Two screens read these rows: the friends' feed (each friend's recent sessions, newest first) and the comparison chart (the exercises two friends both do, over time, and who is ahead by how much, which the phone works out). It is one table, not a sessions table and a lifts table, because both screens read the same rows: a session's start and length repeat on each of its rows, about 12 bytes a row, and in return there is one upload, one row limit and one set of rules to keep right.

The server holds each value to what a lift can be and refuses the rest (HTTP 400): `session_id`, `exercise` and `name` are 1 to 64 characters with no control characters, `started_at` is from 2000-01-01 00:00 UTC to one day past the server's clock (never the future: the feed is newest first, and a start in 2099 would stay on top of it), `duration_sec` is from 0 to 604,800 (a week), `top_weight_lb` and `e1rm_lb` are from -10,000 to 10,000, `top_reps` and `set_count` are from 1 to 10,000. One refused row refuses its whole request, so leave out a session that cannot pass, such as one left running for over a week or one dated more than a day ahead by a wrong clock, until a `session_edit` corrects it.

Each column comes from the app, for each `(session, sets)` in `ExerciseLog.sessions` from `AppState.exerciseLogs()` (`log/Stats.kt`):

| Column | App value |
|---|---|
| `session_id` | `SessionRecord.id` |
| `exercise` | `ExerciseLog.id` |
| `name` | `AppState.name(id)` |
| `started_at` | `SessionRecord.startedAt`, sent with its offset (`2026-11-02T18:42:05-08:00`). It comes back as the same instant with whatever offset the database uses (UTC on Supabase, `2026-11-03T02:42:05+00:00`): parse the offset, never assume one |
| `duration_sec` | `SessionRecord.durationSec` |
| `top_weight_lb`, `top_reps` | `SessionBest.topWeight`, `SessionBest.topReps` |
| `set_count` | `sets.filter { it.actualReps > 0 }.sumOf { it.sets ?: 1 }`: every set done, counting a top-sets line as its `sets` |
| `e1rm_lb` | `SessionBest.e1rm` |

`SessionBest` is `best(session.startedAt, sets)` in `log/Stats.kt`; skip the session when it returns null. Use `best()` for every exercise, bodyweight moves included (their logged weight as is). Never use `calisthenicsBests()` (`log/Load.kt`): it folds the user's body weight into the load, and body weight stays private.

`e1rm_lb` is the best estimated 1RM over all the session's sets, so it can come from a different set than `top_weight_lb` x `top_reps`. The app shows them as two separate figures, never as one set.

Upload with an upsert, so a corrected session replaces its rows (201 when rows are new, 200 when one is replaced):

```
POST /rest/v1/lifts
Prefer: resolution=merge-duplicates,return=minimal
[{"session_id":"s1794191725","exercise":"squat","name":"Squat","started_at":"2026-11-02T18:42:05-08:00","duration_sec":3300,"top_weight_lb":215,"top_reps":3,"set_count":5,"e1rm_lb":237}]
```

Delete a deleted session's rows with `DELETE /rest/v1/lifts?session_id=eq.<id>`, and an exercise taken out of a session with `DELETE /rest/v1/lifts?session_id=eq.<id>&exercise=eq.<exercise>`.

Every read is ordered and paged: the Data API returns at most 1,000 rows a request, and a friend can have 10,000. End `order` with the key columns, so each row has one place and an offset never skips or repeats one. Without `order` the rows come in table order, and the first page is not the newest.

The feed, a few friends at a time, newest first. Always send the `started_at=gte.` window: Postgres reads only those friends' rows inside it from the index `lifts_by_time` (`user_id`, `started_at`) and sorts them, so a page costs the window, not the friends' whole history (checked with `explain analyze` on Postgres 16: 1,860 rows read for three friends with 10,000 rows each).

```
GET /rest/v1/lifts?user_id=in.(<friend>,<friend>)&started_at=gte.<30 days ago>&order=started_at.desc,user_id,session_id,exercise&limit=200
GET /rest/v1/lifts?user_id=in.(<friend>,<friend>)&started_at=gte.<30 days ago>&order=started_at.desc,user_id,session_id,exercise&limit=200&offset=200   # the next page, as the user scrolls
```

Group the rows by (`user_id`, `session_id`): one card per session, showing its start, its length, and each exercise's top set, sets and estimated 1RM. A friend who uploads while the user scrolls shifts the offsets by a row or two, so skip a row whose key is already on screen.

The comparison chart, one friend at a time, oldest first. Postgres reads that friend's rows through `lifts_by_time` and sorts them, so a page costs at most the 10,000 rows one user can hold (checked with `explain analyze` on Postgres 16):

```
GET /rest/v1/lifts?user_id=eq.<friend>&select=exercise,name,started_at,top_weight_lb,top_reps,e1rm_lb&order=started_at,session_id,exercise&limit=1000
GET /rest/v1/lifts?user_id=eq.<friend>&select=exercise,name,started_at,top_weight_lb,top_reps,e1rm_lb&order=started_at,session_id,exercise&limit=1000&offset=1000   # until a page is short
```

The phone takes its own side from its own log, not from the server, pairs exercises by `exercise` id, and compares each pair's `e1rm_lb` over time.

#### A friend's rows are not yours

Everything in a friend's `lifts` rows and in any `display_name` was typed into, or sent by, someone else's phone, and a person can send any request with their own token. The server checks the shapes above and nothing else: a friend can claim a 9,000 lb squat, name an exercise after you, or send 10,000 rows. So:

- Show these values as plain text. Use a friend's `exercise` only to pair it with one of yours that has the same id on the chart; never use it or `name` for anything else in this phone's own state, and never write a friend's row into the log.
- Parse every value defensively and skip a row that does not parse; one bad row must not empty the feed or the chart.
- A display name can hold look-alike letters and invisible characters (only control characters and outer spaces are refused), so two people can show the same name. A request shows a name its sender chose: do not treat it as proof of who is asking.

#### When to upload lifts

Upload a session's rows when the session ends. Upload them again when the session changes (a set added or cleared, a swap, a `session_edit` of its start or length), and delete them when the session is deleted. Corrections and deletions of older sessions can go at any time. With no network, keep them for the next sync; the upsert makes a repeat harmless.

### Challenges

A group of friends competes for 1, 2 or 4 weeks on one of two scores:

- Days lifted (`days`): one point for each day with at least one `lifts` row, so a workout or a quick log. Two sessions on one day count once.
- Strength gain (`strength`): the starter picks one lift. A member's score is how much, in percent, their best estimated 1RM on it during the challenge rose over their baseline.

The starter invites any of their accepted friends; with the starter, a challenge has 2 to 20 members, and a 1v1 is a group of two. Everyone who joins reads the same board. The app reads `my_challenges` on launch and on resume, and marks the Social tab when there is something new; with push on, members also hear of invites, joins and the end (see "Push").

Both tables, `private.challenges` and `private.challenge_members`, are readable and writable by no client. Every request is one of five functions, which run as the database owner and check the caller themselves. The board has to work that way: members need not be each other's friends, so it reads `lifts` that no policy lets the caller read, and answers only each member's name and score. The other requests are functions too, so each rule is written once, next to the word it answers.

`private.challenges`, one row per challenge:

| Column | |
|---|---|
| `id` | uuid, made by the database. |
| `starter` | The starter's user id. Deleting their account deletes the challenge. |
| `kind` | `days` or `strength`. |
| `exercise`, `name` | Strength gain's lift: `exercise` as sent, which must be one the starter has a `lifts` row of, and `name` copied from the latest such row, so the lift everyone consents to is the lift they are scored on. Null for days lifted. 1 to 64 characters, no control characters. |
| `starts_on`, `weeks`, `time_zone` | The start date, 1, 2 or 4, and the starter's IANA zone. |
| `starts_at`, `joins_close`, `ends_at` | Made by the database from the three above: midnight starting the start date, midnight ending it, and midnight ending the last day, in `time_zone`. |

`private.challenge_members`, one row per person asked, keyed by `challenge_id` and `user_id`. `status` is `invited`, `joined` (the starter's row from the start) or `left`: a member who leaves after joining closes, kept and shown to no one (see "Leaving").

| | Joined member (the starter too) | Invitee, while a friend of the starter | Member who left, stranger, invitee no longer the starter's friend | Signed out |
|---|---|---|---|---|
| The challenge: the starter's name, the kind, the lift, the dates, the zone, how many have joined | read | read, until joining closes | nothing | nothing |
| Each joined member's name, score and place | read | nothing | nothing | nothing |
| Another member's `lifts` | as before: only an accepted friend's | same | same | nothing |

#### Dates

The starter picks a start date, from today to 30 days ahead, and a length. All of it is counted in the starter's time zone, for every member: a day starts at midnight there, wherever the member is. The app says so in small text when a member's own zone differs. The zone is an IANA id (`America/Los_Angeles`) that the database knows and reads as that zone; it is checked when the challenge is made, so a bad zone can never make the board fail. `CET`, `EET`, `MET` and `WET` are refused: Postgres reads them as abbreviations with a fixed offset, an hour off in summer. So are `EST`, `HST`, `MST` and `UCT`, which it would read right: every name that is also an abbreviation is refused, but `UTC` and `GMT`, which are kept, as emulators send them.

- It runs from midnight starting the start date (`starts_at`) to midnight ending its last day (`ends_at`), 7, 14 or 28 days later. Daylight saving time moves neither: both are local midnights.
- Joining closes at midnight ending the start date (`joins_close`), not at its start, so a challenge that starts today can still be joined today. Sessions earlier on the start date count all the same.
- Invites not answered when joining closes lapse: they are no longer listed and cannot be joined.
- When joining closes with fewer than 2 members in, the starter included, the challenge is called off.
- No state is kept up to date on a schedule. Each state is worked out from these times whenever the challenge is read. The one scheduled job, `private.push_ended`, only tells members a challenge has ended (see "Push").

| `state` | Meaning |
|---|---|
| `invited` | The caller is invited and joining is open. |
| `upcoming` | The caller is in, and it has not started. |
| `running` | Started and not ended. On its start date, with fewer than 2 in, it is still called off at midnight unless someone joins. |
| `ended` | Over: the board is final. |
| `called_off` | Joining closed with fewer than 2 in (see also `delete_account` below). |

#### Leaving

`leave_challenge` does one of four things, by who calls it and when:

- An invitee declines: the invite is deleted.
- A member leaves before joining closes: their row is deleted.
- The starter leaves before joining closes: that cancels the challenge, which is deleted for everyone.
- A member, the starter included, leaves after joining closes: they drop off the board and off their own list. Their row is kept as `left`, shown to no one, so the challenge still counts them among those who were in when it started: the last member left in keeps the board, and it is not called off.

Removing a friend changes nothing for a member who has joined: they stay on the board. It stops new invites, and an invite not answered yet is good only while the invitee and the starter are friends: until they are again, it is not listed and cannot be joined, and it lapses when joining closes as any invite does.

#### Scores

The board answers, for each joined member, their display name, score and place, and whether the row is the caller's. Nothing else: no user id and no lift.

- Days lifted: the number of dates, in the challenge's zone, on which the member has a `lifts` row with `started_at` from `starts_at` up to, not including, `ends_at`. A session at 23:59 and one at 00:01 are two days.
- Strength gain: `(best - baseline) / baseline x 100`, rounded to one decimal, from the member's `lifts` rows whose `exercise` is the challenge's:
  - The baseline is the best `e1rm_lb` from midnight 14 days before the start up to the start, the same two weeks each point of the lift charts looks back over. Without one, it is the `e1rm_lb` of the last session of that lift before the start.
  - The best is the best `e1rm_lb` during the challenge. A member with a baseline and no session yet scores 0.0. One whose sessions so far are all below the baseline scores below 0, and is placed under 0.0.
  - No baseline: a member who never did the lift before the start, or whose baseline is 0 or less, has a null `score` and `place`. The app shows "No baseline" and does not rank them.
- Places: highest score first. Ties share a place and the next place skips one for each (1, 1, 3).
- Scores come from members' `lifts` rows, so a member can claim anything a `lifts` row can hold (see "A friend's rows are not yours"). A session uploaded or corrected after the end changes the final board.

The lift is paired by `exercise` id, as on the comparison chart. A library exercise has the same id on every phone. A custom one has the id made from its name (`newId` in `log/Commands.kt`: Cable Crunch is `cable_crunch`, with `_2` added when that id is taken), so two phones share it when both named the exercise alike. A member whose phone gave the lift another id shows "No baseline".

#### Consent

Before a user starts or joins a challenge, the app shows what members see:

> Everyone in the challenge sees your name and, as it goes, the days you lift.

> Everyone in the challenge sees your name and whether you have logged this lift. They also see how much your estimated 1RM rises.

Members who are your accepted friends already read your lifts, and nothing about that changes. Members who are not read only your name and your score, but the board is live: one who reads it each day learns which days you lifted, or on which days your best on the lift rose. Before the start, a score of 0.0 against "No baseline" tells them whether you have done the lift before. The sentences say so.

#### Requests

Each is `POST /rest/v1/rpc/<function>` with the user's token. A refusal is HTTP 400 with one word in `message`; signed out, each answers 401. `my_challenges` and `challenge_board` only read, so `GET` works for them too.

**start_challenge** returns the new challenge's id, as a JSON string. The caller is its first member.

```
POST /rest/v1/rpc/start_challenge
{"kind":"strength","exercise":"squat","starts_on":"2026-12-01","weeks":2,"time_zone":"America/Los_Angeles","invite":["<friend id>","<friend id>"]}
```

`kind` is `days` or `strength`. For `days` leave out `exercise`; for `strength` send it, as one of the starter's own `lifts.exercise` ids. The name is not sent: the database copies it from the starter's latest `lifts` row with that `exercise`. `weeks` is 1, 2 or 4. `invite` holds accepted friends' user ids; a repeat and the caller's own id are dropped. A wrong `kind` or `weeks`, strength gain without a lift, or days lifted with one is refused by the table's checks (code `23514`).

| `message` | Meaning |
|---|---|
| `bad_time_zone` | Not a zone id this database knows; a POSIX one (`UTC+3`, which Postgres reads as three hours behind UTC and a phone as three ahead, or `posix/...`); or one Postgres also knows as an abbreviation (`CET`, `EET`, `MET` and `WET`, which it reads an hour off in summer, and `EST`, `HST`, `MST` and `UCT`), though `UTC` and `GMT` are taken. Send `ZoneId.systemDefault().id`. |
| `bad_start_date` | Before today or more than 30 days ahead, in that zone. |
| `no_invites` | No one invited but the caller. |
| `too_many_members` | More than 19 invited. |
| `not_a_friend` | Someone invited is not an accepted friend of the caller. |
| `unknown_lift` | Strength gain with an `exercise` the caller has no `lifts` row of: none logged, or not backed up yet. |
| `too_many_challenges` | The caller is already in 10 that have not ended. |
| `too_many_started` | The caller keeps 30 challenges they started; each goes 30 days after it ends. |
| `server_full` | The database is nearly full. See "When the database is full". |
| `no profile`, `not signed in` | As for `request_friend`. |

**join_challenge** `{"challenge":"<id>"}` answers 204. Joining again does nothing.

| `message` | Meaning |
|---|---|
| `not_invited` | No invite: never sent, declined, the challenge was cancelled, or the caller and the starter are no longer friends. |
| `joining_closed` | Past midnight ending the start date. |
| `too_many_challenges` | The caller is already in 10 that have not ended. |

**leave_challenge** `{"challenge":"<id>"}` answers 204 and refuses nothing: leaving one the caller is not in does nothing.

**my_challenges** `{}` answers one row for each challenge the caller has joined, and for each invite until joining closes while the caller and the starter are friends, newest start first. An ended or called-off challenge is listed until 30 days after its end.

| Column | |
|---|---|
| `id` | |
| `starter_name` | The starter's display name. |
| `started_by_me` | Whether the caller started it: before joining closes, the starter's leave is a cancel. |
| `kind`, `exercise`, `name` | As sent to `start_challenge`, with `name` from the starter's `lifts`. |
| `starts_on`, `weeks`, `time_zone` | As sent to `start_challenge`. |
| `starts_at`, `joins_close`, `ends_at` | Midnight starting the start date, midnight ending it, and midnight ending the last day, in `time_zone`, as instants. |
| `members` | How many have joined, the starter included: not invitees and not those who left. |
| `state` | See the table under "Dates". |

**challenge_board** `{"challenge":"<id>"}` answers rows of `display_name`, `score`, `place` and `me`, best first, then those without a place by name. It answers `[]` to anyone but a joined member: an invitee, a member who left and a stranger read nothing.

Parse all of it as another phone's input (see "A friend's rows are not yours"): `starter_name`, `display_name` and `name` were typed on someone else's phone, and one row that does not parse must not empty the list or the board.

#### Limits and room

- 20 members a challenge, the starter included. Invites are sent only when a challenge is made.
- 10 challenges per user that have not ended, counting both those they started and those they joined: upcoming, or running and not called off. Starting and joining both check it, and a user's starts and joins take turns on a lock, so two sent at once cannot both pass (`smoke.sh` sends both pairs).
- When a user starts a challenge, the challenges they started that ended more than 30 days ago are deleted. They are no longer listed by then.
- 30 challenges kept per starter, of every state: a start past that is refused with `too_many_started`, counted under the same lock. The limit of 10 alone would not hold storage down: a challenge no one joins is called off at midnight ending its start day, which frees its place, and some zone reaches midnight about every hour, so a starter could make about 240 a day.
- `server_full` refuses new challenges as it refuses new lifts. Joining, leaving and reading go on.

Measured on Postgres 17 by loading 1,000 full challenges (20 members each) into empty tables: 3.1 MB, about 3 KB a challenge (250 bytes for the challenge and 138 for each member, with their indexes). With the longest text the checks allow (64 four-byte characters for the lift and its name) it is 3.5 MB, about 3.5 KB a challenge. A starter keeps at most 30, so about 105 KB, against the 54 MB of their log and lifts.

#### Deleting

- `delete_account()`: their memberships go, and every challenge they started is deleted for every member. A member's row goes with their account even after joining closes, so a challenge two people started reads as called off when one of them deletes their account; leaving instead keeps the row, and the board.
- `delete_backup()`: their `lifts` rows go, so their score drops to what is left (no days, no baseline) until the phone uploads its sessions again.

### private.log_usage and private.code_misses

Kept by the server, readable by no client. `log_usage` holds each user's line count and bytes of line text, so the limits are checked without counting every row. `code_misses` holds the time of each `request_friend` code that was not found, for the hourly limit; misses older than an hour are dropped.

### delete_backup() and delete_account()

- `POST /rest/v1/rpc/delete_backup`: removes the caller's log lines and lifts. The profile, friend code, friendships and challenges stay; their challenge scores drop to what is left. Use it to replace the server copy with this phone's log. Afterwards upload the log from line 1 and every session's `lifts` rows again: friends see nothing of this user until the lifts are back. If another phone on the account is uploading at that moment, its batch is refused with `log_gap` or removed with the rest; the server never keeps the later lines of one log on top of nothing.
- `POST /rest/v1/rpc/delete_account`: removes the caller's sign-in and everything they own, in every table, including friendships on both sides, their challenge memberships and every challenge they started. An access token issued before stays valid until it expires (Supabase's default is one hour) but can no longer read or write anything.

## Push

With push on, a phone hears of its user's friend requests and challenges while the app is closed. It is off until the steps in "Turn push on" are done: until then the triggers below send nothing and the app makes no token.

How a push travels: a write fires a trigger, which hands a small job to `private.push`. That function drops recipients with no token, reads the function's address and shared secret from the vault (`push_url`, `push_secret`; without both it does nothing), and queues one HTTP request with pg_net. pg_net sends it after the transaction commits, from a background worker, so a slow, failing or refused push never delays or fails the write that caused it (`push_test.sql` checks a write still goes through when pg_net refuses the request). The Edge Function `push` checks the secret, reads the recipients' tokens with the service role, gets an access token from the Firebase service account's key, sends each push through FCM's HTTP v1 API, and deletes the tokens FCM answers as gone (`UNREGISTERED`, `SENDER_ID_MISMATCH`, or 404).

| Event | Where it fires | Who hears it | What the push holds |
|---|---|---|---|
| A friend request arrives | insert into `friendships` (`request_friend`) | the addressee | `friend_request`, the requester's id and display name |
| A request is accepted | `friendships` set to accepted, by PATCH or by `request_friend` answering the other side's request | the requester | `friend_accepted`, the addressee's id and display name |
| A friend starts a challenge and invites you | insert into `private.challenge_members` (`start_challenge`) | each invitee | `challenge_invite`, the challenge id, the starter's display name |
| Someone joins a challenge you are in | `private.challenge_members` from invited to joined (`join_challenge`) | every other joined member | `challenge_joined`, the challenge id, the joiner's display name, whether the recipient started it |
| A challenge you are in ends | `private.push_ended`, run by pg_cron at five past every hour | each joined member | `challenge_ended`, the challenge id, the starter's display name, whether the recipient started it, their place and how many were on the board |

Each push also holds `to`, the recipient's user id, and the phone drops one whose `to` is not the user signed in there. A push holds nothing the recipient cannot already read under "Who can do what": never an email, a friend code, a lift or a score. The joiner's user id is left out, as the board leaves it out. A display name is someone else's text: the function drops control and format characters and keeps 40 at most, and the phone shows it isolated, so it can change neither the length nor the order of the sentence around it.

Left out, as each would fire many times a day or tell nothing new: a friend's new lifts, a change of place on a board, a member leaving, a declined or cancelled request, and a challenge called off. `push_ended` marks a challenge that ended more than a day before it ran (before push was on, or while the project was paused) and tells no one.

Repeating an action cannot ring someone's phone without end (sending a request, cancelling it and sending it again; starting a challenge, calling it off and starting it again). Each push but `challenge_ended` has a sender, the account whose action caused it, and `private.push` drops it when that sender has already alerted that recipient 3 times in the last hour. `private.push_sent` (RLS on, no grants) keeps who alerted whom and when, and `push_ended` deletes rows an hour old. On the phone, a push that replaces a notification with the same tag does not sound again.

`push_tokens`: `token` (an FCM registration token: 1 to 4096 of `A-Z a-z 0-9 _ : -`), `user_id` (always the caller), `created_at`. The phone stores its token with `POST /rest/v1/push_tokens {"token":"..."}` and deletes it with `DELETE /rest/v1/push_tokens?token=eq.<token>` on sign-out. A phone holds one token, so storing a token deletes any row with the same token first, whoever holds it (another account signed in on that phone before, or this one again), and storing it twice succeeds. A user keeps their 10 newest tokens. `delete_account()` deletes them with the account.

`net.http_post` can be executed by `anon` and `authenticated`: Supabase's own grant when pg_net is created, which `postgres` cannot revoke. No client can reach it, as `net` is not a schema the Data API serves (`smoke.sh` checks that a request for it answers 406), and nothing a client can call runs it but `private.push`, through the triggers.

To try it locally, `smoke.sh` shows every step: it serves the function with `supabase functions serve --env-file <file> --no-verify-jwt`, sets `push_url` to `http://supabase_kong_repsilon:8000/functions/v1/push` (the database reaches Kong on the stack's network; a firewall on the host can block `host.docker.internal`), and points `FCM_URL` and the service account's `token_uri` at the fake.

## Back up

Send these with the user's access token and the publishable key.

1. Ask for the server's newest line: `GET /rest/v1/log_lines?select=seq,line&order=seq.desc&limit=1`.
2. If the server has a line `seq = H`, the phone's line `H` must exist and be the same text, byte for byte. If it is missing or different, the two logs have diverged: go to step 5.
3. Send the phone's lines `H+1` to its newest in batches of up to 1,000 rows, oldest first: `POST /rest/v1/log_lines` with `Prefer: return=minimal` and `[{"seq":4,"line":"..."}, ...]`. Leave `user_id` out.
4. On a network error, start again from step 1. On `log_gap`, start again from step 1. On `log_full`, stop and tell the user the backup is full. On `server_full`, stop quietly and try again in a few hours.
5. On divergence, or a `log_conflict` answer: stop and ask the user. Never merge two logs. Offer:
   - Use the backup: restore it to this phone (below), replacing this phone's log.
   - Use this phone: `delete_backup()`, then upload from line 1.
   - Do nothing for now.

## Restore

Read the lines in pages and write each `line` to the log file exactly as stored, in `seq` order:

```
GET /rest/v1/log_lines?select=seq,line&order=seq&limit=1000              # first page
GET /rest/v1/log_lines?select=seq,line&seq=gt.<last seq>&order=seq&limit=1000   # until a page is empty
```

The Data API returns at most 1,000 rows a request (`api.max_rows`), hence the pages.

## Google sign-in

The app signs in with Credential Manager and passes the Google ID token to Supabase (`signInWith(IDToken)`). Set up once:

1. Google Cloud console, Google Auth Platform: create the app (name, support email, Audience External, contact email). Add the scopes `openid`, `.../auth/userinfo.email` and `.../auth/userinfo.profile`. In Testing mode only up to 100 listed test users can sign in; with only these scopes their sign-in does not expire after 7 days.
2. Clients, create a **Web application** client. Its client id is the app's `serverClientId`, and its id and secret go into Supabase.
3. Create an **Android** client for `dev.gzclp.tracker` with the SHA-1 of the release key (kept in `~/.local/share/workout-tracker-release`):
   `keytool -list -v -keystore <release keystore> -alias <alias>`
4. Create an **Android** client for `dev.gzclp.tracker.debug` with the SHA-1 of the debug key on each machine that builds debug APKs:
   `keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore` (password `android`), or `./gradlew signingReport`.
5. Supabase dashboard, Authentication, Providers, Google: turn it on. Client IDs: the web client id first, then the Android ids, comma separated. Client Secret: the web client's secret. Leave "Skip nonce check" off.
6. In the app, request the ID token with a nonce: pass the SHA-256 of a random nonce to `GetGoogleIdOption` and the raw nonce to `signInWith(IDToken)`.

## The cloud project

1. Create a project on the Free plan at https://supabase.com/dashboard/new. Keep the database password out of the repo.
2. Link this folder to it and push the migration:
   ```sh
   supabase login
   supabase link --project-ref <project ref>
   supabase db push --remote --dry-run   # shows what will run
   supabase db push --remote
   ```
   `db push` targets the local stack unless given `--remote` (CLI 3.4.0), and sends only `migrations/`. Nothing in `config.jsonc` reaches the cloud project: that file is the local stack's.
3. Set these in the dashboard. No migration can, and a new project starts with the wrong value for the first:
   - Authentication, Sign In / Providers: turn **Email** off. It is on in every new project, and with it anyone can make accounts without Google. Turn Google on (step 5 above). Leave **Allow anonymous sign-ins** off, and Phone and every other provider off.
   - Authentication, Audit Logs: turn "Write audit logs to the database" off. It keeps a row for every sign-in event in `auth.audit_log_entries`, which takes room in the 500 MB. Whether `delete_account` removes a user's rows there was not tested.
   - Realtime, Settings: turn "Allow public access" off. The app does not use Realtime, and with it on anyone holding the publishable key can use the project's channels to pass messages.
   - Database, Extensions: `pg_graphql` stays off (it is off in the local stack, and `smoke.sh` checks that). It would open a second way into the same tables that no test here covers.
   - Storage: no buckets. None means no one can store a file.
4. The project URL and publishable key are in the dashboard's Connect dialog. Only the release build uses them. The publishable key is meant to ship in apps; the secret and service role keys never go in the repo or the APK.

## Turn push on

Only Eric can do these; each is one command or one click. Push the migration first (step 1): until then the release build's tokens would have nowhere to go.

1. Push the migration, as in "The cloud project": `supabase db push --remote --dry-run`, then `supabase db push --remote`.
2. https://console.firebase.google.com: **Create a Firebase project** (or add Firebase to the Google Cloud project that holds the sign-in clients). Google Analytics off.
3. In it, **Add app**, Android, **Android package name** `dev.gzclp.tracker`, **Register app**, and **Download google-services.json**. Do not commit the file.
4. Print the four values as the line `app/build.gradle.kts` wants, and put it in place of the first `firebase("", "", "", "")` (the one in `defaultConfig`; the debug one stays empty):
   `jq -r '"firebase(\"\(.project_info.project_id)\", \"\(.client[0].client_info.mobilesdk_app_id)\", \"\(.client[0].api_key[0].current_key)\", \"\(.project_info.project_number)\")"' ~/Downloads/google-services.json`
   These are the project id, the app id, the API key and the sender id (the project number). Like the publishable key they are public identifiers and are committed.
5. Restrict that API key, as the repository is public. Google Cloud console, the Firebase project, **APIs & Services**, **Credentials**, the key whose value step 4 printed (Firebase names it **Android key (auto created by Firebase)**):
   - **Application restrictions**: **Android apps**, package name `dev.gzclp.tracker` with the SHA-1 of the release key, printed as in "Google sign-in" step 3.
   - **API restrictions**: **Restrict key**, and keep only **Firebase Installations API** (`firebaseinstallations.googleapis.com`) and **FCM Registration API** (`fcmregistrations.googleapis.com`), the two Firebase lists for Cloud Messaging under "Which APIs are required in the "API restrictions" allowlist for a Firebase API key?" on https://firebase.google.com/docs/projects/api-keys#faq-required-apis-for-restricted-firebase-api-key. **Save**.
   A restriction is not access control (the shared secret and the policies are), but it keeps the key from being spent on anything else. When a debug app is registered too (below), add `dev.gzclp.tracker.debug` with the debug key's SHA-1 to the same key.
6. **Project settings**, **Cloud Messaging**: check that **Firebase Cloud Messaging API (V1)** says Enabled.
7. **Project settings**, **Service accounts**, **Generate new private key**, **Generate key**. Keep it out of the repo, store it as a function secret, and delete the download:
   `supabase secrets set FCM_SERVICE_ACCOUNT="$(cat ~/Downloads/*-firebase-adminsdk-*.json)" && rm ~/Downloads/*-firebase-adminsdk-*.json`
8. Make the shared secret, store it for the function, and print it once for the next step:
   `PUSH_SECRET=$(openssl rand -hex 32) && supabase secrets set PUSH_SECRET="$PUSH_SECRET" && echo "$PUSH_SECRET"`
9. Deploy the function, without Supabase's JWT check: the shared secret is its check.
   `supabase functions deploy push --no-verify-jwt`
10. Supabase dashboard, SQL Editor, with the project ref and the secret from step 8:
    `select vault.create_secret('https://<project ref>.supabase.co/functions/v1/push', 'push_url'); select vault.create_secret('<secret from step 8>', 'push_secret');`
11. Build and install the release app (README.md, "Release"). After signing in, send yourself a friend request from a second account to see the first push.

To change the secret later, run step 8 again and, in the SQL Editor, `select vault.update_secret((select id from vault.secrets where name = 'push_secret'), '<new secret>');`. To turn push off without a release, `delete from vault.secrets where name in ('push_url', 'push_secret');`.

A debug build gets push only with values of its own: register a second Android app for `dev.gzclp.tracker.debug` in step 3 and fill the debug `firebase(...)` line. It talks to the local stack, so its pushes go through `supabase functions serve` as in "Push".

## Free plan limits

From https://supabase.com/pricing and the pages linked:

- Database: 500 MB, a quota for the whole organization (every project in it added up), measured as the average daily database size over the billing period. Past it Supabase sends a notice and a grace period, then restricts the organization: every request is answered 402 until the next billing period, even after the database has shrunk (https://supabase.com/docs/guides/platform/database-size, https://supabase.com/docs/guides/platform/billing-faq#fair-use-policy). So the rules here stop at 400 MB: see "When the database is full".
- The disk is fixed at 2 GB. At 95% of it the database goes read-only and every write fails, sign-in included; if it fills, Postgres shuts down until the project moves to the Pro plan.
- 50,000 monthly active users (https://supabase.com/docs/guides/platform/manage-your-usage/monthly-active-users).
- 5 GB egress a month, with the same restriction past it. No rule in the database can count reads, so one signed-in user can spend it: downloading a full 20 MB backup 250 times is 5 GB. Supabase's usage page shows it happening; the answer is to delete that user.
- No backups of the database on the Free plan.
- Paused after 7 days of low activity; resume it from the dashboard. Until then backup and friends stop; the app itself works as before (https://supabase.com/docs/guides/platform/project-pausing).
- 2 active projects per account (https://supabase.com/docs/guides/platform/billing-on-supabase).

## How much room a user takes

Measured by loading the demo log (`Demo.kt`, 3,300 lines, about six months of use) into these tables on Postgres 16:

| Table | Rows | Size on disk |
|---|---|---|
| `log_lines` | 3,300 (631,784 bytes of text) | 1,040,384 bytes (about 315 bytes a line, with its index) |
| `lifts` | 275 (the demo's count, in this row shape, on an empty table) | 122,880 bytes, mostly the fixed minimum of a table, its two indexes and its TOAST table; at 10,000 such rows it is about 200 bytes a row |

So one user takes about 1.2 MB per six months, 2.3 MB a year. Uploads stop at 400 MB (below), and a new local stack is 37 MB before any user (CI prints it; a cloud project's start was not measured). That leaves about 360 MB: about 150 users with a year of history each (360 / 2.3), or about 75 with two years. Not counted: the sign-in rows in `auth`.

The limits cap what one account keeps at about 54 MB on disk, 11% of the 500 MB. Measured with an account filled to every limit with text that does not compress: 100,000 lines holding 19.3 MB of text take 33.0 MB, and 10,000 `lifts` rows with every text column at 64 four-byte characters (the limit counts characters, not bytes) take 21.2 MB on an empty table. With plain ASCII text they take 6.3 MB. The rest of what an account can hold is small and fixed: one profile and friend code, 20 unanswered requests out, 10 missed codes, and about 0.1 MB of challenges at most (see "Limits and room" under Challenges). Friendships have no limit, but each one needs a second account to accept it and takes about 230 bytes.

The limits hold when requests arrive together: uploads to one log take turns on the user's `log_usage` row, and inserts into one user's `lifts` take turns on a lock (`smoke.sh` sends both pairs).

## When the database is full

The limits above bound what an account keeps. They do not bound what it writes. Postgres keeps the old copy of every updated or deleted row, and every row of a refused upload, until autovacuum has passed; after that the space is used again but not given back. Measured on Postgres 16 with autovacuum at its defaults: one account rewriting its own 10,000 `lifts` rows in a loop took the database from 31 MB to 759 MB in three minutes (measured with an earlier row shape of `lifts`, without the start time, length and set count). And ten accounts filled to their limits pass 500 MB with no trick at all.

No per-user rule stops the first (a count kept inside a transaction is undone when its statement is refused), and no per-user limit that leaves room for a real log stops the second. So there is one rule for the whole database. Once it is past 400 MB (`pg_database_size`), inserts into `log_lines`, inserts and updates on `lifts`, and new challenges are refused with `server_full`, for everyone. Measured the same way, the loop then stops at 400 MB; `tests/full_test.sql` and `tests/challenges_full_test.sql` check the refusal. Everything else goes on: reading and restore, deleting, profiles, friends, sign-in. The phones keep their logs, so nothing is lost; backups wait.

It is a brake, not a cure. One account can still stop everyone's uploads, in about a minute, and they stay stopped until the owner clears the space: autovacuum does not shrink the database on its own. What the brake buys is that the damage ends there, with no 402 for the whole organization, no read-only database and no full disk, and that one person can undo it in a few minutes.

When users report that backup has stopped, in the dashboard's SQL editor:

```sql
select pg_size_pretty(pg_database_size(current_database()));
select relname, pg_size_pretty(pg_total_relation_size(oid)) from pg_class
  where relnamespace = 'public'::regnamespace and relkind = 'r' order by pg_total_relation_size(oid) desc;
select user_id, lines, bytes from private.log_usage order by bytes desc limit 10;
select user_id, count(*) from public.lifts group by user_id order by count(*) desc limit 10;
```

1. A table far larger than its rows explain is dead space from rewrites. An account at its limits that no friend of yours owns is someone filling the database.
2. Delete those users under Authentication, Users. Their rows go with them.
3. Give the space back: `vacuum full public.lifts; vacuum full public.log_lines;`. Each locks its table while it runs. A plain vacuum is not enough: it frees the space for new rows without shrinking the database.
4. Under 400 MB again, uploads start by themselves.

Rehearsed on Postgres 16 after the loop above had tripped the brake at 401 MB: two autovacuum passes and a plain `vacuum` left it at 401 MB; deleting the user and the two `vacuum full` commands brought it to 9 MB, and the next upload was accepted.

If everyone is a real user, the database is simply full: move to the Pro plan or stop taking new users.

Not built, and why:

- A limit on how much one account writes per day. It cannot count the writes that do the damage most cheaply, the refused ones.
- A limit on the number of accounts. Ten are enough to fill the database, and fewer than ten users is no service. Who may sign in is decided at Google: while the Google app is in Testing, only the test users listed there can (step 1 of "Google sign-in"; not tested here).
- Limits per network address, CAPTCHA, or a proxy in front of the Data API. Out of proportion for a backup that every phone can do without.

## Docs

- Row level security: https://supabase.com/docs/guides/database/postgres/row-level-security
- Securing the Data API: https://supabase.com/docs/guides/api/securing-your-api
- API keys: https://supabase.com/docs/guides/api/api-keys
- Database functions: https://supabase.com/docs/guides/database/functions
- pg_net: https://supabase.com/docs/guides/database/extensions/pg_net; pg_cron: https://supabase.com/docs/guides/cron; Vault: https://supabase.com/docs/guides/database/vault
- Edge Functions secrets and deploy: https://supabase.com/docs/guides/functions/secrets, https://supabase.com/docs/reference/cli/supabase-functions-deploy
- FCM HTTP v1: https://firebase.google.com/docs/cloud-messaging/send/v1-api, error codes: https://firebase.google.com/docs/reference/fcm/rest/v1/ErrorCode
- pgTAP tests: https://supabase.com/docs/guides/local-development/testing/overview, https://supabase.com/docs/reference/cli/supabase-test-db
- CLI config: https://supabase.com/docs/guides/local-development/cli/config
- Link and push: https://supabase.com/docs/reference/cli/supabase-link, https://supabase.com/docs/reference/cli/supabase-db-push, https://supabase.com/docs/guides/deployment/managing-environments
- Deleting users: https://supabase.com/docs/guides/auth/managing-user-data
- Google sign-in on Supabase: https://supabase.com/docs/guides/auth/social-login/auth-google
- Credential Manager sign-in: https://developer.android.com/identity/sign-in/credential-manager-siwg
- SHA-1 fingerprints: https://developers.google.com/android/guides/client-auth
- Restricting a Firebase API key: https://firebase.google.com/docs/projects/api-keys
- Google Auth Platform: https://support.google.com/cloud/answer/15544987 (setup), https://support.google.com/cloud/answer/15549257 (clients), https://support.google.com/cloud/answer/15549945 (audience and test users)
