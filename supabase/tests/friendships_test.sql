-- friendships and request_friend, from every side.
begin;
\ir fixture.psql
select no_plan();

-- Someone's code, read as postgres; the tests then type it in as another user.
create function pg_temp.code(who text) returns text language sql stable security definer as $$
  select code from public.friend_codes where user_id = pg_temp.uid(who)
$$;
-- A friendship row between two people, read as postgres: its status, or null when there is none.
create function pg_temp.status(a text, b text) returns text language sql stable security definer as $$
  select status from public.friendships
  where (requester, addressee) in ((pg_temp.uid(a), pg_temp.uid(b)), (pg_temp.uid(b), pg_temp.uid(a)))
$$;

-- Signed out: nothing.
select pg_temp.logout();
select throws_ok($$ select * from public.friendships $$, '42501', null, 'signed out: cannot read friendships');
select throws_ok($$ delete from public.friendships $$, '42501', null, 'signed out: cannot delete friendships');
select throws_ok($$ update public.friendships set status = 'accepted' $$, '42501', null, 'signed out: cannot accept');
select throws_ok($$ select public.request_friend('AAAAAAAA') $$, '42501', null, 'signed out: cannot send a request');
select throws_ok($$ truncate public.friendships $$, '42501', null, 'signed out: cannot truncate friendships');

-- Signed in as the authenticated role with no user in the token.
select set_config('role', 'authenticated', true), set_config('request.jwt.claims', '{"role":"authenticated"}', true);
select throws_ok($$ select public.request_friend('AAAAAAAA') $$, '42501', 'not signed in', 'no user in the token: request_friend refuses');

-- Who sees which rows: only rows they are in.
select pg_temp.login('ada');
select results_eq($$ select count(*)::int from public.friendships $$, array[4], 'owner sees the four rows they are in');
select pg_temp.login('ben');
select results_eq($$ select requester, addressee from public.friendships $$,
  $$ values (md5('ada')::uuid, md5('ben')::uuid) $$, 'friend sees only their own row, not the owner''s other friends');
select pg_temp.login('sam');
select is_empty($$ select * from public.friendships $$, 'stranger sees no rows');

-- No one inserts rows directly: requests go through a friend code.
select throws_ok($$ insert into public.friendships (requester, addressee) values (md5('sam')::uuid, md5('ada')::uuid) $$,
  '42501', null, 'cannot insert a request directly');
select throws_ok($$ insert into public.friendships (requester, addressee, status) values (md5('sam')::uuid, md5('ada')::uuid, 'accepted') $$,
  '42501', null, 'cannot insert an accepted friendship');
select throws_ok($$ truncate public.friendships $$, '42501', null, 'cannot truncate friendships');

-- Accepting: only the addressee of a pending row.
select pg_temp.login('ada');
select lives_ok($$ update public.friendships set status = 'accepted' where addressee = md5('quinn')::uuid $$, 'requester''s accept runs');
select is(pg_temp.status('ada', 'quinn'), 'pending', 'the requester cannot accept their own request');
select pg_temp.login('sam');
select lives_ok($$ update public.friendships set status = 'accepted' $$, 'stranger''s accept runs');
select is(pg_temp.status('pat', 'ada'), 'pending', 'a stranger cannot accept someone else''s request');
select pg_temp.login('ben');
select lives_ok($$ update public.friendships set status = 'pending' $$, 'friend''s un-accept runs');
select is(pg_temp.status('ada', 'ben'), 'accepted', 'an accepted friendship cannot go back to pending');
select throws_ok($$ update public.friendships set requester = md5('sam')::uuid $$, '42501', null, 'cannot change who is in a friendship');
select pg_temp.login('quinn');
select throws_like($$ update public.friendships set status = 'blocked' $$, '%row-level security%', 'the addressee can set accepted and nothing else');
select lives_ok($$ update public.friendships set status = 'accepted' where requester = md5('ada')::uuid $$, 'addressee accepts');
select is(pg_temp.status('ada', 'quinn'), 'accepted', 'the addressee''s accept landed');

-- Declining, cancelling and removing: either side; nobody else.
select pg_temp.login('sam');
select lives_ok($$ delete from public.friendships $$, 'stranger''s delete runs');
select is(pg_temp.status('ada', 'ben'), 'accepted', 'a stranger cannot remove someone else''s friendship');
select pg_temp.login('ada');
select lives_ok($$ delete from public.friendships where requester = md5('pat')::uuid $$, 'addressee declines');
select is(pg_temp.status('pat', 'ada'), null, 'the declined request is gone');
select pg_temp.login('ben');
select lives_ok($$ delete from public.friendships where requester = md5('ada')::uuid $$, 'friend removes the owner');
select is(pg_temp.status('ada', 'ben'), null, 'the removed friendship is gone');

-- request_friend: by code, idempotent, and asking back accepts.
select pg_temp.login('nia');
select throws_ok($$ select public.request_friend('AAAAAAAA') $$, 'P0001', 'no profile', 'a user with no profile cannot send requests');
select pg_temp.login('sam');
select is(public.request_friend(pg_temp.code('ben')), 'requested', 'stranger asks by code');
select is(pg_temp.status('sam', 'ben'), 'pending', 'the request is pending');
select is(public.request_friend(pg_temp.code('ben')), 'requested', 'asking again is a no-op');
select results_eq($$ select count(*)::int from public.friendships $$, array[1], 'still one row');
select is_empty($$ select * from public.profiles where user_id = md5('ben')::uuid $$, 'a request shows the requester nothing about whom they asked');
select is(public.request_friend(pg_temp.code('sam')), 'own_code', 'own code');
select pg_temp.login('ben');
select results_eq($$ select display_name from public.profiles where user_id = md5('sam')::uuid $$, array['Sam'], 'the addressee sees the requester''s name');
select is(public.request_friend(pg_temp.code('sam')), 'friends', 'asking someone who already asked you accepts');
select is(pg_temp.status('sam', 'ben'), 'accepted', 'they are friends');
select is(public.request_friend(pg_temp.code('sam')), 'friends', 'asking a friend is a no-op');

-- Codes are read forgivingly: case, separators, and O, I, L for 0, 1, 1.
reset role;
update public.friend_codes set code = '011ABCDE' where user_id = pg_temp.uid('rae');
select pg_temp.login('sam');
select is(public.request_friend(' oil-abcde '), 'requested', 'lower case, a dash, spaces and O I L still find the code');

-- Guessing codes: 10 misses an hour, then every lookup is refused, even a real code.
select results_eq($$ select public.request_friend('NOSUCHCODE') from generate_series(1, 10) $$,
  $$ select 'not_found'::text from generate_series(1, 10) $$, 'ten unknown codes');
select is(public.request_friend(pg_temp.code('quinn')), 'rate_limited', 'the eleventh lookup is refused, even with a real code');
select is(pg_temp.status('sam', 'quinn'), null, 'and sends nothing');
select results_eq($$ select public.request_friend('NOSUCHCODE') from generate_series(1, 5) $$,
  $$ select 'rate_limited'::text from generate_series(1, 5) $$, 'more guesses are refused too');
select throws_ok($$ select * from private.code_misses $$, '42501', null, 'cannot read or reset the miss count');
select throws_ok($$ delete from private.code_misses $$, '42501', null, 'cannot delete the miss count');
reset role;
select results_eq($$ select count(*)::int from private.code_misses where user_id = md5('sam')::uuid $$, array[10], 'misses kept stay at 10');
update private.code_misses set at = now() - interval '61 minutes';
select pg_temp.login('sam');
select is(public.request_friend(pg_temp.code('quinn')), 'requested', 'an hour later lookups work again');
reset role;
select results_eq($$ select count(*)::int from private.code_misses where user_id = md5('sam')::uuid $$, array[0], 'old misses are dropped');

-- At most 20 unanswered requests out.
insert into auth.users (id, aud, role) select pg_temp.uid('extra' || i), 'authenticated', 'authenticated' from generate_series(0, 21) as i;
insert into public.profiles (user_id, display_name) select pg_temp.uid('extra' || i), 'Extra ' || i from generate_series(0, 21) as i;
select pg_temp.login('extra0');
select results_eq($$ select public.request_friend(pg_temp.code('extra' || i)) from generate_series(1, 20) as i $$,
  $$ select 'requested'::text from generate_series(1, 20) $$, 'twenty requests out');
select is(public.request_friend(pg_temp.code('extra21')), 'too_many_pending', 'the twenty-first is refused');
select pg_temp.login('extra1');
update public.friendships set status = 'accepted' where requester = pg_temp.uid('extra0');
select pg_temp.login('extra0');
select is(public.request_friend(pg_temp.code('extra21')), 'requested', 'an answer frees a slot');

select * from finish();
rollback;
