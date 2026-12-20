create or replace function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'not signed in' using errcode = '42501';
  end if;
  if has_table_privilege('auth.audit_log_entries', 'DELETE') then
    delete from auth.audit_log_entries where payload ->> 'actor_id' = me::text;
  end if;
  delete from auth.users where id = me;
end
$$;
