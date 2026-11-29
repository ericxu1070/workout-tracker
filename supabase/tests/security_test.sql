-- The rules as a whole: row level security everywhere, and exactly these grants to the API roles.
-- Written as sweeps over the catalog, so a table or function added later without its rules fails here.
begin;
select no_plan();

select is_empty($$
  select c.oid::regclass::text from pg_class c
  where c.relnamespace in ('public'::regnamespace, 'private'::regnamespace) and c.relkind in ('r', 'p') and not c.relrowsecurity
$$, 'every table has row level security on');

select is_empty($$
  select c.oid::regclass::text from pg_class c
  where c.relnamespace in ('public'::regnamespace, 'private'::regnamespace) and c.relkind in ('v', 'm', 'S', 'f')
$$, 'no views, sequences or foreign tables, which row level security would not cover');

-- Every privilege on a table or column held by anon, authenticated or PUBLIC.
create function pg_temp.grants() returns table (obj text, grantee text, privilege text) language sql stable as $$
  select c.oid::regclass::text, coalesce(r.rolname::text, 'PUBLIC'), a.privilege_type
  from pg_class c cross join aclexplode(c.relacl) a left join pg_roles r on r.oid = a.grantee
  where c.relnamespace in ('public'::regnamespace, 'private'::regnamespace) and coalesce(r.rolname::text, 'PUBLIC') in ('anon', 'authenticated', 'PUBLIC')
  union all
  select c.oid::regclass::text || '.' || t.attname::text, coalesce(r.rolname::text, 'PUBLIC'), a.privilege_type
  from pg_class c join pg_attribute t on t.attrelid = c.oid cross join aclexplode(t.attacl) a left join pg_roles r on r.oid = a.grantee
  where c.relnamespace in ('public'::regnamespace, 'private'::regnamespace) and coalesce(r.rolname::text, 'PUBLIC') in ('anon', 'authenticated', 'PUBLIC')
$$;
select results_eq($$ select * from pg_temp.grants() order by 1, 2, 3 $$, $$ values
  ('friend_codes.code', 'authenticated', 'SELECT'),
  ('friend_codes.user_id', 'authenticated', 'SELECT'),
  ('friendships', 'authenticated', 'DELETE'),
  ('friendships.addressee', 'authenticated', 'SELECT'),
  ('friendships.requester', 'authenticated', 'SELECT'),
  ('friendships.status', 'authenticated', 'SELECT'),
  ('friendships.status', 'authenticated', 'UPDATE'),
  ('lift_keys.key', 'authenticated', 'SELECT'),
  ('lift_keys.user_id', 'authenticated', 'SELECT'),
  ('lifts', 'authenticated', 'DELETE'),
  ('lifts', 'authenticated', 'INSERT'),
  ('lifts', 'authenticated', 'UPDATE'),
  ('lifts.day', 'authenticated', 'SELECT'),
  ('lifts.e1rm_lb', 'authenticated', 'SELECT'),
  ('lifts.exercise', 'authenticated', 'SELECT'),
  ('lifts.name', 'authenticated', 'SELECT'),
  ('lifts.session_id', 'authenticated', 'SELECT'),
  ('lifts.top_reps', 'authenticated', 'SELECT'),
  ('lifts.top_weight_lb', 'authenticated', 'SELECT'),
  ('lifts.user_id', 'authenticated', 'SELECT'),
  ('log_lines.line', 'authenticated', 'INSERT'),
  ('log_lines.line', 'authenticated', 'SELECT'),
  ('log_lines.seq', 'authenticated', 'INSERT'),
  ('log_lines.seq', 'authenticated', 'SELECT'),
  ('log_lines.user_id', 'authenticated', 'INSERT'),
  ('log_lines.user_id', 'authenticated', 'SELECT'),
  ('profiles.display_name', 'authenticated', 'INSERT'),
  ('profiles.display_name', 'authenticated', 'SELECT'),
  ('profiles.display_name', 'authenticated', 'UPDATE'),
  ('profiles.user_id', 'authenticated', 'INSERT'),
  ('profiles.user_id', 'authenticated', 'SELECT')
$$, 'the API roles hold exactly these table privileges: nothing for anon, no TRUNCATE, nothing in private');

-- A row's system columns say when it was written: xmin is the transaction that wrote it and ctid is
-- where it sits in the table, and anyone can match both against rows of their own. Reading them takes
-- SELECT on the whole table, so SELECT is granted column by column and never on a table.
select is_empty($$
  select c.oid::regclass::text, r from pg_class c cross join unnest(array['anon', 'authenticated']) as r
  where c.relnamespace in ('public'::regnamespace, 'private'::regnamespace) and c.relkind in ('r', 'p')
    and has_table_privilege(r, c.oid, 'SELECT')
$$, 'no API role can read a whole table, so none can read xmin or ctid');

select is_empty($$
  select p.oid::regprocedure::text, r from pg_proc p cross join unnest(array['anon', 'authenticated']) as r
  where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace) and has_function_privilege(r, p.oid, 'EXECUTE')
    and not (r = 'authenticated' and p.oid in ('public.request_friend(text)'::regprocedure, 'public.delete_backup()'::regprocedure, 'public.delete_account()'::regprocedure))
$$, 'anon can execute no function; authenticated only request_friend, delete_backup and delete_account');

select is_empty($$
  select p.oid::regprocedure::text from pg_proc p cross join aclexplode(p.proacl) a
  where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace) and a.grantee = 0
$$, 'PUBLIC can execute no function');

select is_empty($$
  select p.oid::regprocedure::text from pg_proc p
  where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace) and p.proacl is null
$$, 'no function keeps the default ACL, which lets PUBLIC execute it');

select ok(not has_schema_privilege('anon', 'private', 'USAGE') and not has_schema_privilege('authenticated', 'private', 'USAGE'),
  'the API roles cannot use the private schema');

select results_eq($$
  select p.oid::regprocedure::text from pg_proc p
  where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace) and p.prosecdef order by 1
$$, array['delete_account()', 'delete_backup()', 'private.count_log_lines()', 'private.give_friend_code()', 'private.give_lift_key()', 'private.refuse_when_full()', 'request_friend(text)'],
  'exactly these functions run as their owner');

select is_empty($$
  select p.oid::regprocedure::text from pg_proc p
  where p.pronamespace in ('public'::regnamespace, 'private'::regnamespace)
    and not coalesce('search_path=""' = any(p.proconfig), false)
$$, 'every function sets an empty search_path');

select is_empty($$ select tablename, policyname from pg_policies where schemaname in ('public', 'private') and roles <> '{authenticated}' $$,
  'every policy is for the authenticated role only');
select is_empty($$ select tablename, policyname from pg_policies where schemaname in ('public', 'private') and permissive <> 'PERMISSIVE' $$,
  'no restrictive policies hiding in the mix');

select policies_are('public', 'profiles', array['profiles_select_own', 'profiles_select_friends', 'profiles_select_requesters', 'profiles_insert_own', 'profiles_update_own']);
select policies_are('public', 'friend_codes', array['friend_codes_select_own']);
select policies_are('public', 'lift_keys', array['lift_keys_select_own']);
select policies_are('public', 'friendships', array['friendships_select_own', 'friendships_accept', 'friendships_delete_own']);
select policies_are('public', 'log_lines', array['log_lines_select_own', 'log_lines_insert_own']);
select policies_are('public', 'lifts', array['lifts_select_own', 'lifts_select_friends', 'lifts_insert_own', 'lifts_update_own', 'lifts_delete_own']);
select results_eq($$ select count(*)::int from pg_policies where schemaname = 'private' $$, array[0], 'private tables have no policies: no one but the owner reads them');

-- Friends see which day you trained, never the time. A friend can read profiles, friendships and lifts;
-- no column there, or in any other table a client can read but log_lines, holds a time of day.
select is_empty($$
  select c.relname::text, a.attname::text, format_type(a.atttypid, a.atttypmod)
  from pg_attribute a join pg_class c on c.oid = a.attrelid
  where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and a.attnum > 0 and not a.attisdropped
    and c.relname <> 'log_lines'
    and (a.atttypid in ('timestamp'::regtype, 'timestamptz'::regtype, 'time'::regtype, 'timetz'::regtype, 'interval'::regtype)
      or a.atttypid in (select oid from pg_type where typcategory = 'D' and oid <> 'date'::regtype))
$$, 'no column a client can read, but its own log lines, holds a time of day');

-- Nothing here is sent to Realtime subscribers.
select is_empty($$ select schemaname, tablename from pg_publication_tables where schemaname in ('public', 'private') $$,
  'no table is in a publication');

-- What a later migration starts with: a new table or function is closed until its migration grants something.
create table public.later_table (id int);
create function public.later_function() returns int language sql as $$ select 1 $$;
select is_empty($$
  select r, p from unnest(array['anon', 'authenticated']) as r, unnest(array['SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) as p
  where has_table_privilege(r, 'public.later_table', p)
$$, 'a table added later starts closed to the API roles');
select is_empty($$
  select r from unnest(array['anon', 'authenticated']) as r where has_function_privilege(r, 'public.later_function()', 'EXECUTE')
$$, 'a function added later starts closed to the API roles, PUBLIC included');

select * from finish();
rollback;
