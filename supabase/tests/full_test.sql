-- The database is nearly full: uploads stop for everyone, and everything else goes on.
begin;
\ir fixture.psql
select no_plan();

select pg_temp.login('ada');
select lives_ok($$ insert into public.log_lines (seq, line) values (4, pg_temp.line(4)) $$, 'with room left, a line is stored');

-- Take the database past 400 MB without touching a table of ours: a temporary table counts toward its size.
reset role;
create temp table padding (filler text);
alter table padding alter column filler set storage external;
insert into padding select repeat('x', 1000000) from generate_series(1, 400);
select cmp_ok(pg_database_size(current_database()), '>', 400000000::bigint, 'the database is past 400 MB');

select pg_temp.login('ada');
select throws_ok($$ insert into public.log_lines (seq, line) values (5, pg_temp.line(5)) $$, 'P0001', 'server_full', 'a new log line is refused');
select throws_ok($$ insert into public.lifts (session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb)
  values (pg_temp.sid('s2'), 'squat', 'Squat', current_date, 225, 3, 248) $$, 'P0001', 'server_full', 'a new lift is refused');
select throws_ok($$ update public.lifts set e1rm_lb = e1rm_lb + 1 where user_id = md5('ada')::uuid $$, 'P0001', 'server_full',
  'rewriting lifts, which leaves a dead copy of each row, is refused');
select results_eq($$ select count(*)::int from public.log_lines $$, array[4], 'reading the backup still works');
select results_eq($$ select count(*)::int from public.lifts where user_id = md5('ben')::uuid $$, array[1], 'reading a friend''s lifts still works');
select lives_ok($$ update public.profiles set display_name = 'Ada L' where user_id = md5('ada')::uuid $$, 'renaming still works');
select lives_ok($$ update public.friendships set status = 'accepted' where requester = md5('pat')::uuid $$, 'accepting a friend still works');
select lives_ok($$ delete from public.lifts where exercise = 'bench' $$, 'deleting a lift still works');
select lives_ok($$ select public.delete_backup() $$, 'delete_backup still works');
select pg_temp.login('sam');
select lives_ok($$ select public.delete_account() $$, 'delete_account still works');

select * from finish();
rollback;
