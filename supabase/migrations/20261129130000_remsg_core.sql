-- REMsg: native messaging module for Remember!, independent of the separate Messenger app.
-- Uses the existing Supabase auth identity. Does not create or alter profiles.
create table public.remsg_terms_acceptances (
  user_id uuid primary key references auth.users(id) on delete cascade,
  terms_version text not null,
  accepted_at timestamptz not null default now()
);

create table public.remsg_conversations (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('direct','group')),
  title text not null default '',
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.remsg_members (
  conversation_id uuid not null references public.remsg_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (conversation_id,user_id)
);

create table public.remsg_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.remsg_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 10000),
  created_at timestamptz not null default now()
);

create index remsg_members_user_idx on public.remsg_members(user_id,conversation_id);
create index remsg_messages_conversation_time_idx on public.remsg_messages(conversation_id,created_at desc);

create or replace function public.remsg_is_member(p_conversation uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.remsg_members m
    where m.conversation_id = p_conversation and m.user_id = (select auth.uid())
  );
$$;

create or replace function public.remsg_is_owner(p_conversation uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.remsg_conversations c
    where c.id = p_conversation and c.owner_id = (select auth.uid())
  );
$$;

revoke all on function public.remsg_is_member(uuid) from public, anon;
revoke all on function public.remsg_is_owner(uuid) from public, anon;

grant execute on function public.remsg_is_member(uuid) to authenticated;
grant execute on function public.remsg_is_owner(uuid) to authenticated;

create or replace function public.remsg_touch_conversation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  update public.remsg_conversations
  set updated_at = new.created_at
  where id = new.conversation_id;
  return new;
end;
$$;
revoke all on function public.remsg_touch_conversation() from public, anon, authenticated;
create trigger remsg_message_touch_conversation
after insert on public.remsg_messages
for each row execute function public.remsg_touch_conversation();

alter table public.remsg_terms_acceptances enable row level security;
alter table public.remsg_conversations enable row level security;
alter table public.remsg_members enable row level security;
alter table public.remsg_messages enable row level security;

create policy "remsg terms read own" on public.remsg_terms_acceptances
for select to authenticated using (user_id = (select auth.uid()));
create policy "remsg terms accept own" on public.remsg_terms_acceptances
for insert to authenticated with check (user_id = (select auth.uid()));
create policy "remsg terms update own" on public.remsg_terms_acceptances
for update to authenticated using (user_id = (select auth.uid()))
with check (user_id = (select auth.uid()));

create policy "remsg conversations visible to members" on public.remsg_conversations
for select to authenticated using (owner_id = (select auth.uid()) or public.remsg_is_member(id));
create policy "remsg create own conversations" on public.remsg_conversations
for insert to authenticated with check (owner_id = (select auth.uid()));

create policy "remsg members visible to members" on public.remsg_members
for select to authenticated using (public.remsg_is_member(conversation_id));
create policy "remsg owner adds members" on public.remsg_members
for insert to authenticated with check (public.remsg_is_owner(conversation_id));

create policy "remsg messages visible to members" on public.remsg_messages
for select to authenticated using (public.remsg_is_member(conversation_id));
create policy "remsg members send messages" on public.remsg_messages
for insert to authenticated with check (
  sender_id = (select auth.uid()) and public.remsg_is_member(conversation_id)
);

grant select, insert, update on public.remsg_terms_acceptances to authenticated;
grant select, insert on public.remsg_conversations to authenticated;
grant select, insert on public.remsg_members to authenticated;
grant select, insert on public.remsg_messages to authenticated;
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'remsg_messages'
  ) then
    alter publication supabase_realtime add table public.remsg_messages;
  end if;
end $$;
