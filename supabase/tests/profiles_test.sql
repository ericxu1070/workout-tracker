-- profiles and friend_codes, from every side.
begin;
\ir fixture.psql
select no_plan();

-- Signed out: nothing.
select pg_temp.logout();
select throws_ok($$ select * from public.profiles $$, '42501', null, 'signed out: cannot read profiles');
select throws_ok($$ insert into public.profiles (user_id, display_name) values (md5('x')::uuid, 'X') $$, '42501', null, 'signed out: cannot insert a profile');
select throws_ok($$ update public.profiles set display_name = 'X' $$, '42501', null, 'signed out: cannot update profiles');
select throws_ok($$ delete from public.profiles $$, '42501', null, 'signed out: cannot delete profiles');
select throws_ok($$ select * from public.friend_codes $$, '42501', null, 'signed out: cannot read friend codes');
select throws_ok($$ select * from public.lift_keys $$, '42501', null, 'signed out: cannot read lift keys');

-- Who sees whose display name.
select pg_temp.login('ada');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Ada', 'Ben', 'Pat', 'Rae'],
  'owner sees self, accepted friends, and who asked them; not whom they asked, not strangers');
select pg_temp.login('ben');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Ada', 'Ben'], 'accepted friend sees self and the owner');
select pg_temp.login('pat');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Pat'], 'pending requester sees only self, not whom they asked');
select pg_temp.login('quinn');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Ada', 'Quinn'], 'pending addressee sees the requester''s name');
select pg_temp.login('sam');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Sam'], 'stranger sees only self');
select results_eq($$ select count(*)::int from public.profiles where user_id = md5('ada')::uuid $$, array[0], 'stranger cannot look up the owner by id');

-- Removing a friend hides the name at once.
select pg_temp.login('rae');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Ada', 'Rae'], 'friend to be removed sees the owner');
delete from public.friendships where requester = pg_temp.uid('rae');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Rae'], 'removed friend no longer sees the owner');
select pg_temp.login('ada');
select results_eq($$ select display_name from public.profiles order by 1 $$, array['Ada', 'Ben', 'Pat'], 'owner no longer sees the removed friend');

-- Creating a profile.
select pg_temp.login('nia');
select throws_like($$ insert into public.profiles (user_id, display_name) values (md5('zed')::uuid, 'Zed') $$,
  '%row-level security%', 'cannot create a profile for another user');
select lives_ok($$ insert into public.profiles (display_name) values ('Nia') $$, 'creates own profile; user_id defaults to the caller');
select results_eq($$ select user_id from public.profiles where display_name = 'Nia' $$, array[md5('nia')::uuid], 'the new profile is the caller''s');
select results_eq($$ select count(*)::int from public.friend_codes where code ~ '^[0-9A-HJKMNP-TV-Z]{8}$' $$, array[1], 'a new profile gets a friend code at once');
select results_eq($$ select count(*)::int from public.lift_keys where key ~ '^[0-9a-f]{64}$' $$, array[1], 'and a lift key');
select throws_ok($$ insert into public.profiles (display_name) values ('Nia again') $$, '23505', null, 'one profile per user');
select throws_ok($$ insert into public.friend_codes (user_id, code) values (md5('nia')::uuid, 'AAAAAAAA') $$, '42501', null, 'cannot choose a friend code');
select throws_ok($$ insert into public.lift_keys (user_id, key) values (md5('nia')::uuid, repeat('0', 64)) $$, '42501', null, 'cannot choose a lift key');

-- Display name bounds.
select lives_ok($$ update public.profiles set display_name = repeat('n', 40) $$, '40 characters is allowed');
select throws_ok($$ update public.profiles set display_name = repeat('n', 41) $$, '23514', null, '41 characters is refused');
select throws_ok($$ update public.profiles set display_name = '' $$, '23514', null, 'an empty name is refused');
select throws_ok($$ update public.profiles set display_name = ' Nia' $$, '23514', null, 'leading space is refused');
select throws_ok($$ update public.profiles set display_name = E'Ni\na' $$, '23514', null, 'control characters are refused');

-- Updating and deleting.
select pg_temp.login('ada');
select lives_ok($$ update public.profiles set display_name = 'Ada L' where user_id = md5('ada')::uuid $$, 'owner renames self');
select lives_ok($$ update public.profiles set display_name = 'Hacked' where user_id = md5('ben')::uuid $$, 'renaming a friend runs');
select throws_ok($$ update public.profiles set user_id = md5('sam')::uuid where user_id = md5('ada')::uuid $$, '42501', null, 'cannot change a profile''s user_id');
select throws_ok($$ delete from public.profiles where user_id = md5('ada')::uuid $$, '42501', null, 'cannot delete a profile (delete_account does)');
select throws_ok($$ truncate public.profiles cascade $$, '42501', null, 'cannot truncate profiles');
select pg_temp.login('sam');
select lives_ok($$ update public.profiles set display_name = 'Hacked' $$, 'stranger''s blanket rename runs');
reset role;
select results_eq($$ select display_name from public.profiles where user_id in (md5('ada')::uuid, md5('ben')::uuid) order by 1 $$,
  array['Ada L', 'Ben'], 'only the owner''s own rename landed');

-- Friend codes: only your own.
select pg_temp.login('ada');
select results_eq($$ select user_id from public.friend_codes $$, array[md5('ada')::uuid], 'owner reads only own friend code');
select pg_temp.login('ben');
select results_eq($$ select user_id from public.friend_codes $$, array[md5('ben')::uuid], 'friend reads only own friend code, not the owner''s');
select pg_temp.login('quinn');
select results_eq($$ select user_id from public.friend_codes $$, array[md5('quinn')::uuid], 'pending addressee reads no other code');
select throws_ok($$ update public.friend_codes set code = 'AAAAAAAA' $$, '42501', null, 'cannot change a friend code');
select throws_ok($$ delete from public.friend_codes $$, '42501', null, 'cannot delete a friend code');
select throws_ok($$ truncate public.friend_codes $$, '42501', null, 'cannot truncate friend codes');

-- Lift keys: only your own, so no one else can link a lifts session_id to a session.
select pg_temp.login('ada');
select results_eq($$ select user_id from public.lift_keys $$, array[md5('ada')::uuid], 'owner reads only own lift key');
select pg_temp.login('ben');
select results_eq($$ select user_id from public.lift_keys $$, array[md5('ben')::uuid], 'accepted friend reads only own lift key, not the owner''s');
select pg_temp.login('pat');
select results_eq($$ select user_id from public.lift_keys $$, array[md5('pat')::uuid], 'pending requester reads no other key');
select pg_temp.login('sam');
select results_eq($$ select user_id from public.lift_keys $$, array[md5('sam')::uuid], 'stranger reads no other key');
select throws_ok($$ update public.lift_keys set key = repeat('0', 64) $$, '42501', null, 'cannot change a lift key');
select throws_ok($$ delete from public.lift_keys $$, '42501', null, 'cannot delete a lift key');
select throws_ok($$ truncate public.lift_keys $$, '42501', null, 'cannot truncate lift keys');
select pg_temp.logout();
select throws_ok($$ truncate public.profiles cascade $$, '42501', null, 'signed out: cannot truncate profiles');

reset role;
select results_eq($$ select count(distinct code)::int from public.friend_codes $$, array[7], 'every profile has its own code');
select results_eq($$ select count(distinct key)::int from public.lift_keys $$, array[7], 'and its own lift key');

select * from finish();
rollback;
