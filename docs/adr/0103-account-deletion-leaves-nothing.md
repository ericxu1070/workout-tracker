# 103. Deleting an account leaves no row that names the user; a push token never moves between accounts

Status: Accepted (2026-12-20). Amended by ADR 110: challenges and push are gone, so the sweep's list of ids that are not users is empty and the `take_push_token` decision no longer applies. Builds on ADR 10. Follows the Supabase audit (`docs/security/supabase-audit.md`, M2, L1 and the Info note on the deletion test).

## Context

`delete_account()` deleted the `auth.users` row and relied on `on delete cascade` for the rest. `auth.audit_log_entries` has no foreign key to `auth.users`: its `payload` names the actor by id and email and the row keeps the IP address, so a deleted user's sign-in records stayed. `account_test.sql` listed the tables it checked by hand, so a table added later could miss the cascade unnoticed.

`private.take_push_token` deleted any row with the inserted token before the insert, as the table's owner. Any signed-in user who learned another user's token could take it over.

## Decision

- `delete_account()` (`20261220000000_delete_account_audit_log.sql`) also deletes every row in `auth.audit_log_entries` whose payload text contains the caller's id. It matches the raw text (`strpos(payload::text, ...)`) and never decodes the JSON: one payload anywhere with a `\u0000` escape makes `payload ->> 'actor_id'` raise `22P05` for the whole scan, which would fail every user's deletion. A row that names the caller outside `actor_id` (another user's admin action on them) goes too, since it names the user. It does so only when the function's owner holds `DELETE` on that table (`has_table_privilege`). Without the privilege the delete is skipped and the account is still deleted, because failing every deletion is worse than keeping the audit rows. That branch has no test: `postgres` holds `DELETE` on `auth.users` without grant option and the audit grant comes from `supabase_auth_admin`, so no role a test can create owns the function with one privilege and not the other. Whether the live owner holds it is checked by hand before the migration is pushed (audit doc, Open).
- `account_test.sql` sweeps the catalog: every `uuid` column of a table in `public` and `private` must reach `auth.users(id)` through single-column foreign keys that all `on delete cascade`, unless it is on the short list of ids that are not users (`private.challenges.id`, `private.challenge_members.challenge_id`). Every table there must have a cascading foreign key. A new table or user column without the cascade fails the test.
- `take_push_token` deletes only the inserting user's own row for the token (`t.user_id = new.user_id`, which the insert policy pins to `auth.uid()`). Another account inserting a stored token gets a unique violation and the owner keeps it, also for an insert that skips row security. A phone that changes hands gets its token back only after the first account deletes it (signing out, or deleting the account). The push migration was never applied live, so `20261204000000_push.sql` was edited in place rather than followed by a new migration.

## Consequences

- If the live owner lacks `DELETE` on `auth.audit_log_entries`, deletion still leaves those rows, and the dashboard setting "Write audit logs to the database" off is the only control.
- Each deletion scans the audit log's text. It stays small while the dashboard setting is off.
- A `uuid` column that is not a user id must be added to the test's list, which makes the choice explicit.

## Code paths

- `supabase/migrations/20261220000000_delete_account_audit_log.sql`
- `supabase/migrations/20261204000000_push.sql`
- `supabase/tests/account_test.sql`
- `supabase/tests/push_test.sql`
