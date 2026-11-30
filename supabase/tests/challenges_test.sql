-- Challenges, from every side: starting, inviting, joining, leaving, the limits, each kind's board, and deleting.
begin;
\ir fixture.psql
select no_plan();

-- More of the cast: zoe, a member of the strength board only, and f01 to f19, nineteen more friends of ada.
insert into auth.users (id, aud, role)
select pg_temp.uid(who), 'authenticated', 'authenticated' from unnest(array['zoe']) as who
union all select pg_temp.uid(format('f%s', lpad(i::text, 2, '0'))), 'authenticated', 'authenticated' from generate_series(1, 19) as i;
insert into public.profiles (user_id, display_name)
select pg_temp.uid('zoe'), 'Zoe'
union all select pg_temp.uid(format('f%s', lpad(i::text, 2, '0'))), format('F%s', lpad(i::text, 2, '0')) from generate_series(1, 19) as i;
insert into public.friendships (requester, addressee, status)
select pg_temp.uid('ada'), pg_temp.uid(format('f%s', lpad(i::text, 2, '0'))), 'accepted' from generate_series(1, 19) as i;

-- Challenges made by the tests are kept here by a short name.
create temp table kept (k text primary key, id uuid not null);
create function pg_temp.keep(k text, id uuid) returns uuid language sql security definer as $$ insert into kept values (k, id) returning id $$;
create function pg_temp.id(name text) returns uuid language sql stable security definer as $$ select id from kept where k = name $$;

-- Today in the zone the challenges here use, so a run at any hour of the day sees the same dates.
create function pg_temp.today() returns date language sql stable as $$ select (now() at time zone 'America/Los_Angeles')::date $$;

-- The caller starts a challenge, inviting people by name.
create function pg_temp.start(kind text, starts_on date, invite text[], weeks int default 1, exercise text default null,
  zone text default 'America/Los_Angeles') returns uuid language sql as $$
  select public.start_challenge(kind, starts_on, weeks, zone, array(select pg_temp.uid(w) from unnest(invite) as w), exercise)
$$;

-- A challenge written straight into the tables, as postgres, so that it can start in the past.
create function pg_temp.made(starter text, kind text, starts_on date, weeks int, joined text[], invited text[] default '{}',
  exercise text default null, name text default null) returns uuid language plpgsql security definer as $$
#variable_conflict use_variable
declare
  made uuid;
begin
  insert into private.challenges (starter, kind, exercise, name, starts_on, weeks, time_zone)
  values (pg_temp.uid(starter), kind, exercise, name, starts_on, weeks, 'America/Los_Angeles') returning id into made;
  insert into private.challenge_members (challenge_id, user_id, status)
  select made, pg_temp.uid(w), 'joined' from unnest(joined) as w union all select made, pg_temp.uid(w), 'invited' from unnest(invited) as w;
  return made;
end
$$;

-- A session of `who`'s, as their phone would upload it.
create function pg_temp.trained(who text, at timestamptz, e1rm int default 248, exercise text default 'row') returns void
language sql security definer as $$
  insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values (pg_temp.uid(who), gen_random_uuid()::text, exercise, initcap(exercise), at, 3000, 225, 3, 5, e1rm)
$$;

-- What the caller reads.
create function pg_temp.state(c uuid) returns text language sql stable as $$ select state from public.my_challenges() where id = c $$;
create function pg_temp.board(c uuid) returns table (who text, score numeric, place int, me boolean) language sql stable as $$
  select * from public.challenge_board(c)
$$;

-- What is stored, read as postgres.
create function pg_temp.status(c uuid, who text) returns text language sql stable security definer as $$
  select status from private.challenge_members where challenge_id = c and user_id = pg_temp.uid(who)
$$;
create function pg_temp.exists(c uuid) returns boolean language sql stable security definer as $$
  select exists (select 1 from private.challenges where id = c)
$$;
create function pg_temp.open(who text) returns int language sql stable security definer as $$
  select private.open_challenges(pg_temp.uid(who))::int
$$;


-- Signed out: nothing.
select pg_temp.logout();
select throws_ok($$ select public.start_challenge('days', current_date, 1, 'UTC', array[md5('ben')::uuid]) $$, '42501', null, 'signed out: cannot start a challenge');
select throws_ok($$ select public.join_challenge(gen_random_uuid()) $$, '42501', null, 'signed out: cannot join');
select throws_ok($$ select public.leave_challenge(gen_random_uuid()) $$, '42501', null, 'signed out: cannot leave');
select throws_ok($$ select * from public.my_challenges() $$, '42501', null, 'signed out: cannot list challenges');
select throws_ok($$ select * from public.challenge_board(gen_random_uuid()) $$, '42501', null, 'signed out: cannot read a board');
select throws_ok($$ select * from private.challenges $$, '42501', null, 'signed out: cannot read the tables');

select set_config('role', 'authenticated', true), set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$ select public.start_challenge('days', current_date, 1, 'UTC', array[md5('ben')::uuid]) $$, '42501', 'not signed in',
  'no user in the token: start_challenge refuses');
select throws_ok($$ select public.join_challenge(gen_random_uuid()) $$, '42501', 'not signed in', 'and join_challenge');
select throws_ok($$ select public.leave_challenge(gen_random_uuid()) $$, '42501', 'not signed in', 'and leave_challenge');
select is_empty($$ select * from public.my_challenges() $$, 'and my_challenges lists nothing');

select pg_temp.login('ada');
select throws_ok($$ select * from private.challenges $$, '42501', null, 'signed in: the tables are still closed');
select throws_ok($$ select * from private.challenge_members $$, '42501', null, 'both of them');
select pg_temp.login('nia');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben']) $$, 'P0001', 'no profile', 'no profile: cannot start a challenge');


-- What a challenge can be.
select pg_temp.login('ada');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'Mars/Olympus') $$, 'P0001', 'bad_time_zone', 'a zone no one has is refused');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'UTC+3') $$, 'P0001', 'bad_time_zone',
  'a POSIX zone is refused: Postgres reads UTC+3 as three hours behind UTC, a phone as three ahead');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'posix/America/Los_Angeles') $$, 'P0001', 'bad_time_zone',
  'so is a posix/ copy of a zone, which phones do not know');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'CET') $$, 'P0001', 'bad_time_zone',
  'CET is refused: Postgres reads it as a fixed abbreviation, an hour off in summer');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'EET') $$, 'P0001', 'bad_time_zone', 'and EET');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'MET') $$, 'P0001', 'bad_time_zone', 'and MET');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'WET') $$, 'P0001', 'bad_time_zone', 'and WET');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => 'EST') $$, 'P0001', 'bad_time_zone',
  'and EST, which Postgres would read right: every name that is also an abbreviation goes, but UTC and GMT');
select lives_ok($$ select public.leave_challenge(pg_temp.start('days', (now() at time zone 'UTC')::date, array['ben'], zone => 'UTC')) $$,
  'UTC is a zone, as emulators send it (started, then cancelled)');
select lives_ok($$ select public.leave_challenge(pg_temp.start('days', (now() at time zone 'GMT')::date, array['ben'], zone => 'GMT')) $$, 'and GMT');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => '') $$, 'P0001', 'bad_time_zone', 'and an empty one');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], zone => null) $$, 'P0001', 'bad_time_zone', 'and none');
select throws_ok($$ select pg_temp.start('days', pg_temp.today() - 1, array['ben']) $$, 'P0001', 'bad_start_date', 'a start date in the past is refused');
select throws_ok($$ select pg_temp.start('days', pg_temp.today() + 31, array['ben']) $$, 'P0001', 'bad_start_date', 'and one more than 30 days ahead');
select throws_ok($$ select pg_temp.start('days', null, array['ben']) $$, 'P0001', 'bad_start_date', 'and none');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], weeks => 3) $$, '23514', null, 'a length of 3 weeks is refused');
select throws_ok($$ select pg_temp.start('race', pg_temp.today(), array['ben']) $$, '23514', null, 'a kind that does not exist is refused');
select throws_ok($$ select pg_temp.start('strength', pg_temp.today(), array['ben']) $$, '23514', null, 'strength gain without a lift is refused');
select throws_ok($$ select pg_temp.start('strength', pg_temp.today(), array['ben'], exercise => 'deadlift') $$, 'P0001', 'unknown_lift',
  'strength gain on a lift the starter has no lifts row of is refused');
select throws_ok($$ select public.start_challenge('strength', pg_temp.today(), 1, 'America/Los_Angeles', array[md5('ben')::uuid], 'bench', 'Squat') $$,
  '42883', null, 'the caller cannot name the lift, so members cannot consent to one lift and be scored on another');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben'], exercise => 'squat') $$, '23514', null,
  'days lifted with a lift is refused');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array[]::text[]) $$, 'P0001', 'no_invites', 'a challenge with no one invited is refused');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ada']) $$, 'P0001', 'no_invites', 'inviting only yourself is inviting no one');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['ben', 'sam']) $$, 'P0001', 'not_a_friend', 'a stranger cannot be invited');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['pat']) $$, 'P0001', 'not_a_friend', 'nor someone whose request is pending');
select throws_ok($$ select pg_temp.start('days', pg_temp.today(), array['quinn']) $$, 'P0001', 'not_a_friend', 'nor someone who has not accepted yours');
select throws_ok($$ select public.start_challenge('days', pg_temp.today(), 1, 'America/Los_Angeles', array(select gen_random_uuid() from generate_series(1, 20))) $$,
  'P0001', 'too_many_members', '20 invited, 21 members with the starter, is refused');
select results_eq($$ select count(*)::int from public.my_challenges() $$, array[0], 'nothing refused was kept');

-- The start date is today or later in the challenge's own zone, wherever the server's day is.
select lives_ok($$ select pg_temp.keep('kiritimati', pg_temp.start('days', (now() at time zone 'Pacific/Kiritimati')::date, array['ben'], zone => 'Pacific/Kiritimati')) $$,
  'a challenge can start today at UTC+14');
select lives_ok($$ select pg_temp.keep('pago', pg_temp.start('days', (now() at time zone 'Pacific/Pago_Pago')::date, array['ben'], zone => 'Pacific/Pago_Pago')) $$,
  'and today at UTC-11, a day behind');
select results_eq($$ select starts_at, ends_at from public.my_challenges() where id = pg_temp.id('pago') $$,
  $$ select ((now() at time zone 'Pacific/Pago_Pago')::date)::timestamp at time zone 'Pacific/Pago_Pago',
            ((now() at time zone 'Pacific/Pago_Pago')::date + 7)::timestamp at time zone 'Pacific/Pago_Pago' $$,
  'it runs from midnight starting its date to midnight ending its seventh day, in its zone');
select lives_ok($$ select pg_temp.keep('far', pg_temp.start('days', pg_temp.today() + 30, array['ben', 'ben', 'ada', null])) $$,
  'a start 30 days ahead is allowed; a repeated name, the starter and a null in the invites are dropped');
select results_eq($$ select members, state from public.my_challenges() where id = pg_temp.id('far') $$, $$ values (1, 'upcoming') $$,
  'the starter is its one member so far');
reset role;
select results_eq($$ select user_id, status from private.challenge_members where challenge_id = pg_temp.id('far') order by status $$,
  $$ values (md5('ben')::uuid, 'invited'), (md5('ada')::uuid, 'joined') $$, 'ben is invited once');


-- Inviting, joining, and what each side reads before and after.
select pg_temp.login('ada');
select lives_ok($$ select pg_temp.keep('soon', pg_temp.start('days', pg_temp.today() + 3, array['ben', 'rae'])) $$, 'owner starts a challenge with two friends');
select results_eq($$ select starter_name, started_by_me, kind, exercise, name, starts_on, weeks, time_zone, members, state from public.my_challenges() where id = pg_temp.id('soon') $$,
  $$ values ('Ada', true, 'days', null::text, null::text, pg_temp.today() + 3, 1, 'America/Los_Angeles', 1, 'upcoming') $$, 'the starter sees it upcoming');

select pg_temp.login('ben');
select results_eq($$ select starter_name, started_by_me, kind, starts_on, weeks, members, state from public.my_challenges() where id = pg_temp.id('soon') $$,
  $$ values ('Ada', false, 'days', pg_temp.today() + 3, 1, 1, 'invited') $$,
  'an invitee reads the starter''s name, the kind, the dates and how many have joined');
select is_empty($$ select * from public.challenge_board(pg_temp.id('soon')) $$, 'an invitee reads no one''s name or score');
select pg_temp.login('sam');
select is(pg_temp.state(pg_temp.id('soon')), null, 'a stranger does not see it');
select is_empty($$ select * from public.challenge_board(pg_temp.id('soon')) $$, 'nor its board');
select throws_ok($$ select public.join_challenge(pg_temp.id('soon')) $$, 'P0001', 'not_invited', 'nor can they join it');
select lives_ok($$ select public.leave_challenge(pg_temp.id('soon')) $$, 'leaving one they are not in does nothing');
select is(pg_temp.exists(pg_temp.id('soon')), true, 'it is still there');

select pg_temp.login('ben');
select lives_ok($$ select public.join_challenge(pg_temp.id('soon')) $$, 'an invitee joins');
select lives_ok($$ select public.join_challenge(pg_temp.id('soon')) $$, 'joining again does nothing');
select results_eq($$ select members, state from public.my_challenges() where id = pg_temp.id('soon') $$, $$ values (2, 'upcoming') $$, 'and sees it upcoming, with two in');
select results_eq($$ select * from pg_temp.board(pg_temp.id('soon')) $$, $$ values ('Ada', 0::numeric, 1, false), ('Ben', 0::numeric, 1, true) $$,
  'members read the board before the start: no days yet, tied');
select pg_temp.login('rae');
select lives_ok($$ select public.join_challenge(pg_temp.id('soon')) $$, 'a second invitee joins');
select pg_temp.login('ben');
select results_eq($$ select who from pg_temp.board(pg_temp.id('soon')) $$, array['Ada', 'Ben', 'Rae'],
  'a member reads the name of a member who is not their friend');
select is_empty($$ select * from public.lifts where user_id = md5('rae')::uuid $$, 'but none of their lifts');
select is_empty($$ select * from public.profiles where user_id = md5('rae')::uuid $$, 'nor their profile');

-- Leaving before joining closes: gone. The starter leaving then cancels it for everyone.
select pg_temp.login('rae');
select lives_ok($$ select public.leave_challenge(pg_temp.id('soon')) $$, 'a member leaves before the start');
select is(pg_temp.status(pg_temp.id('soon'), 'rae'), null, 'their row is gone');
select is(pg_temp.state(pg_temp.id('soon')), null, 'it is off their list');
select throws_ok($$ select public.join_challenge(pg_temp.id('soon')) $$, 'P0001', 'not_invited', 'and they cannot join it again');
select pg_temp.login('ben');
select results_eq($$ select who from pg_temp.board(pg_temp.id('soon')) $$, array['Ada', 'Ben'], 'and off the board');
select lives_ok($$ select public.leave_challenge(pg_temp.id('far')) $$, 'an invitee declines');
select is(pg_temp.status(pg_temp.id('far'), 'ben'), null, 'the invite is gone');
select pg_temp.login('ada');
select results_eq($$ select members, state from public.my_challenges() where id = pg_temp.id('far') $$, $$ values (1, 'upcoming') $$,
  'the starter''s challenge stays, with no one invited');
select lives_ok($$ select public.leave_challenge(pg_temp.id('soon')) $$, 'the starter cancels before the start');
select is(pg_temp.exists(pg_temp.id('soon')), false, 'the challenge is gone');
select pg_temp.login('ben');
select is(pg_temp.state(pg_temp.id('soon')), null, 'for every member');


-- Joining closes at midnight ending the start date. Until then the challenge is running and invitees can join.
select pg_temp.login('ada');
select lives_ok($$ select pg_temp.keep('today', pg_temp.start('strength', pg_temp.today(), array['ben'], 2, 'squat')) $$,
  'a strength gain challenge starting today');
select results_eq($$ select kind, exercise, name, weeks, state from public.my_challenges() where id = pg_temp.id('today') $$,
  $$ values ('strength', 'squat', 'Squat', 2, 'running') $$, 'it is running from midnight this morning, named as the starter''s lifts name it');
select pg_temp.keep('bench', pg_temp.start('strength', pg_temp.today() + 1, array['ben'], exercise => 'bench'));
select results_eq($$ select name from public.my_challenges() where id = pg_temp.id('bench') $$, array['Bench press'], 'another lift takes that lift''s name');
select lives_ok($$ select public.leave_challenge(pg_temp.id('bench')) $$, 'cancelled again');
select results_eq($$ select joins_close from public.my_challenges() where id = pg_temp.id('today') $$,
  $$ select (pg_temp.today() + 1)::timestamp at time zone 'America/Los_Angeles' $$, 'joining closes at midnight tonight');
select pg_temp.login('ben');
select is(pg_temp.state(pg_temp.id('today')), 'invited', 'the invite is open all day');
select lives_ok($$ select public.join_challenge(pg_temp.id('today')) $$, 'and joining works on the start date');
select is(pg_temp.state(pg_temp.id('today')), 'running', 'the member sees it running');

-- After joining closes.
select pg_temp.keep('alone', pg_temp.made('ada', 'days', pg_temp.today() - 3, 1, array['ada'], array['ben']));
select pg_temp.keep('running', pg_temp.made('ada', 'days', pg_temp.today() - 2, 1, array['ada', 'ben']));
select pg_temp.keep('ended', pg_temp.made('ada', 'days', pg_temp.today() - 10, 1, array['ada', 'ben']));
select pg_temp.keep('old', pg_temp.made('ada', 'days', pg_temp.today() - 40, 1, array['ada', 'ben']));
select pg_temp.keep('pair', pg_temp.made('f03', 'days', pg_temp.today() - 2, 1, array['f03', 'f04']));
select pg_temp.login('ben');
select is(pg_temp.state(pg_temp.id('alone')), null, 'an invite not answered by the end of the start date has lapsed: it is not listed');
select throws_ok($$ select public.join_challenge(pg_temp.id('alone')) $$, 'P0001', 'joining_closed', 'and joining it is refused');
select is(pg_temp.state(pg_temp.id('running')), 'running', 'a member sees a running challenge');
select is(pg_temp.state(pg_temp.id('ended')), 'ended', 'and an ended one');
select is(pg_temp.state(pg_temp.id('old')), null, 'but not one that ended more than 30 days ago');
select is(pg_temp.exists(pg_temp.id('old')), true, 'which is still stored until its starter starts another');
select pg_temp.login('ada');
select is(pg_temp.state(pg_temp.id('alone')), 'called_off', 'too few: with only the starter in when joining closed, it is called off');

-- Leaving after joining closes: off the board and off the list, but still counted as having started.
select pg_temp.login('ben');
select lives_ok($$ select public.leave_challenge(pg_temp.id('running')) $$, 'a member leaves a running challenge');
select is(pg_temp.status(pg_temp.id('running'), 'ben'), 'left', 'they are kept as left');
select is(pg_temp.state(pg_temp.id('running')), null, 'it is off their list');
select is_empty($$ select * from public.challenge_board(pg_temp.id('running')) $$, 'they read its board no more');
select throws_ok($$ select public.join_challenge(pg_temp.id('running')) $$, 'P0001', 'joining_closed', 'and cannot join again');
select lives_ok($$ select public.leave_challenge(pg_temp.id('running')) $$, 'leaving twice does nothing');
select is(pg_temp.status(pg_temp.id('running'), 'ben'), 'left', 'still left');
select lives_ok($$ select public.leave_challenge(pg_temp.id('alone')) $$, 'leaving a lapsed invite removes it');
select is(pg_temp.status(pg_temp.id('alone'), 'ben'), null, 'gone');
select pg_temp.login('ada');
select results_eq($$ select members, state from public.my_challenges() where id = pg_temp.id('running') $$, $$ values (1, 'running') $$,
  'for the one left in it, it runs on: it started with two');
select results_eq($$ select * from pg_temp.board(pg_temp.id('running')) $$, $$ values ('Ada', 0::numeric, 1, true) $$, 'the one who left is not on the board');
select lives_ok($$ select public.leave_challenge(pg_temp.id('alone')) $$, 'the starter leaves a called-off challenge after the start');
select is(pg_temp.status(pg_temp.id('alone'), 'ada'), 'left', 'which keeps them as left, as anyone');
select is(pg_temp.exists(pg_temp.id('alone')), true, 'and keeps the challenge');


-- Limits: 20 members, and 10 challenges per user that have not ended.
select lives_ok($$ select pg_temp.keep('full', pg_temp.start('days', pg_temp.today() + 1, array(select format('f%s', lpad(i::text, 2, '0')) from generate_series(1, 19) as i))) $$,
  '19 invited, 20 members with the starter, is allowed');
select is(pg_temp.exists(pg_temp.id('old')), false, 'starting it deleted the challenge that ended more than 30 days ago');
select is(pg_temp.exists(pg_temp.id('ended')), true, 'but not the one that ended 3 days ago');
select is(pg_temp.open('ada'), 6, 'ada is in 6 that have not ended: not the called-off, the ended or the old one');
select lives_ok($$ select pg_temp.start('days', pg_temp.today() + 2, array['ben']) from generate_series(1, 4) $$, 'four more make 10');
select throws_ok($$ select pg_temp.start('days', pg_temp.today() + 2, array['ben']) $$, 'P0001', 'too_many_challenges', 'the 11th is refused');
select pg_temp.login('ben');
select lives_ok($$ select pg_temp.keep('bens', pg_temp.start('days', pg_temp.today() + 2, array['ada'])) $$, 'a friend invites someone in 10 already');
select pg_temp.login('ada');
select is(pg_temp.state(pg_temp.id('bens')), 'invited', 'the invite arrives');
select throws_ok($$ select public.join_challenge(pg_temp.id('bens')) $$, 'P0001', 'too_many_challenges', 'but joining it is refused');
select lives_ok($$ select public.leave_challenge(pg_temp.id('far')) $$, 'cancelling one makes room');
select lives_ok($$ select public.join_challenge(pg_temp.id('bens')) $$, 'and then joining works');

-- 30 kept per starter, whatever their state. One no one joins is called off at midnight and frees its
-- place among the 10, so without this a starter could hop from zone to zone and keep thousands.
select pg_temp.made('f05', 'days', pg_temp.today() - 2, 1, array['f05']) from generate_series(1, 29);
select pg_temp.made('f05', 'days', pg_temp.today() - 60, 1, array['f05']);
select pg_temp.login('f05');
select is(pg_temp.open('f05'), 0, 'f05 keeps 30 challenges, none of them open: 29 called off and one ended long ago');
select lives_ok($$ select pg_temp.start('days', pg_temp.today() + 1, array['ada']) $$, 'f05 starts another: the old one goes first, so it is the 30th');
select throws_ok($$ select pg_temp.start('days', pg_temp.today() + 1, array['ada']) $$, 'P0001', 'too_many_started', 'a 31st is refused');
select is(pg_temp.open('f05'), 1, 'though only one of the 30 has not ended');
select pg_temp.login('ada');



-- Days lifted: the days in the challenge's zone with a lifts row. Fixed dates: the board reads only lifts and dates.
select pg_temp.keep('days', pg_temp.made('ada', 'days', '2026-10-05', 1, array['ada', 'ben', 'rae'], array['zoe']));
-- Two sessions on one day are one day. A minute before and after midnight are two.
select pg_temp.trained('ada', '2026-10-05T08:00:00-07:00');
select pg_temp.trained('ada', '2026-10-05T19:00:00-07:00');
select pg_temp.trained('ada', '2026-10-06T23:59:00-07:00');
select pg_temp.trained('ada', '2026-10-07T00:01:00-07:00');
-- Uploaded in UTC, both on 7 October there; in the challenge's zone, the 6th and the 7th.
select pg_temp.trained('ben', '2026-10-07T06:30:00Z');
select pg_temp.trained('ben', '2026-10-07T07:01:00Z');
select pg_temp.trained('ben', '2026-10-08T12:00:00-07:00');
-- The first minute counts; the minute before it and the midnight ending the last day do not.
select pg_temp.trained('rae', '2026-10-04T23:59:00-07:00');
select pg_temp.trained('rae', '2026-10-05T00:00:00-07:00');
select pg_temp.trained('rae', '2026-10-12T00:00:00-07:00');
select pg_temp.login('ben');
select results_eq($$ select * from pg_temp.board(pg_temp.id('days')) $$,
  $$ values ('Ada', 3::numeric, 1, false), ('Ben', 3::numeric, 1, true), ('Rae', 1::numeric, 3, false) $$,
  'days lifted: two sessions a day count once, days split at midnight in the challenge''s zone, ties share a place');
select pg_temp.login('zoe');
select is_empty($$ select * from public.challenge_board(pg_temp.id('days')) $$, 'an invite never answered reads no board');

-- A week across the end of daylight saving time, on 1 November 2026 in Los Angeles: 7 days and an hour.
select pg_temp.keep('dst', pg_temp.made('zoe', 'days', '2026-11-01', 1, array['zoe', 'f06']));
reset role;
select results_eq($$ select starts_at, ends_at, ends_at - starts_at from private.challenges where id = pg_temp.id('dst') $$,
  $$ values ('2026-11-01T00:00:00-07:00'::timestamptz, '2026-11-08T00:00:00-08:00'::timestamptz, interval '7 days 01:00') $$,
  'a week across the change runs from midnight in summer time to midnight in standard time');
-- The first half hour, still in summer time, and the last, in standard time, count; the midnight ending it does not.
select pg_temp.trained('zoe', '2026-11-01T00:30:00-07:00');
select pg_temp.trained('zoe', '2026-11-07T23:30:00-08:00');
select pg_temp.trained('zoe', '2026-11-08T00:00:00-08:00');
-- In UTC: 23:59 on 31 October in summer time, before it; 23:30 on 7 November in standard time, its last day.
select pg_temp.trained('f06', '2026-11-01T06:59:00Z');
select pg_temp.trained('f06', '2026-11-08T07:30:00Z');
select pg_temp.login('zoe');
select results_eq($$ select * from pg_temp.board(pg_temp.id('dst')) $$, $$ values ('Zoe', 2::numeric, 1, true), ('F06', 1::numeric, 2, false) $$,
  'days across the change are counted midnight to midnight in the zone');

-- Strength gain: the percent rise of the best e1rm_lb on the lift during the challenge over the baseline.
select pg_temp.keep('strength', pg_temp.made('ada', 'strength', '2026-10-05', 2,
  array['ada', 'ben', 'rae', 'zoe', 'sam', 'pat', 'quinn', 'f01', 'f02'], exercise => 'squat', name => 'Squat'));
-- ada: baseline 220, the best of the 14 days before (not the last, 200, nor the older 300). Best during 231, at the first minute: +5.0%.
select pg_temp.trained('ada', '2026-08-01T12:00:00-07:00', 300, 'squat');
select pg_temp.trained('ada', '2026-09-25T12:00:00-07:00', 220, 'squat');
select pg_temp.trained('ada', '2026-10-01T12:00:00-07:00', 200, 'squat');
select pg_temp.trained('ada', '2026-10-05T00:00:00-07:00', 231, 'squat');
select pg_temp.trained('ada', '2026-10-06T12:00:00-07:00', 999, 'bench');
-- ben: nothing in the 14 days, so the last session before: 180, not the older and higher 250. Best during 189, +5.0%.
-- The midnight ending the last day is after the end.
select pg_temp.trained('ben', '2026-07-01T12:00:00-07:00', 250, 'squat');
select pg_temp.trained('ben', '2026-08-01T12:00:00-07:00', 180, 'squat');
select pg_temp.trained('ben', '2026-10-12T10:00:00-07:00', 189, 'squat');
select pg_temp.trained('ben', '2026-10-19T00:00:00-07:00', 500, 'squat');
-- zoe: the window opens at midnight 14 days before (200 counts; 400 a minute earlier does not). Best during 202, +1.0%.
select pg_temp.trained('zoe', '2026-09-20T23:59:00-07:00', 400, 'squat');
select pg_temp.trained('zoe', '2026-09-21T00:00:00-07:00', 200, 'squat');
select pg_temp.trained('zoe', '2026-09-30T12:00:00-07:00', 190, 'squat');
select pg_temp.trained('zoe', '2026-10-13T12:00:00-07:00', 202, 'squat');
-- rae: a baseline and no session yet, 0%. sam: weaker than the baseline, -5.0%, below rae.
select pg_temp.trained('rae', '2026-09-30T12:00:00-07:00', 200, 'squat');
select pg_temp.trained('sam', '2026-09-30T12:00:00-07:00', 200, 'squat');
select pg_temp.trained('sam', '2026-10-14T12:00:00-07:00', 190, 'squat');
-- No baseline: pat never did the lift before (bench only), quinn's is 0, f01's negative, f02 never logged anything.
select pg_temp.trained('pat', '2026-10-01T12:00:00-07:00', 100, 'bench');
select pg_temp.trained('pat', '2026-10-15T12:00:00-07:00', 150, 'squat');
select pg_temp.trained('quinn', '2026-10-01T12:00:00-07:00', 0, 'squat');
select pg_temp.trained('quinn', '2026-10-16T12:00:00-07:00', 100, 'squat');
select pg_temp.trained('f01', '2026-10-01T12:00:00-07:00', -5, 'squat');
select pg_temp.trained('f01', '2026-10-16T12:00:00-07:00', 100, 'squat');
select pg_temp.login('ada');
select results_eq($$ select * from pg_temp.board(pg_temp.id('strength')) $$,
  $$ values ('Ada', 5.0, 1, true), ('Ben', 5.0, 1, false), ('Zoe', 1.0, 3, false), ('Rae', 0.0, 4, false), ('Sam', -5.0, 5, false),
    ('F01', null::numeric, null::int, false), ('F02', null, null, false), ('Pat', null, null, false), ('Quinn', null, null, false) $$,
  'strength gain: baselines from the 14 days before or the last session, 0% before a session, no place without a baseline above 0');
select results_eq($$ select score::text from pg_temp.board(pg_temp.id('strength')) where who = 'Zoe' $$, array['1.0'], 'scores have one decimal');
select pg_temp.login('ben');
select results_eq($$ select who, score from pg_temp.board(pg_temp.id('strength')) where who in ('Rae', 'Zoe') $$, $$ values ('Zoe', 1.0), ('Rae', 0.0) $$,
  'a member reads the names and scores of members who are not their friends');
select is_empty($$ select * from public.lifts where user_id = md5('zoe')::uuid $$, 'never their lifts');


-- Removing a friend does not remove them from a challenge they joined. It stops new invites, and an invite
-- not answered yet is good only while the invitee and the starter are friends.
select pg_temp.keep('trio', pg_temp.made('ada', 'days', pg_temp.today() + 1, 1, array['ada', 'ben'], array['rae']));
select pg_temp.login('rae');
select is(pg_temp.state(pg_temp.id('trio')), 'invited', 'rae is invited to ada''s challenge, which ben has joined');
select pg_temp.login('ada');
delete from public.friendships where requester = md5('rae')::uuid and addressee = md5('ada')::uuid;
select pg_temp.login('rae');
select is(pg_temp.state(pg_temp.id('trio')), null, 'once ada removes rae, the invite is not listed');
select throws_ok($$ select public.join_challenge(pg_temp.id('trio')) $$, 'P0001', 'not_invited', 'and cannot be joined');
select pg_temp.login('ben');
select is(pg_temp.state(pg_temp.id('trio')), 'upcoming', 'ben, who joined, is still in it');
reset role;
insert into public.friendships (requester, addressee, status) values (md5('rae')::uuid, md5('ada')::uuid, 'accepted');
select pg_temp.login('rae');
select is(pg_temp.state(pg_temp.id('trio')), 'invited', 'friends again before joining closes, the invite is back');
reset role;
delete from public.friendships where requester = md5('rae')::uuid and addressee = md5('ada')::uuid;
select pg_temp.login('rae');
select results_eq($$ select who from pg_temp.board(pg_temp.id('days')) $$, array['Ada', 'Ben', 'Rae'], 'a removed friend stays on the board');
select pg_temp.login('ada');
select throws_ok($$ select pg_temp.start('days', pg_temp.today() + 1, array['rae']) $$, 'P0001', 'not_a_friend', 'and can no longer be invited');
select pg_temp.login('ben');
select lives_ok($$ select pg_temp.keep('bens2', pg_temp.start('days', pg_temp.today() + 1, array['ada'])) $$, 'a challenge rae is not in');
select pg_temp.login('rae');
select is(pg_temp.state(pg_temp.id('bens2')), null, 'a removed friend sees nothing of a challenge they are not in');
select is_empty($$ select * from public.challenge_board(pg_temp.id('bens2')) $$, 'nor its board');


-- delete_backup: the member's lifts go, so their score drops to what is left.
select pg_temp.login('ben');
select lives_ok($$ select public.delete_backup() $$, 'a member deletes their backup');
select results_eq($$ select * from pg_temp.board(pg_temp.id('days')) $$,
  $$ values ('Ada', 3::numeric, 1, false), ('Rae', 1::numeric, 2, false), ('Ben', 0::numeric, 3, true) $$, 'their days are gone');
select results_eq($$ select who, score, place from pg_temp.board(pg_temp.id('strength')) where who = 'Ben' $$,
  $$ values ('Ben', null::numeric, null::int) $$, 'and their baseline with them');
select pg_temp.login('ada');
select lives_ok($$ select public.delete_backup() $$, 'the starter deletes their backup');
select is(pg_temp.exists(pg_temp.id('days')), true, 'which keeps their challenges');

-- delete_account: a member's rows go; a starter's challenges go for everyone.
select pg_temp.login('rae');
select lives_ok($$ select public.delete_account() $$, 'a member deletes their account');
select pg_temp.login('ben');
select results_eq($$ select who from pg_temp.board(pg_temp.id('days')) $$, array['Ada', 'Ben'], 'they are off the board');
select pg_temp.login('f04');
select lives_ok($$ select public.delete_account() $$, 'one of a running pair deletes their account');
select pg_temp.login('f03');
select is(pg_temp.state(pg_temp.id('pair')), 'called_off', 'which leaves one who started: called off, unlike when someone leaves');
select pg_temp.login('ada');
select lives_ok($$ select public.delete_account() $$, 'the starter deletes their account');
reset role;
select results_eq($$ select (select count(*) from private.challenges where starter = md5('ada')::uuid)::int,
  (select count(*) from private.challenge_members where user_id = md5('ada')::uuid)::int $$,
  $$ values (0, 0) $$, 'nothing of theirs is left in either table');
select results_eq($$ select count(*)::int from private.challenge_members where user_id = md5('rae')::uuid $$, array[0], 'nor of the member''s');
select pg_temp.login('ben');
select is(pg_temp.state(pg_temp.id('days')), null, 'the challenges they started are gone for every member');
select results_eq($$ select members, state from public.my_challenges() where id = pg_temp.id('bens') $$, $$ values (1, 'upcoming') $$,
  'one they had joined stays, without them');

-- Every zone id start_challenge accepts reads, in AT TIME ZONE, as the zone itself: the same instant as
-- with the zone set for the session, which never takes an abbreviation, in winter and in summer.
create function pg_temp.misread() returns setof text language plpgsql as $$
declare
  was text := current_setting('timezone');
  z text;
  d timestamp;
begin
  for z in select n.name from pg_catalog.pg_timezone_names n where not private.zone_refused(n.name) loop
    foreach d in array array[timestamp '2026-01-15 00:00', timestamp '2026-07-15 00:00'] loop
      perform set_config('timezone', z, true);
      if d::timestamptz <> d at time zone z then
        return next z;
      end if;
    end loop;
  end loop;
  perform set_config('timezone', was, true);
end
$$;
reset role;
select ok((select count(*) from pg_catalog.pg_timezone_names n where not private.zone_refused(n.name)) > 500, 'the sweep covers the zones, over 500');
select is_empty($$ select * from pg_temp.misread() $$, 'every zone accepted reads as itself, winter and summer');

select * from finish();
rollback;
