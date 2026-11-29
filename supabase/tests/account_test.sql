-- delete_account: a user deletes everything they own.
begin;
\ir fixture.psql
select no_plan();

-- How many rows `who` owns in each table, read as postgres.
create function pg_temp.owned(who text) returns table (tbl text, n int) language sql stable security definer as $$
  select 'auth.users', count(*)::int from auth.users where id = pg_temp.uid(who)
  union all select 'profiles', count(*)::int from public.profiles where user_id = pg_temp.uid(who)
  union all select 'friend_codes', count(*)::int from public.friend_codes where user_id = pg_temp.uid(who)
  union all select 'lift_keys', count(*)::int from public.lift_keys where user_id = pg_temp.uid(who)
  union all select 'friendships', count(*)::int from public.friendships where pg_temp.uid(who) in (requester, addressee)
  union all select 'log_lines', count(*)::int from public.log_lines where user_id = pg_temp.uid(who)
  union all select 'log_usage', count(*)::int from private.log_usage where user_id = pg_temp.uid(who)
  union all select 'lifts', count(*)::int from public.lifts where user_id = pg_temp.uid(who)
  union all select 'code_misses', count(*)::int from private.code_misses where user_id = pg_temp.uid(who)
$$;

select pg_temp.logout();
select throws_ok($$ select public.delete_account() $$, '42501', null, 'signed out: cannot call delete_account');
select set_config('role', 'authenticated', true), set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$ select public.delete_account() $$, '42501', 'not signed in', 'no user in the token: delete_account refuses');

-- The owner has something in every table, including a missed code.
select pg_temp.login('ada');
select is(public.request_friend('NOSUCHCODE'), 'not_found', 'owner misses a code once');
reset role;
select results_eq($$ select tbl, n from pg_temp.owned('ada') $$,
  $$ values ('auth.users', 1), ('profiles', 1), ('friend_codes', 1), ('lift_keys', 1), ('friendships', 4), ('log_lines', 3), ('log_usage', 1), ('lifts', 2), ('code_misses', 1) $$,
  'before: the owner has rows in every table');

-- A stranger deleting their account touches no one else.
select pg_temp.login('sam');
select lives_ok($$ select public.delete_account() $$, 'stranger deletes their account');
reset role;
select results_eq($$ select sum(n)::int from pg_temp.owned('sam') $$, array[0], 'the stranger''s rows are gone');
select results_eq($$ select sum(n)::int from pg_temp.owned('ada') $$, array[15], 'the owner''s rows are untouched');

select pg_temp.login('ada');
select lives_ok($$ select public.delete_account() $$, 'owner deletes their account');
reset role;
select results_eq($$ select tbl, n from pg_temp.owned('ada') $$,
  $$ values ('auth.users', 0), ('profiles', 0), ('friend_codes', 0), ('lift_keys', 0), ('friendships', 0), ('log_lines', 0), ('log_usage', 0), ('lifts', 0), ('code_misses', 0) $$,
  'after: nothing of the owner is left anywhere');
select results_eq($$ select tbl, n from pg_temp.owned('ben') $$,
  $$ values ('auth.users', 1), ('profiles', 1), ('friend_codes', 1), ('lift_keys', 1), ('friendships', 0), ('log_lines', 3), ('log_usage', 1), ('lifts', 1), ('code_misses', 0) $$,
  'the friend keeps everything but the friendship');

-- A token issued before the deletion stays valid until it expires; it cannot bring anything back.
select pg_temp.login('ada');
select throws_ok($$ insert into public.profiles (display_name) values ('Ada') $$, '23503', null, 'old token cannot recreate the profile');
select throws_ok($$ insert into public.log_lines (seq, line) values (1, pg_temp.line(1)) $$, '23503', null, 'old token cannot upload lines');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s1'), 'squat', 'Squat', current_date, 225, 3, 248) $$, '23503', null, 'old token cannot upload lifts');
select throws_ok($$ select public.request_friend('AAAAAAAA') $$, 'P0001', 'no profile', 'old token cannot send requests');
select lives_ok($$ select public.delete_account() $$, 'deleting again is a no-op');

select * from finish();
rollback;
