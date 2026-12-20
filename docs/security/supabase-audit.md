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
- **CI.** `ci.yml` and `proofs.yml` run on `pull_request` (not `pull_request_target`) and use only the local stack's own keys from `supabase status`. `release.yml` and `release-cutover.yml` use the signing-key secrets on tag pushes only. No Supabase secret is stored in GitHub.
- **Sessions on the phone.** The session sits in `account.xml` / `repsilon_account.xml`, excluded from cloud backup and device transfer by both apps' `data_extraction_rules.xml`; `allowBackup="false"`.
- **Sign-in.** Google ID token with a nonce: 32 bytes from `SecureRandom`, its SHA-256 sent to Google (`GoogleSignIn.kt:28-33`); "Skip nonce check" off. Refresh-token rotation on.
- **Account deletion.** Every table holding a user's rows reaches `auth.users` through `on delete cascade`; `account_test.sql` checks the owner's rows are gone, a friend keeps theirs, and an old token can no longer write. The one gap is M2.

## Open: what Eric must do

Nothing here was applied to the live project.

1. **Decide M1 before any `db push --remote`.** Run `supabase db push --remote --dry-run` first: today it lists `20261204000000_push.sql`, and pushing installs `pg_net`, `pg_cron` and the hourly job. Risk of removing the file: none live (it never ran there). Risk of pushing it: the surface in M1 and L1.
2. **Dashboard checks the repo cannot see**: Authentication, Audit Logs, "Write audit logs to the database" off; Realtime, Settings, "Allow public access" off; Storage, no buckets (anon's empty list does not prove there are no private ones); Authentication, Rate Limits at their defaults or lower.
3. **Before pushing this PR's migration**, in the SQL editor (read-only): `select has_table_privilege('postgres', 'auth.audit_log_entries', 'DELETE');` and `select count(*) from auth.audit_log_entries;`. If the first is false, the migration still applies and deletions still work, but they leave the audit rows: keep the dashboard setting off.
4. **L2 (product call)**: whether to revoke the five challenge functions from `authenticated`.
