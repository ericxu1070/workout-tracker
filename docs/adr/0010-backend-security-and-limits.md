# 10. The backend is closed by default and bounded per user

Status: Accepted

## Context

The Supabase project is reachable by anyone holding the public key. Its rules live in migrations that are already applied, so the tests are what keep new objects from opening a hole.

## Decision

- The security test sweeps the catalog (row level security on, exact grants to the API roles, function ACLs) instead of checking table by table, so a table or function added later without its rules fails. It creates objects the way a later migration would to prove they start closed until a grant.
- SELECT is granted column by column, never on a whole table, because table-wide SELECT exposes the system columns `xmin` and `ctid`, which tell when a row was written and where it sits.
- No table is in a publication, so nothing reaches Realtime subscribers. GraphQL stays off: it would be a second way into the same tables that no test covers.
- A token issued before an account's deletion stays valid until it expires but cannot bring anything back.
- The log backup is append-only: another phone's text for a stored seq is refused with `log_conflict`, never merged or overwritten. The stored log is always lines 1 to N with none missing, whatever the interleaving.
- Per-user bounds: 100,000 log lines and 20,000,000 bytes of line text (so a few huge lines cannot dodge the line cap), 10,000 lifts rows. Lifts columns are range-checked because a friend's phone parses them.
- Concurrency is tested over two real connections in `smoke.sh`, because a pgTAP test runs in one transaction and cannot show races.
- Tests: the shared fixture is `fixture.psql`, pulled in with `\ir`, because `supabase test db` runs only `*.sql` and `*.pg`. It gives EXECUTE back to PUBLIC for the test's transaction only, because the migration revokes it for functions postgres creates later. Its `line()` helper writes a line as the phone does. The feed query in `lifts_test.sql` mirrors the one in `supabase/README.md`. A full database is simulated with a temporary table past 400 MB, which counts toward the size without touching a table of ours.

## Consequences

A new migration must grant what it needs explicitly, column by column, or the security sweep fails.

## Code paths

- `supabase/smoke.sh`
- `supabase/tests/account_test.sql`
- `supabase/tests/fixture.psql`
- `supabase/tests/full_test.sql`
- `supabase/tests/lifts_test.sql`
- `supabase/tests/log_lines_test.sql`
- `supabase/tests/security_test.sql`
