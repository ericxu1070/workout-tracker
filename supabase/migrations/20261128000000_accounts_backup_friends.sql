-- Repsilon's first backend slice: profiles, friend codes, friendships, log backup and shared lifts.
-- The contract for the app is supabase/README.md.
--
-- Deny by default. Every table has row level security on, and a role can do only what a grant below
-- names and a policy below allows. Each policy is for one operation and one role, so it reads alone.
-- The anon role (signed out) gets nothing here: signing in goes through Supabase Auth, not these tables.
-- Supabase grants every new object in public to anon and authenticated by default, so each object below
-- first takes all of that back and then grants exactly what the app needs.
--
-- SELECT is granted column by column, never on a whole table. A table-level SELECT also covers the
-- system columns: xmin (the transaction that wrote the row) and ctid (where the row sits). Anyone can
-- match those against rows they wrote themselves, so they date a friend's row to the minute.

-- Later migrations: tables, sequences and functions in public start closed to the API roles.
-- Functions are also executable by PUBLIC by default. That default is global, not per schema, so the
-- last line takes it from every function postgres creates from here on, in any schema.
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on functions from anon, authenticated;
alter default privileges for role postgres revoke execute on functions from public;

-- Server-side bookkeeping and trigger functions. Not an API schema, and the API roles cannot use it.
create schema private;
revoke all on schema private from public, anon, authenticated;

-- The one brake on the size of the whole database. The per-user limits below bound what an account
-- keeps, not what it writes: every update, delete and refused upload leaves dead rows that take disk
-- until autovacuum has passed, and many accounts together can keep more than the plan allows. So once
-- the database is past 400 MB the statements that add bulk are refused, for everyone, and reading,
-- deleting, friends and sign-in go on. See "When the database is full" in supabase/README.md.
create function private.refuse_when_full() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if pg_database_size(current_database()) > 400000000 then
    raise exception 'server_full' using hint = 'The backup server is out of room. Keep the data on the phone and try again later.';
  end if;
  return null;
end
$$;
revoke all on function private.refuse_when_full() from public;


-- Profiles ------------------------------------------------------------------------------------------

-- One row per user: the name they choose. Nothing from their Google account is copied here.
create table public.profiles (
  user_id uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  display_name text not null constraint display_name_shape check (
    char_length(display_name) between 1 and 40
    and display_name = btrim(display_name)
    and display_name !~ '[[:cntrl:]]'
  )
);
alter table public.profiles enable row level security;
revoke all on table public.profiles from public, anon, authenticated;
grant select (user_id, display_name) on table public.profiles to authenticated;
grant insert (user_id, display_name) on table public.profiles to authenticated;
grant update (display_name) on table public.profiles to authenticated;

-- Friend codes live apart from profiles so that only their owner can read them.
-- 8 characters of Crockford base 32 (no I, L, O or U): 2^40 codes.
create table public.friend_codes (
  user_id uuid primary key references public.profiles (user_id) on delete cascade,
  code text not null unique constraint code_shape check (code ~ '^[0-9A-HJKMNP-TV-Z]{8}$')
);
alter table public.friend_codes enable row level security;
revoke all on table public.friend_codes from public, anon, authenticated;
grant select (user_id, code) on table public.friend_codes to authenticated;

-- 40 random bits from gen_random_uuid (bytes 0 to 5, 10 and 11 hold no version or variant bits).
create function private.new_friend_code() returns text
language sql volatile set search_path = '' as $$
  select string_agg(substr('0123456789ABCDEFGHJKMNPQRSTVWXYZ', get_byte(b, i) % 32 + 1, 1), '' order by i)
  from (select uuid_send(gen_random_uuid()) as b) as r, unnest(array[0, 1, 2, 3, 4, 5, 10, 11]) as i
$$;
revoke all on function private.new_friend_code() from public;

-- A trigger, not callable through the API: it runs after a profiles row passed profiles_insert_own
-- (user_id = auth.uid()), and writes the code for that row only.
create function private.give_friend_code() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  loop
    begin
      insert into public.friend_codes (user_id, code) values (new.user_id, private.new_friend_code());
      return null;
    exception when unique_violation then
      null; -- the code was taken: draw another
    end;
  end loop;
end
$$;
revoke all on function private.give_friend_code() from public;
create trigger give_friend_code after insert on public.profiles
  for each row execute function private.give_friend_code();


-- Lift keys: one secret per user, which the phone uses to make lifts.session_id opaque (see lifts).
-- Only its owner reads it, so a friend cannot turn a session id back into the session's start time.
create table public.lift_keys (
  user_id uuid primary key references public.profiles (user_id) on delete cascade,
  key text not null constraint key_shape check (key ~ '^[0-9a-f]{64}$')
);
alter table public.lift_keys enable row level security;
revoke all on table public.lift_keys from public, anon, authenticated;
grant select (user_id, key) on table public.lift_keys to authenticated;

create policy lift_keys_select_own on public.lift_keys
  for select to authenticated
  using (user_id = (select auth.uid()));

-- Like give_friend_code: runs after a profiles row passed profiles_insert_own, for that row only.
-- 64 hex digits from two gen_random_uuid values: 244 random bits.
create function private.give_lift_key() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.lift_keys (user_id, key)
  values (new.user_id, encode(uuid_send(gen_random_uuid()) || uuid_send(gen_random_uuid()), 'hex'));
  return null;
end
$$;
revoke all on function private.give_lift_key() from public;
create trigger give_lift_key after insert on public.profiles
  for each row execute function private.give_lift_key();


-- Friendships ---------------------------------------------------------------------------------------

-- One row per pair. A request is a pending row from requester to addressee; accepting sets it
-- accepted; declining, cancelling and removing all delete it.
create table public.friendships (
  requester uuid not null references public.profiles (user_id) on delete cascade,
  addressee uuid not null references public.profiles (user_id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted')),
  primary key (requester, addressee),
  check (requester <> addressee)
);
create unique index friendships_one_per_pair
  on public.friendships (least(requester, addressee), greatest(requester, addressee));
create index friendships_addressee on public.friendships (addressee);
alter table public.friendships enable row level security;
revoke all on table public.friendships from public, anon, authenticated;
grant select (requester, addressee, status), delete on table public.friendships to authenticated;
grant update (status) on table public.friendships to authenticated;
-- No insert grant: a request is made only by request_friend, from a friend code.

-- Failed code lookups in the last hour, at most 10 per user, so codes cannot be guessed.
create table private.code_misses (
  user_id uuid not null references auth.users (id) on delete cascade,
  at timestamptz not null default now()
);
create index code_misses_user_at on private.code_misses (user_id, at);
alter table private.code_misses enable row level security;
revoke all on table private.code_misses from public, anon, authenticated;

-- Sends a friend request by code. Returns:
--   'requested'        a request from you to them is pending (new, or sent before)
--   'friends'          you are friends now (they had already asked you, so this accepts) or were already
--   'not_found'        no one has that code; counts toward the limit
--   'own_code'         the code is yours
--   'rate_limited'     10 codes not found in the last hour; try later
--   'too_many_pending' you have 20 requests nobody has answered yet
-- Outcomes are return values, not errors, so a miss is recorded even though the call "fails".
create function public.request_friend(friend_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  them uuid;
  pair public.friendships;
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles where user_id = me) then
    raise exception 'no profile' using hint = 'Create your profile before sending requests.';
  end if;

  delete from private.code_misses where user_id = me and at < now() - interval '1 hour';
  if (select count(*) from private.code_misses where user_id = me) >= 10 then
    return 'rate_limited';
  end if;

  select user_id into them from public.friend_codes
  where code = translate(upper(regexp_replace(friend_code, '[^0-9A-Za-z]', '', 'g')), 'OIL', '011');
  if them is null then
    insert into private.code_misses (user_id) values (me);
    return 'not_found';
  end if;
  if them = me then
    return 'own_code';
  end if;

  select * into pair from public.friendships
  where least(requester, addressee) = least(me, them) and greatest(requester, addressee) = greatest(me, them);
  if found then
    if pair.status = 'accepted' then
      return 'friends';
    elsif pair.requester = me then
      return 'requested';
    end if;
    update public.friendships set status = 'accepted' where requester = them and addressee = me;
    return 'friends';
  end if;

  if (select count(*) from public.friendships where requester = me and status = 'pending') >= 20 then
    return 'too_many_pending';
  end if;
  insert into public.friendships (requester, addressee) values (me, them);
  return 'requested';
end
$$;
revoke all on function public.request_friend(text) from public, anon, authenticated;
grant execute on function public.request_friend(text) to authenticated;

create policy friendships_select_own on public.friendships
  for select to authenticated
  using ((select auth.uid()) in (requester, addressee));

-- Accepting: only the addressee, only a pending row, and only to accepted.
create policy friendships_accept on public.friendships
  for update to authenticated
  using (addressee = (select auth.uid()) and status = 'pending')
  with check (addressee = (select auth.uid()) and status = 'accepted');

-- Declining, cancelling and removing: either side of the pair.
create policy friendships_delete_own on public.friendships
  for delete to authenticated
  using ((select auth.uid()) in (requester, addressee));

create policy profiles_select_own on public.profiles
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy profiles_select_friends on public.profiles
  for select to authenticated
  using (exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester = (select auth.uid()) and f.addressee = profiles.user_id)
        or (f.addressee = (select auth.uid()) and f.requester = profiles.user_id))
  ));

-- Someone who asked to be your friend: you see their display name, and they see nothing of yours.
create policy profiles_select_requesters on public.profiles
  for select to authenticated
  using (exists (
    select 1 from public.friendships f
    where f.status = 'pending' and f.addressee = (select auth.uid()) and f.requester = profiles.user_id
  ));

create policy profiles_insert_own on public.profiles
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy profiles_update_own on public.profiles
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy friend_codes_select_own on public.friend_codes
  for select to authenticated
  using (user_id = (select auth.uid()));


-- Log backup ----------------------------------------------------------------------------------------

-- The phone's log, line for line: `line` is the exact text of one JSON line without its newline.
-- Append-only. A user's stored lines are always exactly seq 1 to N: an insert that would leave a gap
-- is refused, a line already stored with the same text is skipped, and a different text for a stored
-- seq is refused. No client can update or delete a line; delete_backup removes them all at once.
create table public.log_lines (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  seq bigint not null check (seq >= 1),
  line text not null,
  primary key (user_id, seq),
  constraint line_size check (octet_length(line) <= 16384),
  constraint line_is_its_seq check (
    case when line is json object then (line::json ->> 'seq') = seq::text else false end
  )
);
alter table public.log_lines enable row level security;
revoke all on table public.log_lines from public, anon, authenticated;
grant select (user_id, seq, line) on table public.log_lines to authenticated;
grant insert (user_id, seq, line) on table public.log_lines to authenticated;

create policy log_lines_select_own on public.log_lines
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy log_lines_insert_own on public.log_lines
  for insert to authenticated
  with check (user_id = (select auth.uid()));

-- Runs as the caller, so its lookup sees only the caller's own lines: a line sent for someone else
-- finds nothing here and is refused by log_lines_insert_own, which tells the sender nothing.
create function private.skip_stored_line() returns trigger
language plpgsql set search_path = '' as $$
declare
  stored text;
begin
  select line into stored from public.log_lines where user_id = new.user_id and seq = new.seq;
  if not found then
    return new;
  elsif stored = new.line then
    return null; -- already backed up: nothing to do
  end if;
  raise exception 'log_conflict'
    using detail = format('seq %s is stored with different text', new.seq),
          hint = 'Another phone wrote this account''s log. Ask the user; never overwrite.';
end
$$;
revoke all on function private.skip_stored_line() from public;
create trigger skip_stored_line before insert on public.log_lines
  for each row execute function private.skip_stored_line();
create trigger refuse_when_full before insert on public.log_lines
  for each statement execute function private.refuse_when_full();

-- Each user's stored line count and bytes, kept by count_log_lines.
create table private.log_usage (
  user_id uuid primary key references auth.users (id) on delete cascade,
  lines bigint not null,
  bytes bigint not null
);
alter table private.log_usage enable row level security;
revoke all on table private.log_usage from public, anon, authenticated;

-- A trigger, not callable through the API: it sees only rows that passed log_lines_insert_own.
-- Bounds: 100,000 lines and 20,000,000 bytes of line text per user (see supabase/README.md).
-- Lines equal to the highest seq means the stored seqs are exactly 1 to N.
create function private.count_log_lines() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  u private.log_usage;
begin
  for u in
    insert into private.log_usage as t (user_id, lines, bytes)
    select user_id, count(*), sum(octet_length(line)) from new_lines group by user_id
    on conflict (user_id) do update set lines = t.lines + excluded.lines, bytes = t.bytes + excluded.bytes
    returning t.*
  loop
    if u.lines > 100000 or u.bytes > 20000000 then
      raise exception 'log_full' using detail = format('%s lines, %s bytes', u.lines, u.bytes);
    end if;
    if u.lines <> (select max(seq) from public.log_lines where user_id = u.user_id) then
      raise exception 'log_gap' using hint = 'Send the lines after the highest seq stored, in order, with none missing.';
    end if;
  end loop;
  return null;
end
$$;
revoke all on function private.count_log_lines() from public;
create trigger count_log_lines after insert on public.log_lines
  referencing new table as new_lines
  for each statement execute function private.count_log_lines();


-- Shared lifts --------------------------------------------------------------------------------------

-- What friends see: per session and exercise, its best set, worked out on the phone from its own
-- state (see supabase/README.md for which app function gives each column). Never food, water,
-- body weight or anything else from the log. Friends learn the day of a session, never its time:
-- session_id is an HMAC of the phone's session id under the owner's lift key, so it carries no
-- start time, and day is the session's date in the phone's zone. A friend's phone parses these rows,
-- so every value is held to what a real lift can be: no day 'infinity', no weight of two billion.
create table public.lifts (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  session_id text not null constraint session_id_shape check (session_id ~ '^[0-9a-f]{32}$'),
  exercise text not null check (char_length(exercise) between 1 and 64 and exercise !~ '[[:cntrl:]]'),
  name text not null check (char_length(name) between 1 and 64 and name !~ '[[:cntrl:]]'),
  day date not null check (day between '2000-01-01' and '2099-12-31'),
  top_weight_lb integer not null check (top_weight_lb between -10000 and 10000),
  top_reps integer not null check (top_reps between 1 and 10000),
  e1rm_lb integer not null check (e1rm_lb between -10000 and 10000),
  primary key (user_id, session_id, exercise)
);
alter table public.lifts enable row level security;
revoke all on table public.lifts from public, anon, authenticated;
grant select (user_id, session_id, exercise, name, day, top_weight_lb, top_reps, e1rm_lb), insert, update, delete
  on table public.lifts to authenticated;

create policy lifts_select_own on public.lifts
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy lifts_select_friends on public.lifts
  for select to authenticated
  using (exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester = (select auth.uid()) and f.addressee = lifts.user_id)
        or (f.addressee = (select auth.uid()) and f.requester = lifts.user_id))
  ));

create policy lifts_insert_own on public.lifts
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy lifts_update_own on public.lifts
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy lifts_delete_own on public.lifts
  for delete to authenticated
  using (user_id = (select auth.uid()));

-- At most 10,000 rows per user: about 18 years at the demo log's rate. Runs as the caller.
-- The lock makes a user's inserts take turns. Without it, requests sent at once each count only
-- their own rows, since no one sees another's until it commits, and all of them pass.
create function private.cap_lifts() returns trigger
language plpgsql set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended((select auth.uid())::text, 0));
  if (select count(*) from public.lifts where user_id = (select auth.uid())) > 10000 then
    raise exception 'lifts_full' using detail = 'At most 10,000 lifts rows per user.';
  end if;
  return null;
end
$$;
revoke all on function private.cap_lifts() from public;
create trigger cap_lifts after insert on public.lifts
  for each statement execute function private.cap_lifts();
create trigger refuse_when_full before insert or update on public.lifts
  for each statement execute function private.refuse_when_full();


-- Deleting ------------------------------------------------------------------------------------------

-- Removes all of the caller's log lines and lifts, for starting the backup again from this phone.
-- Profile and friends stay. It takes the caller's log_usage row first, the row every upload locks in
-- count_log_lines. An upload in flight then waits, counts from zero and is refused with log_gap unless
-- it starts at line 1; an upload that got there first is finished and deleted with the rest.
create function public.delete_backup() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  insert into private.log_usage as t (user_id, lines, bytes) values (me, 0, 0)
  on conflict (user_id) do update set lines = 0, bytes = 0;
  delete from public.log_lines where user_id = me;
  delete from public.lifts where user_id = me;
end
$$;
revoke all on function public.delete_backup() from public, anon, authenticated;
grant execute on function public.delete_backup() to authenticated;

-- Deletes the caller's account and, by cascade, every row they own in every table.
create function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  delete from auth.users where id = me;
end
$$;
revoke all on function public.delete_account() from public, anon, authenticated;
grant execute on function public.delete_account() to authenticated;
