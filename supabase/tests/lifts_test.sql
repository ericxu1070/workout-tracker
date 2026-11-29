-- lifts: what friends share, from every side.
begin;
\ir fixture.psql
select no_plan();

-- Whose lifts rows the current user can see, by name.
create function pg_temp.visible() returns setof text language sql stable as $$
  select distinct p.who from public.lifts l
  join (select unnest(array['ada', 'ben', 'pat', 'quinn', 'rae', 'sam', 'nia']) as who) p on l.user_id = pg_temp.uid(p.who)
  order by 1
$$;

-- Signed out: nothing.
select pg_temp.logout();
select throws_ok($$ select * from public.lifts $$, '42501', null, 'signed out: cannot read lifts');
select throws_ok($$ insert into public.lifts (user_id, session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (md5('ada')::uuid, pg_temp.sid('s2'), 'squat', 'Squat', current_date, 225, 3, 248) $$, '42501', null, 'signed out: cannot insert lifts');
select throws_ok($$ update public.lifts set e1rm_lb = 999 $$, '42501', null, 'signed out: cannot update lifts');
select throws_ok($$ delete from public.lifts $$, '42501', null, 'signed out: cannot delete lifts');
select throws_ok($$ truncate public.lifts $$, '42501', null, 'signed out: cannot truncate lifts');

-- Reading: the owner and accepted friends.
select pg_temp.login('ada');
select results_eq($$ select pg_temp.visible() $$, array['ada', 'ben', 'rae'], 'owner sees own lifts and accepted friends'', not pending or strangers''');
select results_eq($$ select exercise, top_weight_lb, top_reps, e1rm_lb from public.lifts where user_id = md5('ada')::uuid order by exercise $$,
  $$ values ('bench', 155, 5, 181), ('squat', 215, 3, 237) $$, 'owner reads own rows whole');
select pg_temp.login('ben');
select results_eq($$ select pg_temp.visible() $$, array['ada', 'ben'], 'accepted friend sees the owner''s lifts');
select results_eq($$ select count(*)::int from public.lifts where user_id = md5('ada')::uuid $$, array[2], 'all of them');
select results_eq($$ select session_id, day from public.lifts where user_id = md5('ada')::uuid and exercise = 'squat' $$,
  $$ values (pg_temp.sid('s1794191725'), '2026-11-02'::date) $$, 'what a friend learns of when: an opaque id and the day');
select throws_ok($$ select xmin from public.lifts $$, '42501', null, 'a friend cannot read which transaction wrote a row, which would date it');
select throws_ok($$ select ctid from public.lifts $$, '42501', null, 'or where the row sits in the table');
select throws_ok($$ select exercise from public.lifts order by ctid $$, '42501', null, 'or sort by it');
select throws_ok($$ select exercise from public.lifts where xmin::text::bigint > 0 $$, '42501', null, 'or filter on it');
select columns_are('public', 'lifts', array['user_id', 'session_id', 'exercise', 'name', 'day', 'top_weight_lb', 'top_reps', 'e1rm_lb'],
  'lifts holds exactly these columns, none with a time of day');
select pg_temp.login('pat');
select results_eq($$ select pg_temp.visible() $$, array['pat'], 'pending requester sees no lifts but their own');
select pg_temp.login('quinn');
select results_eq($$ select pg_temp.visible() $$, array['quinn'], 'pending addressee sees no lifts but their own');
select pg_temp.login('sam');
select results_eq($$ select pg_temp.visible() $$, array['sam'], 'stranger sees no lifts but their own');

-- Removing a friend ends access at once, both ways.
select pg_temp.login('rae');
select results_eq($$ select pg_temp.visible() $$, array['ada', 'rae'], 'friend to be removed sees the owner''s lifts');
select pg_temp.login('ada');
delete from public.friendships where requester = pg_temp.uid('rae');
select results_eq($$ select pg_temp.visible() $$, array['ada', 'ben'], 'once removed, the owner no longer sees theirs');
select pg_temp.login('rae');
select results_eq($$ select pg_temp.visible() $$, array['rae'], 'and they no longer see the owner''s');

-- Accepting a request shares at once.
select pg_temp.login('quinn');
update public.friendships set status = 'accepted' where requester = pg_temp.uid('ada');
select results_eq($$ select pg_temp.visible() $$, array['ada', 'quinn'], 'accepting shares lifts at once');

-- Writing: only your own rows.
select pg_temp.login('ada');
select lives_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s1794306085'), 'squat', 'Squat', '2026-11-04', 220, 3, 242) $$, 'owner adds a row; user_id defaults to the caller');
select lives_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s1794306085'), 'squat', 'Squat', '2026-11-04', 225, 2, 240)
  on conflict (user_id, session_id, exercise) do update set top_weight_lb = excluded.top_weight_lb, top_reps = excluded.top_reps, e1rm_lb = excluded.e1rm_lb $$,
  'owner upserts a corrected session');
select results_eq($$ select top_weight_lb, top_reps, e1rm_lb from public.lifts where session_id = pg_temp.sid('s1794306085') $$,
  $$ values (225, 2, 240) $$, 'the correction landed');
select lives_ok($$ delete from public.lifts where session_id = pg_temp.sid('s1794306085') $$, 'owner removes a deleted session''s row');
select is_empty($$ select * from public.lifts where session_id = pg_temp.sid('s1794306085') $$, 'it is gone');
select throws_like($$ update public.lifts set user_id = md5('sam')::uuid where user_id = md5('ada')::uuid $$,
  '%row-level security%', 'owner cannot hand rows to someone else');

select pg_temp.login('sam');
select throws_like($$ insert into public.lifts (user_id, session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (md5('ada')::uuid, pg_temp.sid('s2'), 'squat', 'Squat', current_date, 500, 1, 517) $$, '%row-level security%', 'stranger cannot write the owner''s lifts');
select throws_like($$ insert into public.lifts (user_id, session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (md5('ada')::uuid, pg_temp.sid('s1794191725'), 'squat', 'Squat', current_date, 500, 1, 517)
  on conflict (user_id, session_id, exercise) do update set e1rm_lb = excluded.e1rm_lb $$, '%row-level security%',
  'stranger cannot overwrite the owner''s row through an upsert');
select pg_temp.login('ben');
select throws_like($$ insert into public.lifts (user_id, session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (md5('ada')::uuid, pg_temp.sid('s2'), 'squat', 'Squat', current_date, 500, 1, 517) $$, '%row-level security%', 'friend cannot write the owner''s lifts');
select lives_ok($$ update public.lifts set e1rm_lb = 999 where user_id = md5('ada')::uuid $$, 'friend''s update runs');
select lives_ok($$ delete from public.lifts where user_id = md5('ada')::uuid $$, 'friend''s delete runs');
select throws_ok($$ truncate public.lifts $$, '42501', null, 'friend cannot truncate lifts');
reset role;
select results_eq($$ select exercise, e1rm_lb from public.lifts where user_id = md5('ada')::uuid order by exercise $$,
  $$ values ('bench', 181), ('squat', 237) $$, 'the owner''s rows are as they were');

-- Shape.
select pg_temp.login('ada');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', repeat('n', 65), current_date, 225, 3, 248) $$, '23514', null, 'a name over 64 characters is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), repeat('e', 65), 'Squat', current_date, 225, 3, 248) $$, '23514', null, 'an exercise id over 64 characters is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values ('s1794191725', 'squat', 'Squat', current_date, 225, 3, 248) $$, '23514', null, 'the phone''s own session id, which holds its start time, is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (upper(pg_temp.sid('s2')), 'squat', 'Squat', current_date, 225, 3, 248) $$, '23514', null, 'a session id must be 32 lowercase hex digits');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', current_date, 225, 0, 225) $$, '23514', null, 'a set with no reps is refused');

-- A friend's phone parses these rows, so each value is one a real lift can have.
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', 'infinity', 225, 3, 248) $$, '23514', null, 'day infinity is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', '4713-01-01 BC', 225, 3, 248) $$, '23514', null, 'a day before 2000 is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', '294276-01-01', 225, 3, 248) $$, '23514', null, 'a day after 2099 is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', current_date, 2147483647, 3, 248) $$, '23514', null, 'a weight no one lifts is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', current_date, 225, 3, -2147483648) $$, '23514', null, 'so is an estimated max out of range');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', current_date, 225, 2147483647, 248) $$, '23514', null, 'and a rep count out of range');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', E'Squat\nBen lifted 900', current_date, 225, 3, 248) $$, '23514', null, 'a name with a control character is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), E'squat\t', 'Squat', current_date, 225, 3, 248) $$, '23514', null, 'and an exercise id with one');

-- Bounds: 10,000 rows per user.
select lives_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  select pg_temp.sid('s' || i), 'squat', 'Squat', current_date, 225, 3, 248 from generate_series(1, 9998) as i $$, '10,000 rows are stored');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s9999'), 'squat', 'Squat', current_date, 225, 3, 248) $$, 'P0001', 'lifts_full', 'row 10,001 is refused');
select lives_ok($$ update public.lifts set e1rm_lb = 250 where session_id = pg_temp.sid('s1') $$, 'a full table can still be corrected');

select * from finish();
rollback;
