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
select throws_ok($$ insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values (md5('ada')::uuid, 's2', 'squat', 'Squat', now(), 3000, 225, 3, 5, 248) $$, '42501', null, 'signed out: cannot insert lifts');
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
select results_eq($$ select session_id, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb
  from public.lifts where user_id = md5('ada')::uuid and exercise = 'squat' $$,
  $$ values ('s1794191725', '2026-11-02T18:42:05-08:00'::timestamptz, 3300, 215, 3, 5, 237) $$,
  'a friend reads when the session started, how long it lasted, the top set, the set count and the estimated 1RM');
select throws_ok($$ select xmin from public.lifts $$, '42501', null, 'a friend cannot read which transaction wrote a row, which would date it');
select throws_ok($$ select ctid from public.lifts $$, '42501', null, 'or where the row sits in the table');
select throws_ok($$ select exercise from public.lifts order by ctid $$, '42501', null, 'or sort by it');
select throws_ok($$ select exercise from public.lifts where xmin::text::bigint > 0 $$, '42501', null, 'or filter on it');
select columns_are('public', 'lifts',
  array['user_id', 'session_id', 'exercise', 'name', 'started_at', 'duration_sec', 'top_weight_lb', 'top_reps', 'set_count', 'e1rm_lb'],
  'lifts holds exactly these columns: nothing of food, water or body weight');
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
select lives_ok($$ select pg_temp.lift('s1794306085', 220, 3, 242) $$, 'owner adds a row; user_id defaults to the caller');
select lives_ok($$ insert into public.lifts (session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values ('s1794306085', 'squat', 'Squat', '2026-11-04T18:40:00-08:00', 3100, 225, 2, 6, 240)
  on conflict (user_id, session_id, exercise) do update set duration_sec = excluded.duration_sec, top_weight_lb = excluded.top_weight_lb,
    top_reps = excluded.top_reps, set_count = excluded.set_count, e1rm_lb = excluded.e1rm_lb $$,
  'owner upserts a corrected session');
select results_eq($$ select duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb from public.lifts where session_id = 's1794306085' $$,
  $$ values (3100, 225, 2, 6, 240) $$, 'the correction landed');
select lives_ok($$ delete from public.lifts where session_id = 's1794306085' $$, 'owner removes a deleted session''s row');
select is_empty($$ select * from public.lifts where session_id = 's1794306085' $$, 'it is gone');
select throws_like($$ update public.lifts set user_id = md5('sam')::uuid where user_id = md5('ada')::uuid $$,
  '%row-level security%', 'owner cannot hand rows to someone else');

select pg_temp.login('sam');
select throws_like($$ insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values (md5('ada')::uuid, 's2', 'squat', 'Squat', now(), 3000, 500, 1, 1, 517) $$, '%row-level security%', 'stranger cannot write the owner''s lifts');
select throws_like($$ insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values (md5('ada')::uuid, 's1794191725', 'squat', 'Squat', now(), 3000, 500, 1, 1, 517)
  on conflict (user_id, session_id, exercise) do update set e1rm_lb = excluded.e1rm_lb $$, '%row-level security%',
  'stranger cannot overwrite the owner''s row through an upsert');
select pg_temp.login('ben');
select throws_like($$ insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values (md5('ada')::uuid, 's2', 'squat', 'Squat', now(), 3000, 500, 1, 1, 517) $$, '%row-level security%', 'friend cannot write the owner''s lifts');
select lives_ok($$ update public.lifts set e1rm_lb = 999 where user_id = md5('ada')::uuid $$, 'friend''s update runs');
select lives_ok($$ delete from public.lifts where user_id = md5('ada')::uuid $$, 'friend''s delete runs');
select throws_ok($$ truncate public.lifts $$, '42501', null, 'friend cannot truncate lifts');
reset role;
select results_eq($$ select exercise, e1rm_lb from public.lifts where user_id = md5('ada')::uuid order by exercise $$,
  $$ values ('bench', 181), ('squat', 237) $$, 'the owner''s rows are as they were');

-- Shape.
select pg_temp.login('ada');
select throws_ok($$ select pg_temp.lift('s2', name => repeat('n', 65)) $$, '23514', null, 'a name over 64 characters is refused');
select throws_ok($$ select pg_temp.lift('s2', exercise => repeat('e', 65)) $$, '23514', null, 'an exercise id over 64 characters is refused');
select throws_ok($$ select pg_temp.lift(repeat('s', 65)) $$, '23514', null, 'a session id over 64 characters is refused');
select throws_ok($$ select pg_temp.lift(E's2\n') $$, '23514', null, 'a session id with a control character is refused');
select throws_ok($$ select pg_temp.lift('s2', reps => 0, e1rm => 225) $$, '23514', null, 'a set with no reps is refused');
select throws_ok($$ select pg_temp.lift('s2', sets => 0) $$, '23514', null, 'a set count of 0 is refused');

-- A friend's phone parses these rows, so each value is one a real lift can have.
select throws_ok($$ select pg_temp.lift('s2', started => 'infinity') $$, '23514', null, 'a start time of infinity is refused');
select throws_ok($$ select pg_temp.lift('s2', started => '1999-12-31T23:59:59Z') $$, '23514', null, 'a start before 2000 is refused');
select throws_ok($$ select pg_temp.lift('s2', started => '2100-01-01T00:00:00Z') $$, '23514', null, 'a start from 2100 on is refused');
select throws_ok($$ select pg_temp.lift('s2', started => now() + interval '2 days') $$, '23514', null,
  'a start in the future is refused: the feed is newest first, so it would sit on top of every friend''s feed for good');
select throws_ok($$ select pg_temp.lift('s2', duration => -1) $$, '23514', null, 'a negative duration is refused');
select throws_ok($$ select pg_temp.lift('s2', duration => 604801) $$, '23514', null, 'a session over a week long is refused');
select throws_ok($$ select pg_temp.lift('s2', weight => 2147483647) $$, '23514', null, 'a weight no one lifts is refused');
select throws_ok($$ select pg_temp.lift('s2', e1rm => -2147483648) $$, '23514', null, 'so is an estimated max out of range');
select throws_ok($$ select pg_temp.lift('s2', reps => 2147483647) $$, '23514', null, 'and a rep count out of range');
select throws_ok($$ select pg_temp.lift('s2', sets => 10001) $$, '23514', null, 'and a set count out of range');
select throws_ok($$ select pg_temp.lift('s2', name => E'Squat\nBen lifted 900') $$, '23514', null, 'a name with a control character is refused');
select throws_ok($$ select pg_temp.lift('s2', exercise => E'squat\t') $$, '23514', null, 'and an exercise id with one');
select lives_ok($$ select pg_temp.lift('s2', duration => 0, started => '2000-01-01T00:00:00Z') $$, 'the edges are allowed: a start in 2000, a length of 0');

-- The feed: a friend reads many friends' recent rows at once, newest first and in pages.
select has_index('public', 'lifts', 'lifts_by_time', array['user_id', 'started_at'], 'the feed''s rows are found by user and start time');
reset role;
insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb) values
  (md5('ada')::uuid, 's1794500000', 'squat', 'Squat', '2026-11-06T18:00:00Z', 3000, 225, 3, 5, 248),
  (md5('ada')::uuid, 's1794500000', 'bench', 'Bench press', '2026-11-06T18:00:00Z', 3000, 160, 5, 3, 187),
  (md5('quinn')::uuid, 's1794600000', 'squat', 'Squat', '2026-11-07T18:00:00Z', 2800, 185, 5, 5, 216);
select pg_temp.login('quinn');
-- The query of README.md: friends' rows since a date, ordered with a unique tiebreak, one page at a time.
create function pg_temp.feed(friends uuid[], page int, size int) returns table (who uuid, session_id text, exercise text)
language sql stable as $$
  select user_id, session_id, exercise from public.lifts
  where user_id = any(friends) and started_at >= '2026-11-01T00:00:00Z'
  order by started_at desc, user_id, session_id, exercise limit size offset page * size
$$;
select results_eq($$ select * from pg_temp.feed(array[md5('ada')::uuid, md5('sam')::uuid], 0, 2) $$,
  $$ values (md5('ada')::uuid, 's1794500000', 'bench'), (md5('ada')::uuid, 's1794500000', 'squat') $$,
  'page 1: the newest session first, a stranger''s rows absent even when asked for');
select results_eq($$ select * from pg_temp.feed(array[md5('ada')::uuid, md5('sam')::uuid], 1, 2) $$,
  $$ values (md5('ada')::uuid, 's1794191725', 'bench'), (md5('ada')::uuid, 's1794191725', 'squat') $$,
  'page 2: the next rows in the same order');
select is_empty($$ select * from pg_temp.feed(array[md5('ada')::uuid, md5('sam')::uuid], 2, 2) $$, 'page 3 is empty: the feed ends');
select pg_temp.login('ada');
select results_eq($$ select who, session_id from pg_temp.feed(array[md5('ben')::uuid, md5('quinn')::uuid, md5('pat')::uuid], 0, 10) $$,
  $$ values (md5('quinn')::uuid, 's1794600000'), (md5('ben')::uuid, 's1794191725'), (md5('quinn')::uuid, 's1794191725') $$,
  'several friends at once, newest first, a tie in start time broken by user; a pending friend''s rows absent');

-- Bounds: 10,000 rows per user.
select pg_temp.login('ada');
select lives_ok($$ insert into public.lifts (session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  select 'b' || i, 'squat', 'Squat', now(), 3000, 225, 3, 5, 248 from generate_series(1, 9995) as i $$, '10,000 rows are stored');
select results_eq($$ select count(*)::int from public.lifts where user_id = md5('ada')::uuid $$, array[10000], 'exactly 10,000');
select throws_ok($$ select pg_temp.lift('b9996') $$, 'P0001', 'lifts_full', 'row 10,001 is refused');
select lives_ok($$ update public.lifts set e1rm_lb = 250 where session_id = 'b1' $$, 'a full table can still be corrected');

select * from finish();
rollback;
