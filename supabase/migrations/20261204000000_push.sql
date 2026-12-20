create extension if not exists pg_net with schema extensions;
create extension if not exists pg_cron with schema pg_catalog;


create table public.push_tokens (
  token text primary key constraint token_shape check (char_length(token) between 1 and 4096 and token ~ '^[A-Za-z0-9_:-]+$'),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);
create index push_tokens_user on public.push_tokens (user_id, created_at);
alter table public.push_tokens enable row level security;
revoke all on table public.push_tokens from public, anon, authenticated;
grant select (token), insert (token), delete on table public.push_tokens to authenticated;

create policy push_tokens_select_own on public.push_tokens
  for select to authenticated
  using (user_id = (select auth.uid()));

create policy push_tokens_insert_own on public.push_tokens
  for insert to authenticated
  with check (user_id = (select auth.uid()));

create policy push_tokens_delete_own on public.push_tokens
  for delete to authenticated
  using (user_id = (select auth.uid()));

create function private.take_push_token() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.push_tokens t where t.token = new.token and t.user_id = new.user_id;
  delete from public.push_tokens t where t.user_id = new.user_id and t.token in (
    select o.token from public.push_tokens o where o.user_id = new.user_id order by o.created_at desc, o.token offset 9
  );
  return new;
end
$$;
revoke all on function private.take_push_token() from public;
create trigger take_push_token before insert on public.push_tokens
  for each row execute function private.take_push_token();
create trigger refuse_when_full before insert on public.push_tokens
  for each statement execute function private.refuse_when_full();


create table private.push_sent (
  sender uuid not null references auth.users (id) on delete cascade,
  recipient uuid not null references auth.users (id) on delete cascade,
  sent_at timestamptz not null default now()
);
create index push_sent_pair on private.push_sent (sender, recipient, sent_at);
alter table private.push_sent enable row level security;
revoke all on table private.push_sent from public, anon, authenticated;


create function private.push(pushes jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  url text;
  secret text;
  wanted jsonb;
begin
  select coalesce(jsonb_agg(p), '[]') into wanted from jsonb_array_elements(pushes) as p
  where exists (select 1 from public.push_tokens t where t.user_id = (p ->> 'to')::uuid)
    and (not p ? 'from' or (
      select count(*) from private.push_sent s
      where s.sender = (p ->> 'from')::uuid and s.recipient = (p ->> 'to')::uuid and s.sent_at > now() - interval '1 hour'
    ) < 3);
  if jsonb_array_length(wanted) = 0 then
    return;
  end if;
  select s.decrypted_secret into url from vault.decrypted_secrets s where s.name = 'push_url';
  select s.decrypted_secret into secret from vault.decrypted_secrets s where s.name = 'push_secret';
  if url is null or secret is null then
    return;
  end if;
  insert into private.push_sent (sender, recipient)
  select (p ->> 'from')::uuid, (p ->> 'to')::uuid from jsonb_array_elements(wanted) as p where p ? 'from';
  perform net.http_post(
    url := url,
    body := jsonb_build_object('pushes', (select jsonb_agg(p - 'from') from jsonb_array_elements(wanted) as p)),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', secret),
    timeout_milliseconds := 10000
  );
exception when others then
  raise warning 'push not sent: %', sqlerrm;
end
$$;
revoke all on function private.push(jsonb) from public;


create function private.push_friendship() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' and new.status = 'pending' then
    perform private.push(jsonb_build_array(jsonb_build_object('type', 'friend_request', 'to', new.addressee, 'user', new.requester, 'from', new.requester,
      'name', (select p.display_name from public.profiles p where p.user_id = new.requester))));
  elsif tg_op = 'UPDATE' and old.status = 'pending' and new.status = 'accepted' then
    perform private.push(jsonb_build_array(jsonb_build_object('type', 'friend_accepted', 'to', new.requester, 'user', new.addressee, 'from', new.addressee,
      'name', (select p.display_name from public.profiles p where p.user_id = new.addressee))));
  end if;
  return null;
end
$$;
revoke all on function private.push_friendship() from public;
create trigger push_friendship after insert or update of status on public.friendships
  for each row execute function private.push_friendship();


create function private.push_invites() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.push(coalesce((
    select jsonb_agg(jsonb_build_object('type', 'challenge_invite', 'to', a.user_id, 'challenge', a.challenge_id, 'name', p.display_name, 'from', c.starter))
    from added a join private.challenges c on c.id = a.challenge_id join public.profiles p on p.user_id = c.starter
    where a.status = 'invited'
  ), '[]'));
  return null;
end
$$;
revoke all on function private.push_invites() from public;
create trigger push_invites after insert on private.challenge_members
  referencing new table as added
  for each statement execute function private.push_invites();


create function private.push_join() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.push(coalesce((
    select jsonb_agg(jsonb_build_object('type', 'challenge_joined', 'to', m.user_id, 'challenge', m.challenge_id, 'mine', m.user_id = c.starter, 'from', new.user_id,
      'name', (select p.display_name from public.profiles p where p.user_id = new.user_id)))
    from private.challenge_members m join private.challenges c on c.id = m.challenge_id
    where m.challenge_id = new.challenge_id and m.status = 'joined' and m.user_id <> new.user_id
  ), '[]'));
  return null;
end
$$;
revoke all on function private.push_join() from public;
create trigger push_join after update of status on private.challenge_members
  for each row when (old.status = 'invited' and new.status = 'joined') execute function private.push_join();


create function private.board(challenge uuid)
returns table (user_id uuid, display_name text, score numeric, place integer)
language sql stable set search_path = '' as $$
  with c as (
    select ch.* from private.challenges ch where ch.id = challenge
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
  select s.user_id, s.display_name, s.score,
    case when s.score is not null then (rank() over (partition by s.score is null order by s.score desc))::integer end
  from scored s
$$;
revoke all on function private.board(uuid) from public;

create or replace function public.challenge_board(challenge uuid)
returns table (display_name text, score numeric, place integer, me boolean)
language sql stable security definer set search_path = '' as $$
  select b.display_name, b.score, b.place, b.user_id = (select auth.uid())
  from private.board(challenge) b
  where exists (
    select 1 from private.challenge_members m where m.challenge_id = challenge and m.user_id = (select auth.uid()) and m.status = 'joined'
  )
  order by b.score desc nulls last, b.display_name, b.user_id
$$;


alter table private.challenges add column end_pushed boolean not null default false;

create function private.push_ended() returns void
language plpgsql security definer set search_path = '' as $$
declare
  c record;
begin
  delete from private.push_sent s where s.sent_at <= now() - interval '1 hour';
  for c in
    update private.challenges ch set end_pushed = true
    where not ch.end_pushed and ch.ends_at <= now()
    returning ch.id, ch.starter, ch.ends_at
  loop
    if c.ends_at > now() - interval '1 day'
      and (select count(*) from private.challenge_members o where o.challenge_id = c.id and o.status <> 'invited') >= 2 then
      perform private.push(coalesce((
        select jsonb_agg(jsonb_build_object('type', 'challenge_ended', 'to', b.user_id, 'challenge', c.id, 'mine', b.user_id = c.starter,
          'name', (select p.display_name from public.profiles p where p.user_id = c.starter), 'place', b.place, 'of', b.n))
        from (select x.*, count(*) over () as n from private.board(c.id) x) b
      ), '[]'));
    end if;
  end loop;
end
$$;
revoke all on function private.push_ended() from public;

select cron.schedule('push-ended-challenges', '5 * * * *', 'select private.push_ended()');
