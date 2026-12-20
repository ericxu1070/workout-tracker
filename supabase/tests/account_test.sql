begin;
\ir fixture.psql
select no_plan();

create function pg_temp.owned(who text) returns table (tbl text, n int) language sql stable security definer as $$
  select 'auth.users', count(*)::int from auth.users where id = pg_temp.uid(who)
  union all select 'profiles', count(*)::int from public.profiles where user_id = pg_temp.uid(who)
  union all select 'friend_codes', count(*)::int from public.friend_codes where user_id = pg_temp.uid(who)
  union all select 'friendships', count(*)::int from public.friendships where pg_temp.uid(who) in (requester, addressee)
  union all select 'log_lines', count(*)::int from public.log_lines where user_id = pg_temp.uid(who)
  union all select 'log_usage', count(*)::int from private.log_usage where user_id = pg_temp.uid(who)
  union all select 'lifts', count(*)::int from public.lifts where user_id = pg_temp.uid(who)
  union all select 'code_misses', count(*)::int from private.code_misses where user_id = pg_temp.uid(who)
  union all select 'audit_log', count(*)::int from auth.audit_log_entries where strpos(payload::text, pg_temp.uid(who)::text) > 0
$$;

select pg_temp.logout();
select throws_ok($$ select public.delete_account() $$, '42501', null, 'signed out: cannot call delete_account');
select set_config('role', 'authenticated', true), set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$ select public.delete_account() $$, '42501', 'not signed in', 'no user in the token: delete_account refuses');

select pg_temp.login('ada');
select is(public.request_friend('NOSUCHCODE'), 'not_found', 'owner misses a code once');
reset role;
insert into auth.audit_log_entries (id, payload, ip_address)
select gen_random_uuid(), json_build_object('action', 'login', 'actor_id', pg_temp.uid(who), 'actor_username', who || '@example.com'), '203.0.113.7'
from unnest(array['ada', 'ben', 'sam']) as who;
insert into auth.audit_log_entries (id, payload, ip_address)
select gen_random_uuid(), format('{"action":"login","actor_id":"%s","actor_username":"\u0000%s"}', pg_temp.uid(who), who)::json, '203.0.113.7'
from unnest(array['ada', 'ben']) as who;
select throws_ok($$ select payload ->> 'actor_id' from auth.audit_log_entries $$, '22P05', null,
  'one payload with a \u0000 escape makes ->> fail for the whole scan');
select results_eq($$ select tbl, n from pg_temp.owned('ada') $$,
  $$ values ('auth.users', 1), ('profiles', 1), ('friend_codes', 1), ('friendships', 4), ('log_lines', 3), ('log_usage', 1), ('lifts', 2), ('code_misses', 1), ('audit_log', 2) $$,
  'before: the owner has rows in every table');

select pg_temp.login('sam');
select lives_ok($$ select public.delete_account() $$, 'stranger deletes their account');
reset role;
select results_eq($$ select sum(n)::int from pg_temp.owned('sam') $$, array[0], 'the stranger''s rows are gone');
select results_eq($$ select sum(n)::int from pg_temp.owned('ada') $$, array[16], 'the owner''s rows are untouched');

select pg_temp.login('ada');
select lives_ok($$ select public.delete_account() $$, 'owner deletes their account');
reset role;
select results_eq($$ select tbl, n from pg_temp.owned('ada') $$,
  $$ values ('auth.users', 0), ('profiles', 0), ('friend_codes', 0), ('friendships', 0), ('log_lines', 0), ('log_usage', 0), ('lifts', 0), ('code_misses', 0), ('audit_log', 0) $$,
  'after: nothing of the owner is left anywhere');
select results_eq($$ select tbl, n from pg_temp.owned('ben') $$,
  $$ values ('auth.users', 1), ('profiles', 1), ('friend_codes', 1), ('friendships', 0), ('log_lines', 3), ('log_usage', 1), ('lifts', 1), ('code_misses', 0), ('audit_log', 2) $$,
  'the friend keeps everything but the friendship');

select pg_temp.login('ada');
select throws_ok($$ insert into public.profiles (display_name) values ('Ada') $$, '23503', null, 'old token cannot recreate the profile');
select throws_ok($$ insert into public.log_lines (seq, line) values (1, pg_temp.line(1)) $$, '23503', null, 'old token cannot upload lines');
select throws_ok($$ select pg_temp.lift('s1') $$, '23503', null, 'old token cannot upload lifts');
select throws_ok($$ select public.request_friend('AAAAAAAA') $$, 'P0001', 'no profile', 'old token cannot send requests');
select lives_ok($$ select public.delete_account() $$, 'deleting again is a no-op');
reset role;

select results_eq($$
  with recursive reach (rel, att) as (
    select a.attrelid, a.attnum from pg_attribute a where a.attrelid = 'auth.users'::regclass and a.attname = 'id'
    union
    select c.conrelid, c.conkey[1] from pg_constraint c join reach r on c.confrelid = r.rel and c.confkey = array[r.att]
    where c.contype = 'f' and c.confdeltype = 'c' and cardinality(c.conkey) = 1
  )
  select format('%s.%s.%s', n.nspname, t.relname, a.attname) collate "default"
  from pg_attribute a
  join pg_class t on t.oid = a.attrelid and t.relkind in ('r', 'p')
  join pg_namespace n on n.oid = t.relnamespace and n.nspname in ('public', 'private')
  where a.atttypid = 'uuid'::regtype and a.attnum > 0 and not a.attisdropped
    and (a.attrelid, a.attnum) not in (select rel, att from reach)
  order by 1
$$, array['private.challenge_members.challenge_id', 'private.challenges.id'],
  'every user id column in public and private is deleted with its auth.users row');
select results_eq($$
  select format('%s.%s', n.nspname, t.relname) collate "default"
  from pg_class t join pg_namespace n on n.oid = t.relnamespace and n.nspname in ('public', 'private')
  where t.relkind in ('r', 'p') and not exists (
    select from pg_constraint c where c.conrelid = t.oid and c.contype = 'f' and c.confdeltype = 'c'
  )
  order by 1
$$, array[]::text[],
  'every table in public and private is cleared by a cascade');

select * from finish();
rollback;
