-- Challenges: a group of friends competes for 1, 2 or 4 weeks on days lifted or on strength gained.
-- The contract for the app is supabase/README.md, "Challenges".
--
-- Both tables live in private, where no client can read or write. Every request is one of the five
-- functions at the end, which run as their owner and check the caller themselves. The board must: it
-- reads the lifts of members who are not the caller's friends, which no policy lets the caller read,
-- and answers only each member's name and score. The other requests are functions too, so each rule
-- is written once, next to the error word it answers.
--
-- Nothing runs on a schedule. Whether a challenge is upcoming, running, ended or called off, and
-- whether an invite has lapsed, is worked out from its dates each time it is read.

-- One row per challenge. Its dates are the starter's choice, counted in the starter's time zone for
-- every member: a day starts at midnight there, wherever the member is.
create table private.challenges (
  id uuid primary key default gen_random_uuid(),
  starter uuid not null references public.profiles (user_id) on delete cascade,
  kind text not null check (kind in ('days', 'strength')),
  -- Strength gain's lift, as lifts.exercise and lifts.name (the starter's own); both null for days lifted.
  exercise text check (char_length(exercise) between 1 and 64 and exercise !~ '[[:cntrl:]]'),
  name text check (char_length(name) between 1 and 64 and name !~ '[[:cntrl:]]'),
  starts_on date not null,
  weeks integer not null check (weeks in (1, 2, 4)),
  -- An IANA zone id that this database knows, checked by start_challenge.
  time_zone text not null check (char_length(time_zone) between 1 and 64),
  -- Midnight starting the start date, midnight ending it (joining closes) and midnight ending the last day.
  starts_at timestamptz not null generated always as (starts_on::timestamp at time zone time_zone) stored,
  joins_close timestamptz not null generated always as ((starts_on + 1)::timestamp at time zone time_zone) stored,
  ends_at timestamptz not null generated always as ((starts_on + 7 * weeks)::timestamp at time zone time_zone) stored,
  check ((kind = 'strength') = (exercise is not null) and (exercise is null) = (name is null))
);
create index challenges_starter on private.challenges (starter);
alter table private.challenges enable row level security;
revoke all on table private.challenges from public, anon, authenticated;

-- One row per person asked. The starter's row is joined from the start. An invite is deleted when it
-- is declined, and lapses (stays, unread) when joining closes. A member who leaves before joining
-- closes is deleted; one who leaves after is kept as left, shown nowhere, so that "how many were in when
-- it started" stays true without a record taken at the start.
create table private.challenge_members (
  challenge_id uuid not null references private.challenges (id) on delete cascade,
  user_id uuid not null references public.profiles (user_id) on delete cascade,
  status text not null default 'invited' check (status in ('invited', 'joined', 'left')),
  primary key (challenge_id, user_id)
);
create index challenge_members_user on private.challenge_members (user_id);
alter table private.challenge_members enable row level security;
revoke all on table private.challenge_members from public, anon, authenticated;

create trigger refuse_when_full before insert on private.challenges
  for each statement execute function private.refuse_when_full();
create trigger refuse_when_full before insert on private.challenge_members
  for each statement execute function private.refuse_when_full();

-- How many challenges `who` is in that have not ended: upcoming or running, and not called off.
-- Called off: joining has closed with fewer than 2 in. Limit: 10 (see supabase/README.md).
create function private.open_challenges(who uuid) returns bigint
language sql stable set search_path = '' as $$
  select count(*) from private.challenge_members m join private.challenges c on c.id = m.challenge_id
  where m.user_id = who and m.status = 'joined' and now() < c.ends_at
    and (now() < c.joins_close
      or (select count(*) from private.challenge_members o where o.challenge_id = c.id and o.status <> 'invited') >= 2)
$$;
revoke all on function private.open_challenges(uuid) from public;

-- A user's starts and joins take turns, so two sent at once cannot both pass the limit of 10.
create function private.lock_challenges(who uuid) returns void
language sql volatile set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended('challenges ' || who::text, 0))
$$;
revoke all on function private.lock_challenges(uuid) from public;

-- Whether a and b are accepted friends: inviting needs it, and an invite is good only while it lasts.
create function private.friends(a uuid, b uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted' and least(f.requester, f.addressee) = least(a, b) and greatest(f.requester, f.addressee) = greatest(a, b)
  )
$$;
revoke all on function private.friends(uuid, uuid) from public;

-- A zone id refused before it is looked up, which is cheap where the lookup is not: not a region name in
-- form; a posix/ or right/ copy, which phones do not know; or a name Postgres reads as an abbreviation
-- with a fixed offset before it reads it as a zone. CET, EET, MET and WET are such names, and would put
-- midnight an hour off in summer; EST, HST, MST and UCT are too, and go with them though they read right.
-- UTC and GMT read the same either way, and emulators send them.
-- POSIX strings such as UTC+3, which Postgres reads as three hours behind UTC where a phone reads three
-- ahead, pass this and fail the lookup.
create function private.zone_refused(tz text) returns boolean
language sql stable set search_path = '' as $$
  select tz !~ '^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)*$' or tz ~ '^(posix|right)/'
    or (tz not in ('UTC', 'GMT') and exists (select 1 from pg_catalog.pg_timezone_abbrevs a where a.abbrev = tz))
$$;
revoke all on function private.zone_refused(text) from public;


-- Requests ------------------------------------------------------------------------------------------

-- Starts a challenge and invites `invite`, who must all be the caller's accepted friends. The caller is
-- its first member. Returns its id. Refusals are errors, each one word (see supabase/README.md).
-- Strength gain's lift is one the caller has a lifts row of, named as their latest one is, so the lift
-- everyone consents to is the lift they are scored on.
create function public.start_challenge(kind text, starts_on date, weeks integer, time_zone text, invite uuid[],
  exercise text default null) returns uuid
language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare
  me uuid := auth.uid();
  them uuid[];
  today date;
  lift text;
  made uuid;
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if not exists (select 1 from public.profiles p where p.user_id = me) then
    raise exception 'no profile' using hint = 'Create your profile before starting a challenge.';
  end if;
  if time_zone is null or private.zone_refused(time_zone)
    or not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = time_zone) then
    raise exception 'bad_time_zone' using hint = 'Send the phone''s IANA zone id, such as America/Los_Angeles.';
  end if;
  today := (now() at time zone time_zone)::date;
  if starts_on is null or starts_on < today or starts_on > today + 30 then
    raise exception 'bad_start_date' using hint = 'From today to 30 days ahead, in the challenge''s time zone.';
  end if;
  them := array(select distinct u from unnest(invite) as u where u is not null and u <> me);
  if cardinality(them) = 0 then
    raise exception 'no_invites' using hint = 'Invite at least one friend.';
  end if;
  if cardinality(them) > 19 then
    raise exception 'too_many_members' using hint = 'At most 20 members, the starter included.';
  end if;
  if exists (select 1 from unnest(them) as u where not private.friends(me, u)) then
    raise exception 'not_a_friend' using hint = 'Invite only accepted friends.';
  end if;
  if kind = 'strength' and exercise is not null then
    select l.name into lift from public.lifts l where l.user_id = me and l.exercise = exercise order by l.started_at desc limit 1;
    if not found then
      raise exception 'unknown_lift' using hint = 'Choose a lift you have logged and backed up.';
    end if;
  end if;

  perform private.lock_challenges(me);
  if private.open_challenges(me) >= 10 then
    raise exception 'too_many_challenges' using hint = 'At most 10 challenges that have not ended.';
  end if;
  -- What this starter keeps: challenges ended more than 30 days ago are no longer listed, and go now.
  -- The rest are capped too, since one called off at midnight no longer counts above: started in a zone
  -- about to reach midnight, ten an hour would otherwise pile up.
  delete from private.challenges c where c.starter = me and c.ends_at < now() - interval '30 days';
  if (select count(*) from private.challenges c where c.starter = me) >= 30 then
    raise exception 'too_many_started' using hint = 'At most 30 started challenges are kept; each goes 30 days after it ends.';
  end if;

  insert into private.challenges (starter, kind, exercise, name, starts_on, weeks, time_zone)
  values (me, kind, exercise, lift, starts_on, weeks, time_zone)
  returning id into made;
  insert into private.challenge_members (challenge_id, user_id, status)
  select made, me, 'joined' union all select made, u, 'invited' from unnest(them) as u;
  return made;
end
$$;
revoke all on function public.start_challenge(text, date, integer, text, uuid[], text) from public, anon, authenticated;
grant execute on function public.start_challenge(text, date, integer, text, uuid[], text) to authenticated;

-- Accepts an invite, while the caller and the starter are friends. Joining again is a no-op.
create function public.join_challenge(challenge uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  was text;
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  perform private.lock_challenges(me);
  -- The row lock makes a join and the starter's cancel take turns: a join after the cancel finds nothing
  -- (`smoke.sh` sends both orders).
  select m.status into was from private.challenge_members m where m.challenge_id = challenge and m.user_id = me for update;
  if not found then
    raise exception 'not_invited' using hint = 'No invite to this challenge: it was cancelled, or never sent to you.';
  elsif was = 'joined' then
    return;
  elsif was = 'invited' and not private.friends(me, (select c.starter from private.challenges c where c.id = challenge)) then
    raise exception 'not_invited' using hint = 'No invite to this challenge: you and its starter are no longer friends.';
  elsif now() >= (select c.joins_close from private.challenges c where c.id = challenge) then
    raise exception 'joining_closed' using hint = 'Joining closed at midnight ending the start date.';
  end if;
  if private.open_challenges(me) >= 10 then
    raise exception 'too_many_challenges' using hint = 'At most 10 challenges that have not ended.';
  end if;
  update private.challenge_members m set status = 'joined' where m.challenge_id = challenge and m.user_id = me;
end
$$;
revoke all on function public.join_challenge(uuid) from public, anon, authenticated;
grant execute on function public.join_challenge(uuid) to authenticated;

-- Declines an invite, leaves a challenge, or (the starter, before joining closes) cancels it for everyone.
-- Leaving after joining closes keeps the row as left: off the board and off the caller's list.
create function public.leave_challenge(challenge uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
  was text;
  c private.challenges;
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  select m.status into was from private.challenge_members m where m.challenge_id = challenge and m.user_id = me for update;
  if not found or was = 'left' then
    return;
  end if;
  select * into c from private.challenges ch where ch.id = challenge;
  if now() < c.joins_close and c.starter = me then
    delete from private.challenges ch where ch.id = challenge;
  elsif now() < c.joins_close or was = 'invited' then
    delete from private.challenge_members m where m.challenge_id = challenge and m.user_id = me;
  else
    update private.challenge_members m set status = 'left' where m.challenge_id = challenge and m.user_id = me;
  end if;
end
$$;
revoke all on function public.leave_challenge(uuid) from public, anon, authenticated;
grant execute on function public.leave_challenge(uuid) to authenticated;

-- The caller's challenges: those they are in, and invites until joining closes while the caller and the
-- starter are friends. Ended ones for 30 days.
-- An invitee reads the starter's name and how many have joined, never another member's name or score.
create function public.my_challenges()
returns table (id uuid, starter_name text, started_by_me boolean, kind text, exercise text, name text, starts_on date, weeks integer,
  time_zone text, starts_at timestamptz, joins_close timestamptz, ends_at timestamptz, members integer, state text)
language sql stable security definer set search_path = '' as $$
  select c.id, p.display_name, c.starter = m.user_id, c.kind, c.exercise, c.name, c.starts_on, c.weeks, c.time_zone, c.starts_at, c.joins_close, c.ends_at,
    n.joined,
    case
      when m.status = 'invited' then 'invited'
      when now() < c.starts_at then 'upcoming'
      when now() >= c.joins_close and n.began < 2 then 'called_off'
      when now() < c.ends_at then 'running'
      else 'ended'
    end
  from private.challenge_members m
  join private.challenges c on c.id = m.challenge_id
  join public.profiles p on p.user_id = c.starter
  cross join lateral (
    select (count(*) filter (where o.status = 'joined'))::integer as joined, (count(*) filter (where o.status <> 'invited'))::integer as began
    from private.challenge_members o where o.challenge_id = c.id
  ) as n
  where m.user_id = (select auth.uid())
    and (m.status = 'joined' or (m.status = 'invited' and now() < c.joins_close and private.friends(m.user_id, c.starter)))
    and now() < c.ends_at + interval '30 days'
  order by c.starts_on desc, c.id
$$;
revoke all on function public.my_challenges() from public, anon, authenticated;
grant execute on function public.my_challenges() to authenticated;

-- The board, for a member who has joined; nothing for anyone else. Per member: name, score, place, and
-- whether the row is the caller's. No user id: a member who is not your friend learns only name and score.
-- Days lifted: the days, in the challenge's zone, with at least one lifts row. Strength gain: the percent
-- rise, to one decimal, of the best e1rm_lb on the lift during the challenge over the baseline, which is
-- the best in the 14 days before the start or else the last session before it. No baseline, or one of 0
-- or less, scores null and takes no place. Ties share a place.
create function public.challenge_board(challenge uuid)
returns table (display_name text, score numeric, place integer, me boolean)
language sql stable security definer set search_path = '' as $$
  with c as (
    select ch.* from private.challenges ch
    where ch.id = challenge and exists (
      select 1 from private.challenge_members m where m.challenge_id = ch.id and m.user_id = (select auth.uid()) and m.status = 'joined'
    )
  ),
  scored as (
    select m.user_id, p.display_name,
      case c.kind
        when 'days' then (
          select count(distinct (l.started_at at time zone c.time_zone)::date)::numeric from public.lifts l
          where l.user_id = m.user_id and l.started_at >= c.starts_at and l.started_at < c.ends_at
        )
        else (
          select round(100 * (coalesce(s.best, s.base) - s.base)::numeric / s.base, 1)
          from (
            select nullif(greatest(coalesce(
              (select max(l.e1rm_lb) from public.lifts l
               where l.user_id = m.user_id and l.exercise = c.exercise
                 and l.started_at >= (c.starts_on - 14)::timestamp at time zone c.time_zone and l.started_at < c.starts_at),
              (select l.e1rm_lb from public.lifts l
               where l.user_id = m.user_id and l.exercise = c.exercise and l.started_at < c.starts_at
               order by l.started_at desc, l.e1rm_lb desc limit 1)
            ), 0), 0) as base,
            (select max(l.e1rm_lb) from public.lifts l
             where l.user_id = m.user_id and l.exercise = c.exercise and l.started_at >= c.starts_at and l.started_at < c.ends_at) as best
          ) as s
        )
      end as score
    from c
    join private.challenge_members m on m.challenge_id = c.id and m.status = 'joined'
    join public.profiles p on p.user_id = m.user_id
  )
  select s.display_name, s.score,
    case when s.score is not null then (rank() over (partition by s.score is null order by s.score desc))::integer end,
    s.user_id = (select auth.uid())
  from scored s
  order by s.score desc nulls last, s.display_name, s.user_id
$$;
revoke all on function public.challenge_board(uuid) from public, anon, authenticated;
grant execute on function public.challenge_board(uuid) to authenticated;
