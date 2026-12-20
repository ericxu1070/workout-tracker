# Repsilon backend

Supabase holds three things for a signed-in user: a copy of their log, a profile with a friend code, and a short summary of their lifts that accepted friends can read. Nothing here changes what the app does on its own.

The phone's log and its Syncthing mirror stay the source of truth. The Supabase copy is a backup, and on the Free plan Supabase keeps no backups of it. A paused or unreachable project stops backup and friends, never the app: the phone keeps logging and catches up when the project is back.

Everything is in this folder:

- `config.jsonc`: the local stack (`supabase init` output, with email sign-in off and Google on).
- `migrations/`: every table, rule and function. `20261128000000_accounts_backup_friends.sql` holds accounts, backup, friends and lifts; `20261130000000_challenges.sql` holds challenges, unused (see "Challenges, unused"); `20261204000000_push.sql` holds push tokens and the triggers that would send pushes, unused (see "Push, unused").
- `tests/*.sql`: pgTAP tests, run by `supabase test db`. `tests/fixture.psql` is the shared cast of users.
- `smoke.sh`: the phone's requests sent over HTTP to the local stack, checking each answer. It also sends pairs of requests at the same moment, which a pgTAP test (one connection) cannot.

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
| `start_challenge`, `join_challenge`, `leave_challenge`, `my_challenges`, `challenge_board` | call; unused by the app (see "Challenges, unused") | call | call | call | refused |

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

One screen reads these rows: the comparison chart (the exercises two friends both do, over time, and who is ahead by how much, which the phone works out). A session's start and length repeat on each of its rows, about 12 bytes a row, and in return there is one upload, one row limit and one set of rules to keep right.

The server holds each value to what a lift can be and refuses the rest (HTTP 400): `session_id`, `exercise` and `name` are 1 to 64 characters with no control characters, `started_at` is from 2000-01-01 00:00 UTC to one day past the server's clock, `duration_sec` is from 0 to 604,800 (a week), `top_weight_lb` and `e1rm_lb` are from -10,000 to 10,000, `top_reps` and `set_count` are from 1 to 10,000. One refused row refuses its whole request, so leave out a session that cannot pass, such as one left running for over a week or one dated more than a day ahead by a wrong clock, until a `session_edit` corrects it.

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

The comparison chart, one friend at a time, oldest first. Postgres reads that friend's rows through `lifts_by_time` and sorts them, so a page costs at most the 10,000 rows one user can hold (checked with `explain analyze` on Postgres 16):

```
GET /rest/v1/lifts?user_id=eq.<friend>&select=user_id,session_id,exercise,name,started_at,e1rm_lb&order=started_at,session_id,exercise&limit=1000
GET /rest/v1/lifts?user_id=eq.<friend>&select=user_id,session_id,exercise,name,started_at,e1rm_lb&order=started_at,session_id,exercise&limit=1000&offset=1000   # until a page is short
```

The phone takes its own side from its own log, not from the server, pairs exercises by `exercise` id, and compares each pair's `e1rm_lb` over time.

#### A friend's rows are not yours

Everything in a friend's `lifts` rows and in any `display_name` was typed into, or sent by, someone else's phone, and a person can send any request with their own token. The server checks the shapes above and nothing else: a friend can claim a 9,000 lb squat, name an exercise after you, or send 10,000 rows. So:

- Show these values as plain text. Use a friend's `exercise` only to pair it with one of yours that has the same id on the chart; never use it or `name` for anything else in this phone's own state, and never write a friend's row into the log.
- Parse every value defensively and skip a row that does not parse; one bad row must not empty the chart.
- A display name can hold look-alike letters and invisible characters (only control characters and outer spaces are refused), so two people can show the same name. A request shows a name its sender chose: do not treat it as proof of who is asking.

#### When to upload lifts

Upload a session's rows when the session ends. Upload them again when the session changes (a set added or cleared, a swap, a `session_edit` of its start or length), and delete them when the session is deleted. Corrections and deletions of older sessions can go at any time. With no network, keep them for the next sync; the upsert makes a repeat harmless.

### Challenges, unused

`20261130000000_challenges.sql`, `tests/challenges_test.sql` and `tests/challenges_full_test.sql` are left from challenges with friends, which the app no longer shows. The five functions (`start_challenge`, `join_challenge`, `leave_challenge`, `my_challenges`, `challenge_board`) can still be called and keep the rules their migration and tests hold, but the app calls none of them. `delete_backup()` and `delete_account()` still clear a user's part in challenges, as below.

### private.log_usage and private.code_misses

Kept by the server, readable by no client. `log_usage` holds each user's line count and bytes of line text, so the limits are checked without counting every row. `code_misses` holds the time of each `request_friend` code that was not found, for the hourly limit; misses older than an hour are dropped.

### delete_backup() and delete_account()

- `POST /rest/v1/rpc/delete_backup`: removes the caller's log lines and lifts. The profile, friend code, friendships and challenges stay; their challenge scores drop to what is left. Use it to replace the server copy with this phone's log. Afterwards upload the log from line 1 and every session's `lifts` rows again: friends see nothing of this user until the lifts are back. If another phone on the account is uploading at that moment, its batch is refused with `log_gap` or removed with the rest; the server never keeps the later lines of one log on top of nothing.
- `POST /rest/v1/rpc/delete_account`: removes the caller's sign-in and everything they own, in every table, including friendships on both sides, their challenge memberships and every challenge they started. An access token issued before stays valid until it expires (Supabase's default is one hour) but can no longer read or write anything.

## Push, unused

`20261204000000_push.sql` and `tests/push_test.sql` are left from push notifications through Firebase, which the app dropped before the migration reached the cloud project. The app makes no token and no function sends a push: without `push_url` and `push_secret` in the vault, `private.push` does nothing. `supabase db push --remote` would still apply this migration along with any later one.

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
   `keytool -list -v -alias androiddebugkey -keystore ~/.android/debug.keystore` (password `android`), or `cd flutter/android && ./gradlew signingReport`.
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
   - Authentication, Audit Logs: turn "Write audit logs to the database" off. It keeps a row for every sign-in event in `auth.audit_log_entries`, which takes room in the 500 MB. `delete_account` removes the caller's rows there when the function's owner may delete from the table (ADR 103); check that with `select has_table_privilege('postgres', 'auth.audit_log_entries', 'DELETE');`.
   - Realtime, Settings: turn "Allow public access" off. The app does not use Realtime, and with it on anyone holding the publishable key can use the project's channels to pass messages.
   - Database, Extensions: `pg_graphql` stays off (it is off in the local stack, and `smoke.sh` checks that). It would open a second way into the same tables that no test here covers.
   - Storage: no buckets. None means no one can store a file.
4. The project URL and publishable key are in the dashboard's Connect dialog. Only the release build uses them. The publishable key is meant to ship in apps; the secret and service role keys never go in the repo or the APK.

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

The limits cap what one account keeps at about 54 MB on disk, 11% of the 500 MB. Measured with an account filled to every limit with text that does not compress: 100,000 lines holding 19.3 MB of text take 33.0 MB, and 10,000 `lifts` rows with every text column at 64 four-byte characters (the limit counts characters, not bytes) take 21.2 MB on an empty table. With plain ASCII text they take 6.3 MB. The rest of what an account can hold is small and fixed: one profile and friend code, 20 unanswered requests out, 10 missed codes, and about 0.1 MB of challenges at most. Friendships have no limit, but each one needs a second account to accept it and takes about 230 bytes.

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
- pgTAP tests: https://supabase.com/docs/guides/local-development/testing/overview, https://supabase.com/docs/reference/cli/supabase-test-db
- CLI config: https://supabase.com/docs/guides/local-development/cli/config
- Link and push: https://supabase.com/docs/reference/cli/supabase-link, https://supabase.com/docs/reference/cli/supabase-db-push, https://supabase.com/docs/guides/deployment/managing-environments
- Deleting users: https://supabase.com/docs/guides/auth/managing-user-data
- Google sign-in on Supabase: https://supabase.com/docs/guides/auth/social-login/auth-google
- Credential Manager sign-in: https://developer.android.com/identity/sign-in/credential-manager-siwg
- SHA-1 fingerprints: https://developers.google.com/android/guides/client-auth
- Google Auth Platform: https://support.google.com/cloud/answer/15544987 (setup), https://support.google.com/cloud/answer/15549257 (clients), https://support.google.com/cloud/answer/15549945 (audience and test users)
