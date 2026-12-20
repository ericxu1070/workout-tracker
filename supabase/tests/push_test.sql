begin;
\ir fixture.psql
select no_plan();

create function pg_temp.code(who text) returns text language sql stable security definer as $$
  select code from public.friend_codes where user_id = pg_temp.uid(who)
$$;
create function pg_temp.tokens(who text) returns text[] language sql stable security definer as $$
  select coalesce(array_agg(token order by token), '{}') from public.push_tokens where user_id = pg_temp.uid(who)
$$;
create function pg_temp.sorted(pushes jsonb) returns jsonb language sql immutable as $$
  select coalesce(jsonb_agg(e order by e ->> 'type', e ->> 'to'), '[]') from jsonb_array_elements(pushes) as e
$$;
create temp table every_push (push jsonb not null);
create function pg_temp.taken() returns jsonb language plpgsql security definer as $$
declare
  got jsonb;
begin
  select pg_temp.sorted(coalesce(jsonb_agg(e), '[]')) into got
  from net.http_request_queue q, jsonb_array_elements(convert_from(q.body, 'utf8')::jsonb -> 'pushes') as e;
  insert into every_push select e from jsonb_array_elements(got) as e;
  delete from net.http_request_queue;
  return got;
end
$$;
create function pg_temp.requests() returns table (url text, secret text, n int) language sql stable security definer as $$
  select q.url, q.headers ->> 'x-push-secret', jsonb_array_length(convert_from(q.body, 'utf8')::jsonb -> 'pushes') from net.http_request_queue q order by q.id
$$;
create function pg_temp.push(type text, too text, extra jsonb) returns jsonb language sql immutable as $$
  select jsonb_build_object('type', type, 'to', pg_temp.uid(too)) || extra
$$;
create function pg_temp.made(starter text, starts_on date, joined text[], invited text[] default '{}') returns uuid language plpgsql security definer as $$
declare
  made uuid;
begin
  insert into private.challenges (starter, kind, starts_on, weeks, time_zone)
  values (pg_temp.uid(starter), 'days', starts_on, 1, 'America/Los_Angeles') returning id into made;
  insert into private.challenge_members (challenge_id, user_id, status)
  select made, pg_temp.uid(w), 'joined' from unnest(joined) as w union all select made, pg_temp.uid(w), 'invited' from unnest(invited) as w;
  return made;
end
$$;
create function pg_temp.trained(who text, at timestamptz) returns void language sql security definer as $$
  insert into public.lifts (user_id, session_id, exercise, name, started_at, duration_sec, top_weight_lb, top_reps, set_count, e1rm_lb)
  values (pg_temp.uid(who), gen_random_uuid()::text, 'row', 'Row', at, 3000, 225, 3, 5, 248)
$$;
create function pg_temp.pushed_end(c uuid) returns boolean language sql stable security definer as $$
  select end_pushed from private.challenges where id = c
$$;
delete from net.http_request_queue;


select pg_temp.logout();
select throws_ok($$ insert into public.push_tokens (token) values ('t-anon') $$, '42501', null, 'signed out: cannot store a token');
select throws_ok($$ select token from public.push_tokens $$, '42501', null, 'signed out: cannot read tokens');
select throws_ok($$ delete from public.push_tokens $$, '42501', null, 'signed out: cannot delete tokens');

select pg_temp.login('ada');
select throws_ok($$ select private.push('[]') $$, '42501', null, 'signed in: cannot hand the push function a job');
select lives_ok($$ insert into public.push_tokens (token) values ('ada-phone') $$, 'the owner stores a token');
select lives_ok($$ insert into public.push_tokens (token) values ('ada-phone') $$, 'storing the same token again succeeds');
select is(pg_temp.tokens('ada'), array['ada-phone'], 'and keeps one row');
select results_eq($$ select token from public.push_tokens $$, array['ada-phone'], 'the owner reads their own token');
select throws_ok($$ insert into public.push_tokens (token, user_id) values ('planted', md5('ben')::uuid) $$, '42501', null,
  'no one stores a token under someone else');
select throws_ok($$ select user_id from public.push_tokens $$, '42501', null, 'not even the owner reads user_id');
select throws_ok($$ insert into public.push_tokens (token) values ('bad token') $$, '23514', null, 'a token is one word of token characters');
select throws_ok($$ insert into public.push_tokens (token) values (repeat('a', 4097)) $$, '23514', null, 'a token is at most 4096 characters');

select pg_temp.login('ben');
select is_empty($$ select token from public.push_tokens $$, 'a friend reads none of the owner''s tokens');
select lives_ok($$ delete from public.push_tokens where token = 'ada-phone' $$, 'a delete of someone else''s token runs');
select is(pg_temp.tokens('ada'), array['ada-phone'], 'and deletes nothing');
select throws_ok($$ insert into public.push_tokens (token) values ('ada-phone') $$, '23505', null, 'another account cannot take a stored token');
select is(pg_temp.tokens('ben'), '{}'::text[], 'so it stores nothing');
select is(pg_temp.tokens('ada'), array['ada-phone'], 'and the owner keeps it');
reset role;
select throws_ok($$ insert into public.push_tokens (token, user_id) values ('ada-phone', md5('ben')::uuid) $$, '23505', null, 'nor can an insert that skips row security');
select is(pg_temp.tokens('ada'), array['ada-phone'], 'the owner still keeps it');

select pg_temp.login('ada');
select lives_ok($$ insert into public.push_tokens (token) values ('ada-old') $$, 'a first phone');
reset role;
update public.push_tokens set created_at = now() - interval '1 day' where token = 'ada-old';
select pg_temp.login('ada');
select lives_ok($$ insert into public.push_tokens (token) select 'ada-' || i from generate_series(1, 10) as i $$, 'ten more phones');
select is(cardinality(pg_temp.tokens('ada')), 10, 'a user keeps 10 tokens');
select ok(not ('ada-old' = any(pg_temp.tokens('ada'))), 'the oldest goes');
select lives_ok($$ delete from public.push_tokens where token = 'ada-1' $$, 'the owner deletes a token');
select ok(not ('ada-1' = any(pg_temp.tokens('ada'))), 'and it is gone');

reset role;
delete from public.push_tokens;
insert into public.push_tokens (user_id, token)
select pg_temp.uid(who), who || '-phone' from unnest(array['ada', 'ben', 'pat', 'rae', 'sam']) as who;


select pg_temp.login('sam');
select is(public.request_friend(pg_temp.code('ada')), 'requested', 'push off: a request goes through');
select is(pg_temp.taken(), '[]'::jsonb, 'and nothing is sent until the vault holds push_url and push_secret');
select pg_temp.login('ada');
select lives_ok($$ delete from public.friendships where requester = md5('sam')::uuid $$, 'declined');
reset role;
select vault.create_secret('http://push.test/functions/v1/push', 'push_url');
select vault.create_secret('s3cret', 'push_secret');
delete from net.http_request_queue;

select pg_temp.login('sam');
select is(public.request_friend(pg_temp.code('ada')), 'requested', 'a request');
select results_eq($$ select * from pg_temp.requests() $$, $$ values ('http://push.test/functions/v1/push', 's3cret', 1) $$,
  'is one request to the function, with the shared secret');
select is(pg_temp.taken(), jsonb_build_array(pg_temp.push('friend_request', 'ada', jsonb_build_object('user', pg_temp.uid('sam'), 'name', 'Sam'))),
  'the addressee hears the requester''s name, and no one else hears anything');
select is(public.request_friend(pg_temp.code('ada')), 'requested', 'the same request again');
select is(pg_temp.taken(), '[]'::jsonb, 'sends nothing');

select is(public.request_friend(pg_temp.code('quinn')), 'requested', 'a request to someone with no token');
select is(pg_temp.taken(), '[]'::jsonb, 'sends nothing');

select pg_temp.login('ada');
select lives_ok($$ update public.friendships set status = 'accepted' where requester = md5('pat')::uuid and addressee = md5('ada')::uuid $$, 'ada accepts pat');
select is(pg_temp.taken(), jsonb_build_array(pg_temp.push('friend_accepted', 'pat', jsonb_build_object('user', pg_temp.uid('ada'), 'name', 'Ada'))),
  'the requester hears the addressee''s name');

select pg_temp.login('quinn');
select is(public.request_friend(pg_temp.code('ada')), 'friends', 'quinn answers ada''s request with a request of their own');
select is(pg_temp.taken(), jsonb_build_array(pg_temp.push('friend_accepted', 'ada', jsonb_build_object('user', pg_temp.uid('quinn'), 'name', 'Quinn'))),
  'which accepts it: ada, who asked, hears it');

select pg_temp.login('ada');
select lives_ok($$ delete from public.friendships where requester = md5('rae')::uuid $$, 'removing a friend');
select is(pg_temp.taken(), '[]'::jsonb, 'sends nothing');
reset role;
insert into public.friendships (requester, addressee, status) values (pg_temp.uid('rae'), pg_temp.uid('ada'), 'accepted');
delete from net.http_request_queue;


select pg_temp.login('ada');
create temp table kept as select public.start_challenge('days', (now() at time zone 'America/Los_Angeles')::date, 1, 'America/Los_Angeles',
  array[pg_temp.uid('ben'), pg_temp.uid('rae'), pg_temp.uid('quinn')]) as id;
select is(pg_temp.taken(), pg_temp.sorted(jsonb_build_array(
    pg_temp.push('challenge_invite', 'ben', jsonb_build_object('challenge', (select id from kept), 'name', 'Ada')),
    pg_temp.push('challenge_invite', 'rae', jsonb_build_object('challenge', (select id from kept), 'name', 'Ada')))),
  'a new challenge: each invitee with a token hears the starter''s name, and the starter hears nothing');

select pg_temp.login('ben');
select lives_ok($$ select public.join_challenge((select id from kept)) $$, 'ben joins');
select is(pg_temp.taken(), jsonb_build_array(pg_temp.push('challenge_joined', 'ada', jsonb_build_object('challenge', (select id from kept), 'name', 'Ben', 'mine', true))),
  'the starter hears it; invitees not yet in hear nothing');
select lives_ok($$ select public.join_challenge((select id from kept)) $$, 'ben joins again');
select is(pg_temp.taken(), '[]'::jsonb, 'sends nothing');

select pg_temp.login('rae');
select lives_ok($$ select public.join_challenge((select id from kept)) $$, 'rae joins');
select is(pg_temp.taken(), pg_temp.sorted(jsonb_build_array(
    pg_temp.push('challenge_joined', 'ada', jsonb_build_object('challenge', (select id from kept), 'name', 'Rae', 'mine', true)),
    pg_temp.push('challenge_joined', 'ben', jsonb_build_object('challenge', (select id from kept), 'name', 'Rae', 'mine', false)))),
  'every other member hears it');
select lives_ok($$ select public.leave_challenge((select id from kept)) $$, 'rae leaves');
select is(pg_temp.taken(), '[]'::jsonb, 'sends nothing');


reset role;
create temp table ended as select
  pg_temp.made('ada', (now() at time zone 'America/Los_Angeles')::date - 7, array['ada', 'ben', 'rae'], array['pat']) as recent,
  pg_temp.made('ben', (now() at time zone 'America/Los_Angeles')::date - 7, array['ben']) as called_off,
  pg_temp.made('ada', (now() at time zone 'America/Los_Angeles')::date - 10, array['ada', 'ben']) as old;
select pg_temp.trained('ben', (((now() at time zone 'America/Los_Angeles')::date - 6)::timestamp + interval '12 hours') at time zone 'America/Los_Angeles');
select pg_temp.trained('ben', (((now() at time zone 'America/Los_Angeles')::date - 5)::timestamp + interval '12 hours') at time zone 'America/Los_Angeles');
select pg_temp.trained('rae', (((now() at time zone 'America/Los_Angeles')::date - 5)::timestamp + interval '12 hours') at time zone 'America/Los_Angeles');
delete from net.http_request_queue;
select private.push_ended();
select is(pg_temp.taken(), pg_temp.sorted(jsonb_build_array(
    pg_temp.push('challenge_ended', 'ada', jsonb_build_object('challenge', (select recent from ended), 'name', 'Ada', 'mine', true, 'place', 3, 'of', 3)),
    pg_temp.push('challenge_ended', 'ben', jsonb_build_object('challenge', (select recent from ended), 'name', 'Ada', 'mine', false, 'place', 1, 'of', 3)),
    pg_temp.push('challenge_ended', 'rae', jsonb_build_object('challenge', (select recent from ended), 'name', 'Ada', 'mine', false, 'place', 2, 'of', 3)))),
  'a challenge that ended since the last run: each joined member hears where they finished; an invitee hears nothing');
select ok(pg_temp.pushed_end((select recent from ended)) and pg_temp.pushed_end((select called_off from ended)) and pg_temp.pushed_end((select old from ended)),
  'every ended challenge is marked, the called-off one and the one that ended days ago too');
select ok(not pg_temp.pushed_end((select id from kept)), 'a running one is not');
select private.push_ended();
select is(pg_temp.taken(), '[]'::jsonb, 'the next run sends nothing again');
select is((select schedule from cron.job where command = 'select private.push_ended()'), '5 * * * *', 'it runs every hour, five past');


reset role;
create temp table loop_sent (n int);
grant all on loop_sent to authenticated;
select pg_temp.login('sam');
do $$
begin
  for i in 1..5 loop
    perform public.request_friend(pg_temp.code('ben'));
    delete from public.friendships where requester = pg_temp.uid('sam') and addressee = pg_temp.uid('ben');
    insert into loop_sent select jsonb_array_length(pg_temp.taken());
  end loop;
end
$$;
select results_eq($$ select n from loop_sent $$, array[1, 1, 1, 0, 0],
  'a request cancelled and sent again, five times: the addressee hears it three times, then nothing for an hour');

reset role;
insert into public.friendships (requester, addressee, status) values (pg_temp.uid('pat'), pg_temp.uid('ben'), 'accepted');
delete from loop_sent;
select pg_temp.login('pat');
do $$
declare
  c uuid;
begin
  for i in 1..5 loop
    c := public.start_challenge('days', (now() at time zone 'America/Los_Angeles')::date, 1, 'America/Los_Angeles', array[pg_temp.uid('ben')]);
    perform public.leave_challenge(c);
    insert into loop_sent select jsonb_array_length(pg_temp.taken());
  end loop;
end
$$;
select results_eq($$ select n from loop_sent $$, array[1, 1, 1, 0, 0],
  'a challenge started and called off, five times: the invitee hears it three times, then nothing for an hour');

reset role;
update private.push_sent set sent_at = sent_at - interval '1 hour';
select private.push_ended();
select is((select count(*)::int from private.push_sent), 0, 'the hourly job forgets what is an hour old');
select pg_temp.login('sam');
select is(public.request_friend(pg_temp.code('ben')), 'requested', 'an hour on, the request again');
select is(jsonb_array_length(pg_temp.taken()), 1, 'is heard again');

reset role;
select is((select count(*)::int from every_push), 18, 'eighteen pushes in all');
select is_empty($$
  select k from every_push, jsonb_object_keys(push) as k
  where k not in ('type', 'to', 'user', 'challenge', 'name', 'mine', 'place', 'of')
$$, 'a push holds kinds, ids, a display name and a place, nothing else');

select vault.update_secret((select id from vault.secrets where name = 'push_url'), 'not a url');
select pg_temp.login('pat');
select is(public.request_friend(pg_temp.code('sam')), 'requested', 'when pg_net refuses the push, the request still goes through');
select is(pg_temp.taken(), '[]'::jsonb, 'with nothing sent');

select * from finish();
rollback;
