-- The database is nearly full: no new challenges, and everything else about them goes on.
begin;
\ir fixture.psql
select no_plan();

create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'America/Los_Angeles')::date $$;
create function pg_temp.start(invite text) returns uuid language sql as $$
  select public.start_challenge('days', pg_temp.today() + 1, 1, 'America/Los_Angeles', array[pg_temp.uid(invite)])
$$;

select pg_temp.login('ada');
create temp table kept as select pg_temp.start('ben') as first, pg_temp.start('rae') as second;
grant select on kept to authenticated;

-- Take the database past 400 MB without touching a table of ours: a temporary table counts toward its size.
reset role;
create temp table padding (filler text);
alter table padding alter column filler set storage external;
insert into padding select repeat('x', 1000000) from generate_series(1, 400);
select cmp_ok(pg_database_size(current_database()), '>', 400000000::bigint, 'the database is past 400 MB');

select pg_temp.login('ada');
select throws_ok($$ select pg_temp.start('ben') $$, 'P0001', 'server_full', 'a new challenge is refused');
select results_eq($$ select count(*)::int from public.my_challenges() $$, array[2], 'listing still works');
select pg_temp.login('ben');
select lives_ok($$ select public.join_challenge((select first from kept)) $$, 'joining still works');
select results_eq($$ select count(*)::int from public.challenge_board((select first from kept)) $$, array[2], 'reading the board still works');
select lives_ok($$ select public.leave_challenge((select first from kept)) $$, 'leaving still works');
select pg_temp.login('ada');
select lives_ok($$ select public.leave_challenge((select second from kept)) $$, 'cancelling still works');
select results_eq($$ select count(*)::int from public.my_challenges() $$, array[1], 'and both took effect');

select * from finish();
rollback;
