-- FreeVoice account, contacts, and participant-scoped call signaling.
-- This is the schema already applied to the selected FreeVoice Supabase project.

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '',
  avatar_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.contacts (
  owner_id uuid not null references auth.users(id) on delete cascade,
  contact_user_id uuid not null references auth.users(id) on delete cascade,
  nickname text,
  created_at timestamptz not null default now(),
  primary key (owner_id, contact_user_id),
  constraint contacts_no_self check (owner_id <> contact_user_id)
);

create table if not exists public.call_sessions (
  id uuid primary key default gen_random_uuid(),
  caller_id uuid not null references auth.users(id) on delete cascade,
  callee_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'ringing'
    check (status in ('ringing', 'accepted', 'rejected', 'ended', 'missed')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  ended_at timestamptz,
  constraint call_sessions_no_self check (caller_id <> callee_id)
);

create table if not exists public.call_signals (
  id uuid primary key default gen_random_uuid(),
  call_id uuid not null references public.call_sessions(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  recipient_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('offer', 'answer', 'ice_candidate', 'hangup')),
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint call_signals_no_self check (sender_id <> recipient_id)
);

create index if not exists call_sessions_caller_created_idx on public.call_sessions (caller_id, created_at desc);
create index if not exists call_sessions_callee_created_idx on public.call_sessions (callee_id, created_at desc);
create index if not exists call_signals_call_created_idx on public.call_signals (call_id, created_at);

alter table public.profiles enable row level security;
alter table public.contacts enable row level security;
alter table public.call_sessions enable row level security;
alter table public.call_signals enable row level security;

grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.contacts to authenticated;
grant select, insert, update on public.call_sessions to authenticated;
grant select, insert on public.call_signals to authenticated;

create policy "profiles_select_own" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = id);
create policy "profiles_update_own" on public.profiles
  for update to authenticated using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

create policy "contacts_manage_own" on public.contacts
  for all to authenticated using ((select auth.uid()) = owner_id)
  with check ((select auth.uid()) = owner_id);

create policy "calls_read_participant" on public.call_sessions
  for select to authenticated
  using ((select auth.uid()) in (caller_id, callee_id));
create policy "calls_create_as_caller" on public.call_sessions
  for insert to authenticated
  with check ((select auth.uid()) = caller_id and caller_id <> callee_id);
create policy "calls_update_participant" on public.call_sessions
  for update to authenticated
  using ((select auth.uid()) in (caller_id, callee_id))
  with check ((select auth.uid()) in (caller_id, callee_id));

create or replace function public.prevent_call_participant_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.caller_id <> old.caller_id or new.callee_id <> old.callee_id then
    raise exception 'Call participants cannot be changed';
  end if;
  return new;
end;
$$;

create trigger call_participants_immutable
before update on public.call_sessions
for each row execute function public.prevent_call_participant_change();

create policy "signals_read_participant" on public.call_signals
  for select to authenticated
  using (
    (select auth.uid()) in (sender_id, recipient_id)
    and exists (
      select 1 from public.call_sessions c
      where c.id = call_id
        and (select auth.uid()) in (c.caller_id, c.callee_id)
    )
  );
create policy "signals_insert_sender" on public.call_signals
  for insert to authenticated
  with check (
    (select auth.uid()) = sender_id
    and exists (
      select 1 from public.call_sessions c
      where c.id = call_id
        and ((c.caller_id = sender_id and c.callee_id = recipient_id)
          or (c.callee_id = sender_id and c.caller_id = recipient_id))
    )
  );

create policy "call_signal_broadcast_read" on realtime.messages
  for select to authenticated
  using (
    extension = 'broadcast'
    and exists (
      select 1 from public.call_sessions c
      where ('call:' || c.id::text || ':signal') = (select realtime.topic())
        and (select auth.uid()) in (c.caller_id, c.callee_id)
    )
  );
create policy "call_signal_broadcast_send" on realtime.messages
  for insert to authenticated
  with check (
    extension = 'broadcast'
    and exists (
      select 1 from public.call_sessions c
      where ('call:' || c.id::text || ':signal') = (select realtime.topic())
        and (select auth.uid()) in (c.caller_id, c.callee_id)
    )
  );
