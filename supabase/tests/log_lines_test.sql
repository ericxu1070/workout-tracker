-- log_lines: append-only backup of each user's log, from every side.
begin;
\ir fixture.psql
select no_plan();

-- A user's stored lines, read as postgres.
create function pg_temp.lines(who text) returns setof text language sql stable security definer as $$
  select line from public.log_lines where user_id = pg_temp.uid(who) order by seq
$$;

-- Signed out: nothing.
select pg_temp.logout();
select throws_ok($$ select * from public.log_lines $$, '42501', null, 'signed out: cannot read log lines');
select throws_ok($$ insert into public.log_lines (user_id, seq, line) values (md5('ada')::uuid, 4, pg_temp.line(4)) $$, '42501', null, 'signed out: cannot insert');
select throws_ok($$ update public.log_lines set line = line $$, '42501', null, 'signed out: cannot update');
select throws_ok($$ delete from public.log_lines $$, '42501', null, 'signed out: cannot delete');
select throws_ok($$ truncate public.log_lines $$, '42501', null, 'signed out: cannot truncate');
select throws_ok($$ select public.delete_backup() $$, '42501', null, 'signed out: cannot call delete_backup');
select set_config('role', 'authenticated', true), set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$ select public.delete_backup() $$, '42501', 'not signed in', 'no user in the token: delete_backup refuses');

-- Reading: only your own lines. Friends never see them.
select pg_temp.login('ada');
select results_eq($$ select seq from public.log_lines order by seq $$, array[1, 2, 3]::bigint[], 'owner reads own lines and no one else''s');
select results_eq($$ select line from public.log_lines order by seq $$, $$ select pg_temp.line(s) from generate_series(1, 3) as s $$,
  'lines come back byte for byte');
select results_eq($$ select seq, line from public.log_lines order by seq desc limit 1 $$,
  $$ values (3::bigint, pg_temp.line(3)) $$, 'the newest stored line, as the phone asks for it');
select pg_temp.login('ben');
select is_empty($$ select * from public.log_lines where user_id = md5('ada')::uuid $$, 'accepted friend cannot read the owner''s lines');
select results_eq($$ select count(*)::int from public.log_lines $$, array[3], 'accepted friend reads only their own');
select pg_temp.login('pat');
select is_empty($$ select * from public.log_lines where user_id = md5('ada')::uuid $$, 'pending requester cannot read the owner''s lines');
select pg_temp.login('quinn');
select is_empty($$ select * from public.log_lines where user_id = md5('ada')::uuid $$, 'pending addressee cannot read the owner''s lines');
select pg_temp.login('sam');
select is_empty($$ select * from public.log_lines where user_id = md5('ada')::uuid $$, 'stranger cannot read the owner''s lines');
select pg_temp.login('rae');
select is_empty($$ select * from public.log_lines where user_id = md5('ada')::uuid $$, 'friend about to be removed cannot read the owner''s lines');
delete from public.friendships where addressee = pg_temp.uid('ada');
select pg_temp.login('ada');
select is_empty($$ select * from public.friendships where pg_temp.uid('rae') in (requester, addressee) $$, 'the friend removed themselves');
select pg_temp.login('rae');
select is_empty($$ select * from public.log_lines where user_id = md5('ada')::uuid $$, 'removed friend cannot read the owner''s lines');

-- Appending the tail.
select pg_temp.login('ada');
select lives_ok($$ insert into public.log_lines (seq, line) select s, pg_temp.line(s) from generate_series(4, 6) as s $$,
  'owner appends the next lines in one batch; user_id defaults to the caller');
select results_eq($$ select count(*)::int from public.log_lines $$, array[6], 'six lines stored');
select lives_ok($$ insert into public.log_lines (seq, line) select s, pg_temp.line(s) from generate_series(1, 6) as s $$,
  'sending stored lines again runs');
select results_eq($$ select pg_temp.lines('ada') $$, $$ select pg_temp.line(s) from generate_series(1, 6) as s $$,
  'and changes nothing');
select lives_ok($$ insert into public.log_lines (seq, line) select s, pg_temp.line(s) from generate_series(5, 8) as s $$,
  'a batch that overlaps what is stored runs');
select results_eq($$ select pg_temp.lines('ada') $$, $$ select pg_temp.line(s) from generate_series(1, 8) as s $$,
  'and adds only the new lines');

-- Another phone's lines: refused, never merged or overwritten.
select throws_ok($$ insert into public.log_lines (seq, line) values (8, pg_temp.line(8, ',"other":1')) $$,
  'P0001', 'log_conflict', 'a different text for a stored seq is refused');
select throws_ok($$ insert into public.log_lines (seq, line) values (9, pg_temp.line(9)), (8, pg_temp.line(8, ',"other":1')) $$,
  'P0001', 'log_conflict', 'a batch holding one conflicting line is refused');
select results_eq($$ select pg_temp.lines('ada') $$, $$ select pg_temp.line(s) from generate_series(1, 8) as s $$,
  'and stores none of it');

-- Gaps.
select throws_ok($$ insert into public.log_lines (seq, line) values (10, pg_temp.line(10)) $$, 'P0001', 'log_gap', 'skipping a seq is refused');
select throws_ok($$ insert into public.log_lines (seq, line) values (9, pg_temp.line(9)), (11, pg_temp.line(11)) $$,
  'P0001', 'log_gap', 'a batch with a hole is refused');
select pg_temp.login('nia');
select throws_ok($$ insert into public.log_lines (seq, line) values (2, pg_temp.line(2)) $$, 'P0001', 'log_gap', 'a first upload must start at seq 1');
select lives_ok($$ insert into public.log_lines (seq, line) values (2, pg_temp.line(2)), (1, pg_temp.line(1)) $$, 'a batch may come in any order');

-- Shape and size.
select pg_temp.login('ada');
select throws_ok($$ insert into public.log_lines (seq, line) values (9, pg_temp.line(10)) $$, '23514', null, 'the line''s own seq must match');
select throws_ok($$ insert into public.log_lines (seq, line) values (9, 'not json') $$, '23514', null, 'a line must be JSON');
select throws_ok($$ insert into public.log_lines (seq, line) values (9, '[9]') $$, '23514', null, 'a line must be a JSON object');
select throws_ok($$ insert into public.log_lines (seq, line) values (0, pg_temp.line(0)) $$, '23514', null, 'seq starts at 1');
select pg_temp.login('sam');
select is(octet_length(pg_temp.line(4, format(',"pad":"%sx"', repeat('é', 8151)))), 16384, 'the test line is 16,384 bytes');
select lives_ok($$ insert into public.log_lines (seq, line) values (4, pg_temp.line(4, format(',"pad":"%sx"', repeat('é', 8151)))) $$,
  'a 16,384-byte line is stored');
select throws_ok($$ insert into public.log_lines (seq, line) values (5, pg_temp.line(5, format(',"pad":"%sxx"', repeat('é', 8151)))) $$,
  '23514', null, 'a 16,385-byte line is refused');
select pg_temp.login('ada');

-- Nobody changes or removes a stored line one at a time, not even its owner.
select throws_ok($$ update public.log_lines set line = pg_temp.line(1, ',"x":1') where seq = 1 $$, '42501', null, 'owner cannot edit a stored line');
select throws_ok($$ delete from public.log_lines where seq = 1 $$, '42501', null, 'owner cannot delete a stored line');
select throws_ok($$ truncate public.log_lines $$, '42501', null, 'owner cannot truncate');
select throws_ok($$ insert into public.log_lines (seq, line) values (1, pg_temp.line(1)) on conflict (user_id, seq) do update set line = excluded.line $$,
  '42501', null, 'owner cannot overwrite through an upsert');

-- Writing someone else's log.
select pg_temp.login('sam');
select throws_like($$ insert into public.log_lines (user_id, seq, line) values (md5('ada')::uuid, 4, pg_temp.line(4)) $$,
  '%row-level security%', 'stranger cannot append to the owner''s log');
select throws_like($$ insert into public.log_lines (user_id, seq, line) values (md5('ada')::uuid, 1, pg_temp.line(1)) $$,
  '%row-level security%', 'resending a line the owner has is refused the same way, so it reveals nothing');
select throws_like($$ insert into public.log_lines (user_id, seq, line) values (md5('ada')::uuid, 1, pg_temp.line(1, ',"x":1')) $$,
  '%row-level security%', 'a conflicting line for the owner is refused the same way, so it reveals nothing');
select pg_temp.login('ben');
select throws_like($$ insert into public.log_lines (user_id, seq, line) values (md5('ada')::uuid, 10, pg_temp.line(10)) $$,
  '%row-level security%', 'friend cannot append to the owner''s log');
select throws_ok($$ update public.log_lines set line = line $$, '42501', null, 'friend cannot edit lines');
select throws_ok($$ delete from public.log_lines $$, '42501', null, 'friend cannot delete lines');
reset role;
select results_eq($$ select pg_temp.lines('ada') $$, $$ select pg_temp.line(s) from generate_series(1, 8) as s $$,
  'the owner''s lines are as they were');

-- Bounds: 100,000 lines per user.
select pg_temp.login('nia');
select lives_ok($$ insert into public.log_lines (seq, line) select s, pg_temp.line(s) from generate_series(3, 100000) as s $$,
  '100,000 lines are stored');
select throws_ok($$ insert into public.log_lines (seq, line) values (100001, pg_temp.line(100001)) $$, 'P0001', 'log_full',
  'line 100,001 is refused');

-- Bounds: 20,000,000 bytes of line text per user.
create function pg_temp.big(seq bigint) returns text language sql immutable as $$
  select pg_temp.line(seq, format(',"pad":"%s"', repeat('x', 16384 - octet_length(pg_temp.line(seq, ',"pad":""')))))
$$;
reset role;
insert into auth.users (id, aud, role) values (pg_temp.uid('max'), 'authenticated', 'authenticated');
select pg_temp.login('max');
select lives_ok($$ insert into public.log_lines (seq, line) select s, pg_temp.big(s) from generate_series(1, 1220) as s $$,
  '1,220 lines of 16,384 bytes (19,988,480 bytes) are stored');
select throws_ok($$ insert into public.log_lines (seq, line) values (1221, pg_temp.big(1221)) $$, 'P0001', 'log_full',
  'one more line of 16,384 bytes is refused');
select lives_ok($$ insert into public.log_lines (seq, line) values (1221, pg_temp.line(1221)) $$, 'a short line still fits');
reset role;
select results_eq($$ select lines, bytes from private.log_usage where user_id = md5('max')::uuid $$,
  $$ select count(*), sum(octet_length(line))::bigint from public.log_lines where user_id = md5('max')::uuid $$,
  'the kept count matches what is stored');

-- delete_backup: everything at once, only your own.
select pg_temp.login('sam');
select lives_ok($$ select public.delete_backup() $$, 'stranger deletes their own backup');
reset role;
select results_eq($$ select count(*)::int from public.log_lines where user_id = md5('ada')::uuid $$, array[8], 'the owner''s lines are untouched');
select results_eq($$ select count(*)::int from public.lifts where user_id = md5('ada')::uuid $$, array[2], 'the owner''s lifts are untouched');
select pg_temp.login('ada');
select lives_ok($$ select public.delete_backup() $$, 'owner deletes their backup');
select is_empty($$ select * from public.log_lines $$, 'no lines left');
select is_empty($$ select * from public.lifts where user_id = md5('ada')::uuid $$, 'no lifts left');
select results_eq($$ select display_name from public.profiles where user_id = md5('ada')::uuid $$, array['Ada'], 'the profile stays');
select results_eq($$ select count(*)::int from public.friendships $$, array[3], 'friendships stay');
select throws_ok($$ insert into public.log_lines (seq, line) values (2, pg_temp.line(2)) $$, 'P0001', 'log_gap', 'a fresh backup starts at seq 1 again');
select lives_ok($$ insert into public.log_lines (seq, line) values (1, pg_temp.line(1, ',"phone":"b"')) $$, 'and takes another phone''s line 1');
reset role;
select results_eq($$ select count(*)::int from public.log_lines where user_id = md5('ben')::uuid $$, array[3], 'the friend''s lines are untouched');

select * from finish();
rollback;
