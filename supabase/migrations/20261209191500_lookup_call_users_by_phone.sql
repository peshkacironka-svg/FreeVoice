-- Match a caller's local phone contacts against verified FreeVoice phone accounts.
-- The exposed API function is SECURITY INVOKER. The privileged lookup lives in
-- the non-exposed private schema, checks auth.uid(), and returns minimal data.
-- No contacts are written to a table.

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create or replace function private.lookup_call_users_by_phone(input_phones text[])
returns table(user_id uuid, phone_digits text)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '42501';
  end if;

  if coalesce(cardinality(input_phones), 0) > 500 then
    raise exception 'A maximum of 500 phone numbers can be checked at once' using errcode = '22023';
  end if;

  return query
  select
    au.id,
    pg_catalog.regexp_replace(au.phone, '[^0-9]', '', 'g')
  from auth.users as au
  where au.id <> auth.uid()
    and au.deleted_at is null
    and au.phone_confirmed_at is not null
    and au.phone is not null
    and pg_catalog.regexp_replace(au.phone, '[^0-9]', '', 'g') = any (
      select pg_catalog.regexp_replace(phone_input.candidate, '[^0-9]', '', 'g')
      from pg_catalog.unnest(coalesce(input_phones, array[]::text[])) as phone_input(candidate)
      where phone_input.candidate is not null
        and pg_catalog.regexp_replace(phone_input.candidate, '[^0-9]', '', 'g') <> ''
    );
end;
$function$;

revoke all on function private.lookup_call_users_by_phone(text[]) from public, anon, authenticated;
grant execute on function private.lookup_call_users_by_phone(text[]) to authenticated;

create or replace function public.lookup_call_users_by_phone(input_phones text[])
returns table(user_id uuid, phone_digits text)
language sql
security invoker
set search_path = ''
as $function$
  select *
  from private.lookup_call_users_by_phone(input_phones);
$function$;

revoke all on function public.lookup_call_users_by_phone(text[]) from public, anon, authenticated;
grant execute on function public.lookup_call_users_by_phone(text[]) to authenticated;
