# Supabase security audit, 2026-12-20

Scope: `supabase/` (three migrations, pgTAP tests, `smoke.sh`, `config.jsonc`), the account and social code of both clients (`flutter/lib/account/`, `app/src/main/java/dev/gzclp/tracker/account/`), the Android backup rules, the GitHub workflows, and the git history of every branch. The live project was probed read-only: GET requests and one OPTIONS with the publishable key that ships in the app, no sign-in, no writes.

Result: no high-severity finding. The row level security, grant and `search_path` layer is tight and pinned by `supabase/tests/security_test.sql`. The two medium findings are about what the next `supabase db push --remote` would bring along and what account deletion leaves in `auth`.

## What the live project answered

| Probe | Answer | Reads as |
|---|---|---|
| `GET /auth/v1/settings` | `email: false`, `phone: false`, `anonymous_users: false`, `google: true`, every other provider false, `disable_signup: false` | Only Google can make an account. The dashboard steps in `supabase/README.md` ("The cloud project", step 3) were done for providers. |
| `GET /rest/v1/lifts` as anon | 401, `42501 permission denied for table lifts` | The table exists; anon has no grant. |
| `POST /rest/v1/rpc/my_challenges` as anon | 401, `42501 permission denied for function my_challenges` | `20261130000000_challenges.sql` is live. |
| `GET /rest/v1/push_tokens` as anon | 404, `PGRST205` table not found | `20261204000000_push.sql` is **not** live. |
| `GET /storage/v1/bucket` as anon | 200, `[]` | No bucket anon can see. A private bucket would not show here either, see Open. |
| `OPTIONS /functions/v1/push` | 404 | The push edge function from #154 is not deployed. |
| `POST /graphql/v1` | `pg_graphql extension is not enabled` | GraphQL is off, as the README asks. |

## Findings

### Medium

**M1. The next `db push --remote` applies the unused push migration to the live database.**
Object: `supabase/migrations/20261204000000_push.sql` (whole file); `supabase/README.md` "Push, unused".
The live project has the first two migrations and not this one (probe above). `supabase db push --remote` sends every migration the project lacks, so any later migration, including one written to fix a finding here, also installs `pg_net`, `pg_cron`, an hourly cron job (`push-ended-challenges`, line 219), the `push_tokens` table and four security-definer triggers on `friendships` and `challenge_members` for a feature the app dropped (#227).
Attack: none today, since `private.push` does nothing without `push_url` and `push_secret` in the vault. The risk is surface: an outbound HTTP extension and a scheduler on a database that needs neither, a table any signed-in user can write to (`push_tokens`, see L1), and a trigger on every friend request.
Fix: before the next remote push, take the migration out of `supabase/migrations/` (with `supabase/tests/push_test.sql` and its entries in `security_test.sql`), or replace it with an empty file of the same name so the history stays aligned. It never reached the cloud, so removing it changes nothing live. This is a product call (the README keeps it on purpose), so it is listed under Open, not done here.

**M2. Deleting an account leaves the user's sign-in records in `auth.audit_log_entries`.**
Object: `public.delete_account()` (`20261128000000_accounts_backup_friends.sql:428`); `auth.audit_log_entries`.
`delete_account` deletes the `auth.users` row and relies on foreign keys. `auth.audit_log_entries` has no foreign key to `auth.users`: its `payload` holds the actor's id and email (`actor_id`, `actor_username`) and the row holds the IP address. If "Write audit logs to the database" is on, or was on before README step 3 turned it off, a deleted user's email and IPs stay. The README says this was never tested.
Attack: none by another user (no client can read `auth`). It is a data-retention gap: "delete my account" does not delete everything that names the user.
Fix: (1) confirm the dashboard setting is off (Authentication, Audit Logs). (2) In a new migration, have `delete_account` also run `delete from auth.audit_log_entries where payload ->> 'actor_id' = me::text`, with a pgTAP case in `account_test.sql` that inserts such a row and checks it is gone. First check on live, read-only, that the function owner may do it: `select has_table_privilege('postgres', 'auth.audit_log_entries', 'DELETE');`. If that is false, the line would make every account deletion fail, so do not ship it.
Done in this PR: `20261220000000_delete_account_audit_log.sql` deletes the rows whose payload text contains the caller's id, without decoding the JSON (a `\u0000` escape in any payload makes `->>` raise `22P05` for the whole scan). It does so only when the owner holds `DELETE` on the table, and skips them otherwise, so a missing privilege cannot fail a deletion (ADR 103). `account_test.sql` inserts audit rows for the owner, a stranger and a friend, including two with a `\u0000` escape, and checks only the deleted users' rows go. Locally the owner (`postgres`) holds the privilege; the skip branch is not tested, because `postgres` cannot revoke a grant `supabase_auth_admin` made.

### Low

**L1. `private.take_push_token` deletes any user's row for a token, as the owner.**
Object: `20261204000000_push.sql:27-39`.
The trigger runs `delete from public.push_tokens t where t.token = new.token` with security definer, before `push_tokens_insert_own` is checked against the other user's row. A signed-in user who learns another user's FCM token can insert it and take it over: the victim's account stops getting pushes, and pushes meant for the attacker land on the victim's phone. Live impact is none (M1: the table does not exist live). Fix: goes away with M1. If push ever returns, keep the take-over (a token moves when a phone changes hands) but make it explicit and tested.
Done in this PR, differently: the trigger now deletes only the inserting user's own row for the token, so another account's insert of a stored token fails with `23505` and the owner keeps it (ADR 103, `push_test.sql`). A phone that changes hands gets its token after the first account deletes it. The migration never ran live, so it was edited in place.

**L2. Challenge functions are callable though the app no longer uses them.**
Object: `public.start_challenge`, `join_challenge`, `leave_challenge`, `my_challenges`, `challenge_board` (`20261130000000_challenges.sql:104-310`), granted to `authenticated` and live.
Each checks the caller and is covered by `challenges_test.sql`, so this is surface, not a hole. `challenge_board` by design shows a member the names and scores of members who are not their friends. Fix: `revoke execute ... from authenticated` on the five in a migration, and update `security_test.sql`'s grant list. Reversible with a grant. Listed under Open because it is a product call ("Challenges, unused" keeps them callable on purpose).

**L3. A friend code reveals its owner's user id to the requester.**
Object: `friendships_select_own` (`20261128000000_accounts_backup_friends.sql:186`).
After `request_friend` answers `requested`, the requester reads the pending row, whose `addressee` is the code owner's `auth.users` id. Nothing else of the owner is readable with it (every policy needs an accepted friendship), so it is a stable identifier, not data. Accept; note it if a later feature takes user ids as input.

**L4. Friend-code guessing and read egress are limited per account only.**
Object: `public.request_friend` (`:135`), `private.code_misses`; the Data API.
Already analysed in `supabase/README.md` ("What guessing costs", "Free plan limits"): 10 misses an hour per account, and a new account resets it, bounded by Supabase Auth's sign-in rate limit. No rule counts reads, so one account can spend the 5 GB monthly egress. Accepted in ADR 10; no change.

### Info

- **Client sign-out scope differs.** Flutter calls `logout?scope=local` (`flutter/lib/account/account.dart:159`); the Kotlin client calls `logout?scope=global` (`AccountModelTest.kt:178`). Flutter's sign-out ends only this phone's session. Not a hole; make it a deliberate choice when the Kotlin client is retired.
- **The deletion test does not list every table.** `pg_temp.owned()` in `supabase/tests/account_test.sql:5-14` omits `push_tokens`, `private.push_sent`, `private.challenges` and `private.challenge_members`. The challenge tables are covered in `challenges_test.sql:369-377`. A catalog test (every table in `public` and `private` with a user id column has an `on delete cascade` path to `auth.users`) would also cover tables added later. Done in this PR: `account_test.sql` sweeps every `uuid` column in `public` and `private` for a cascading path to `auth.users` (ADR 103).
- **`config.jsonc` is the local stack only.** Its auth values (`otp_expiry: 3600`, `enable_confirmations: false`, `site_url` and `additional_redirect_urls` on 127.0.0.1, `minimum_password_length: 6`) never reach the cloud project (README, "The cloud project"). Email sign-in is off both locally and live, so OTP expiry, confirmation and password rules do not apply. Redirect URLs matter only to redirect-based flows; the app uses the ID-token flow with a nonce.

## Checked and sound

- **RLS on every table.** All six `public` tables enable RLS, revoke everything from `public`, `anon` and `authenticated`, and grant `select` by column. Every policy is for `authenticated` and scopes rows to `(select auth.uid())`, directly or through an accepted friendship. `security_test.sql:84-115` pins the exact list of definer functions, the empty `search_path` on every function, policy roles and names, and that no table is in a publication.
- **anon.** No grant on any table or function; live probes answer 401 for a table and a function. The publishable keys in `app/build.gradle.kts:22,39` and `flutter/lib/account/supabase.dart:13-16` (release key and the local stack's default) are meant to ship and grant nothing.
- **Security definer functions.** All 17 set `search_path = ''` and schema-qualify every name. Each public one raises `42501` without a user and acts only on `auth.uid()`. `private` is closed to the API roles.
- **Default privileges.** The first migration revokes default table, sequence and function privileges in `public` and `execute` from `public` globally, so a later object starts closed (`security_test.sql` creates one and checks).
- **Storage.** No bucket visible to anon live; neither client calls `storage/v1`, `functions/v1` or Realtime. Progress photos stay on the phone or in its gallery (ADR 55, ADR 75).
- **Edge functions.** None in the repo. The push function from #154 read `SUPABASE_SERVICE_ROLE_KEY` from the function's environment (never from the repo) and is not deployed (404 live).
- **Secrets in git.** `git log --all -S` finds no service-role key, `sb_secret_`, JWT (`eyJhbGciOi`), `sbp_` access token, Google client secret (`GOCSPX-`) or database URL with a password. `service_role` and `SUPABASE_SERVICE_ROLE_KEY` appear only as names in docs and the removed edge function.
- **CI.** `ci.yml` and `proofs.yml` run on `pull_request` (not `pull_request_target`) and use only the local stack's own keys from `supabase status`. `release.yml` uses the signing-key secrets on tag pushes only. No Supabase secret is stored in GitHub.
- **Sessions on the phone.** The session sits in `account.xml` / `repsilon_account.xml`, excluded from cloud backup and device transfer by both apps' `data_extraction_rules.xml`; `allowBackup="false"`.
- **Sign-in.** Google ID token with a nonce: 32 bytes from `SecureRandom`, its SHA-256 sent to Google (`GoogleSignIn.kt:28-33`); "Skip nonce check" off. Refresh-token rotation on.
- **Account deletion.** Every table holding a user's rows reaches `auth.users` through `on delete cascade`; `account_test.sql` checks the owner's rows are gone, a friend keeps theirs, and an old token can no longer write. The one gap is M2.

## Open: what Eric must do

Nothing here was applied to the live project.

1. **Decide M1 before any `db push --remote`.** Run `supabase db push --remote --dry-run` first: today it lists `20261204000000_push.sql`, and pushing installs `pg_net`, `pg_cron` and the hourly job. Risk of removing the file: none live (it never ran there). Risk of pushing it: the surface in M1 and L1.
2. **Dashboard checks the repo cannot see**: Authentication, Audit Logs, "Write audit logs to the database" off; Realtime, Settings, "Allow public access" off; Storage, no buckets (anon's empty list does not prove there are no private ones); Authentication, Rate Limits at their defaults or lower.
3. **Before pushing this PR's migration**, in the SQL editor (read-only): `select has_table_privilege('postgres', 'auth.audit_log_entries', 'DELETE');` and `select count(*) from auth.audit_log_entries;`. If the first is false, the migration still applies and deletions still work, but they leave the audit rows: keep the dashboard setting off.
4. **L2 (product call)**: whether to revoke the five challenge functions from `authenticated`.

## Live check 2026-12-20

Repo side only. The worker that ran this had no Supabase MCP server and no linked CLI, so no query reached the live project (ref `ievaikqxvgoljfxexldp`). Every live answer below is **pending**, with the read-only query that settles it. Repo facts are from `origin/main` at `539dc6443` (v4.0.0).

### 1. Can `delete_account` delete audit rows live? (pending)

Run: `select has_table_privilege('postgres', 'auth.audit_log_entries', 'DELETE');`

What each answer means for `20261220000000_delete_account_audit_log.sql` (ADR 103): the function checks `has_table_privilege('auth.audit_log_entries', 'DELETE')` as its owner before the delete, so it cannot fail either way.

- `true`: account deletion also removes every audit row whose payload names the caller. M2 is closed live once the migration is pushed.
- `false`: the migration applies and account deletion still works, but it leaves the audit rows. M2 then rests only on "Write audit logs to the database" staying off (dashboard, below).

### 2. Migration drift (pending)

`supabase/migrations/` on `origin/main`:

| Version | Live, per the anon probes above |
|---|---|
| `20261128000000_accounts_backup_friends` | applied (`lifts` answers 42501) |
| `20261130000000_challenges` | applied (`my_challenges` answers 42501) |
| `20261204000000_push` | not applied (`push_tokens` answers PGRST205) |
| `20261220000000_delete_account_audit_log` | not applied (written after the probes) |

Confirm with the MCP `list_migrations`, or `select version, name from supabase_migrations.schema_migrations order by version;`. Any remote version missing from this table is a migration the repo lacks: find where it came from before the next push.

### 3. M1: keep or drop the push migration

What `20261204000000_push.sql` would create:

- Extensions: `pg_net` (schema `extensions`), `pg_cron` (schema `pg_catalog`).
- Tables: `public.push_tokens` (RLS, three policies), `private.push_sent`; column `private.challenges.end_pushed`.
- Functions (all security definer): `private.take_push_token`, `private.push(jsonb)`, `private.push_friendship`, `private.push_invites`, `private.push_join`, `private.board(uuid)`, `private.push_ended`; it also replaces `public.challenge_board(uuid)`.
- Triggers: `take_push_token` and `refuse_when_full` on `push_tokens`, `push_friendship` on `public.friendships`, `push_invites` and `push_join` on `private.challenge_members`.
- Cron job: `push-ended-challenges`, hourly at minute 5.

Rows: pending. The anon probe says `push_tokens` does not exist live, so the expected answer is "no objects, no rows". Run:

```sql
select to_regclass('public.push_tokens') as push_tokens, to_regclass('private.push_sent') as push_sent;
select extname from pg_extension where extname in ('pg_net', 'pg_cron');
select count(*) from information_schema.columns
  where table_schema = 'private' and table_name = 'challenges' and column_name = 'end_pushed';
```

Run the row counts only if those find the objects: `select count(*) from public.push_tokens;`, `select count(*) from private.push_sent;`, and `select count(*) from cron.job where jobname = 'push-ended-challenges';`.

Does v4.0.0 call it: no. `flutter/lib` calls three RPCs (`request_friend` in `account/social.dart`, `delete_backup` and `delete_account` in `account/backup.dart`). Nothing in `flutter/lib` names `push_tokens`, a push function, `functions/v1`, Realtime or Storage.

Recommendation: **drop**. No client uses it, it never reached the cloud, and while it sits in `migrations/` the next `db push --remote` (the one that ships `20261220000000_delete_account_audit_log.sql`) installs it too. Drop it from the repo before that push, in one PR:

- `git rm supabase/migrations/20261204000000_push.sql supabase/tests/push_test.sql`
- `supabase/tests/security_test.sql`: remove the three `push_tokens` grant rows (lines 55-57), the five `private.push*` and `private.take_push_token()` names from the definer list (lines 91-92), and the `push_tokens` `policies_are` line (111).
- `supabase/README.md`: delete "Push, unused", the `push_tokens` row of the grant table and the migration's mention under `migrations/`.
- Check `supabase/smoke.sh`, `.claude/hooks/pre-push-checks.sh`, ADR 96 and ADR 103, which name the file or `take_push_token`. An ADR records history and stays as written; add a new ADR for the drop.
- Then `supabase db push --remote --dry-run` must list only `20261220000000_delete_account_audit_log`.

No live SQL is needed if check 3 finds nothing. If it does find the objects (the migration ran after all), this migration removes them; draft only, not run:

```sql
select cron.unschedule('push-ended-challenges');
drop trigger if exists push_friendship on public.friendships;
drop trigger if exists push_invites on private.challenge_members;
drop trigger if exists push_join on private.challenge_members;
drop table if exists public.push_tokens;
drop table if exists private.push_sent;
drop function if exists private.take_push_token(), private.push(jsonb), private.push_friendship(),
  private.push_invites(), private.push_join(), private.push_ended();
alter table private.challenges drop column if exists end_pushed;
drop extension if exists pg_cron;
drop extension if exists pg_net;
```

That case also needs `public.challenge_board(uuid)` restored to its `20261130000000_challenges.sql` body, and `private.board(uuid)` dropped after it.

### 4. L2: the five challenge RPCs

| Function | Repo grant (`20261130000000_challenges.sql`) | Live grant |
|---|---|---|
| `start_challenge(text, date, integer, text, uuid[], text)` | `authenticated` only | pending |
| `join_challenge(uuid)` | `authenticated` only | pending |
| `leave_challenge(uuid)` | `authenticated` only | pending |
| `my_challenges()` | `authenticated` only | pending (anon refused, 42501) |
| `challenge_board(uuid)` | `authenticated` only | pending |

Each is created, then `revoke all ... from public, anon, authenticated` and `grant execute ... to authenticated`. Run:

```sql
select p.oid::regprocedure as fn,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated,
       exists (select 1 from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) a
               where a.grantee = 0 and a.privilege_type = 'EXECUTE') as public
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('start_challenge', 'join_challenge', 'leave_challenge', 'my_challenges', 'challenge_board');
```

Expected: anon false, authenticated true, public false.

Does v4.0.0 call any: no (`flutter/lib` greps for all five names find nothing).

Recommendation: **revoke**. Challenges are gone from v4.0.0, and `challenge_board` shows a member the names and scores of members who are not their friends. A `grant` puts them back. Draft migration, not applied, e.g. `supabase/migrations/20261221000000_revoke_challenges.sql`:

```sql
revoke execute on function public.start_challenge(text, date, integer, text, uuid[], text) from authenticated;
revoke execute on function public.join_challenge(uuid) from authenticated;
revoke execute on function public.leave_challenge(uuid) from authenticated;
revoke execute on function public.my_challenges() from authenticated;
revoke execute on function public.challenge_board(uuid) from authenticated;
```

The same PR changes `security_test.sql` lines 70-72 so `authenticated` may execute only `request_friend`, `delete_backup` and `delete_account`, and updates the README grant table and "Challenges, unused". `challenges_test.sql` calls the functions as `authenticated` and must switch to calling them as the owner, or be retired with the tables. Ship it after M1, so the push migration cannot replace `challenge_board` and keep its grant.

### 5. Realtime, Storage, advisors (pending)

Read-only, by SQL or MCP:

- Publications: `select * from pg_publication_tables;`. Expected: no `public` or `private` table (`security_test.sql` pins this locally).
- Buckets: `select id, public from storage.buckets;`. Expected: none. Anon's empty list cannot show private buckets.
- Advisors: MCP `get_advisors` with type `security` and type `performance`, or Dashboard, Advisors, Security Advisor and Performance Advisor.

Only the dashboard shows these:

| Setting | Dashboard path | Want |
|---|---|---|
| Audit log to database | Authentication, Audit Logs, "Write audit logs to the database" | off (essential if check 1 is false) |
| Realtime public access | Realtime, Settings, "Allow public access" | off |
| Auth rate limits | Authentication, Rate Limits | defaults or lower |
| Sign-in providers | Authentication, Sign In / Providers | Google only (the anon probe above already confirms) |

### Still open

1. Run checks 1 to 5 against the live project, with read-only SQL or the Supabase MCP, and fill in the pending answers here.
2. M1: drop the push migration from the repo (recommended above) before the next `db push --remote`.
3. L2: revoke the five challenge functions (draft above), after M1.
