# 110. Challenges and push leave the database

Status: Accepted (Eric, 2026-12-20). Amends ADR 103. Follows the Supabase audit (`docs/security/supabase-audit.md`, M1 and L2).

## Context

The app dropped challenges with friends and push notifications, but their server side stayed: `20261130000000_challenges.sql` is applied on the live project, and its five functions (`start_challenge`, `join_challenge`, `leave_challenge`, `my_challenges`, `challenge_board`) can still be called by any signed-in user. `20261204000000_push.sql` was never applied live (the live project holds only `20261128000000` and `20261130000000`), and `supabase db push --remote` would have applied it with the next migration.

## Decision

- `20261204000000_push.sql` and `tests/push_test.sql` are deleted outright. Nothing of push exists live, so no migration is needed to undo it.
- `20261220120000_drop_challenges.sql` drops the five challenge functions, the helpers only they used (`private.open_challenges`, `private.lock_challenges`, `private.friends`, `private.zone_refused`), the `refuse_when_full` triggers on `private.challenges` and `private.challenge_members`, and the two tables. `private.refuse_when_full()` stays: it also guards `public.log_lines` and `public.lifts`, and `tests/security_test.sql` checks both triggers still call it. Nothing is dropped with `cascade`, so a dependency nobody listed stops the migration instead of going silently.
- `20261130000000_challenges.sql` stays, since the live project has applied it. Its tests (`challenges_test.sql`, `challenges_full_test.sql`) and the smoke script's challenge and push requests are deleted.

## Consequences

- Any challenge data on the live project is deleted when the migration is pushed. The app has not written any since it dropped the feature.
- Bringing challenges back means a new migration and new tests, not a revert.

## Code paths

- `supabase/migrations/20261220120000_drop_challenges.sql`
- `supabase/tests/security_test.sql`
- `supabase/tests/account_test.sql`
- `supabase/smoke.sh`
- `supabase/README.md`
