-- =====================================================================
-- REMsg 2.0 — Telegram-style messenger inside Remember!
-- Idempotent: safe to run several times in Supabase → SQL Editor.
-- Requires 20261129130000_remsg_core.sql (already applied on the project).
-- Does NOT touch Remember profiles/lists/tasks and the separate messenger_* app.
-- =====================================================================

create schema if not exists private;

-- ---------------------------------------------------------------- profiles
create table if not exists public.remsg_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  source text not null default 'remember' check (source in ('remember','custom')),
  display_name text not null default '' check (char_length(display_name) <= 64),
  avatar_url text check (avatar_url is null or char_length(avatar_url) <= 1000),
  avatar_color text not null default '#3390EC',
  bio text not null default '' check (char_length(bio) <= 300),
  accent text not null default '#3390EC',
  frame text not null default 'none' check (char_length(frame) <= 32),
  cover text not null default 'gradient' check (char_length(cover) <= 32),
  emoji_status text check (emoji_status is null or char_length(emoji_status) <= 16),
  status_text text not null default '' check (char_length(status_text) <= 80),
  birthday date,
  links jsonb not null default '[]'::jsonb,
  widgets jsonb not null default '[]'::jsonb,
  privacy jsonb not null default '{"last_seen":"everyone","avatar":"everyone","messages":"everyone","groups":"everyone"}'::jsonb,
  last_seen_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.remsg_profiles enable row level security;
drop policy if exists "remsg profile own read" on public.remsg_profiles;
create policy "remsg profile own read" on public.remsg_profiles
  for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists "remsg profile own insert" on public.remsg_profiles;
create policy "remsg profile own insert" on public.remsg_profiles
  for insert to authenticated with check (user_id = (select auth.uid()));
drop policy if exists "remsg profile own update" on public.remsg_profiles;
create policy "remsg profile own update" on public.remsg_profiles
  for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant select, insert, update on public.remsg_profiles to authenticated;

-- ---------------------------------------------------------------- conversations
alter table public.remsg_conversations drop constraint if exists remsg_conversations_kind_check;
alter table public.remsg_conversations add constraint remsg_conversations_kind_check
  check (kind in ('direct','group','channel'));
alter table public.remsg_conversations
  add column if not exists description text not null default '',
  add column if not exists avatar_url text,
  add column if not exists avatar_color text not null default '#3390EC',
  add column if not exists is_public boolean not null default false,
  add column if not exists public_username text,
  add column if not exists direct_key text,
  add column if not exists comments_enabled boolean not null default true,
  add column if not exists last_message_id uuid,
  add column if not exists last_message_at timestamptz,
  add column if not exists last_message_preview text not null default '',
  add column if not exists last_sender_id uuid;
create unique index if not exists remsg_conversations_direct_key_uidx
  on public.remsg_conversations(direct_key) where direct_key is not null;
create unique index if not exists remsg_conversations_public_username_uidx
  on public.remsg_conversations(lower(public_username)) where public_username is not null;
alter table public.remsg_conversations drop constraint if exists remsg_conversations_public_username_check;
alter table public.remsg_conversations add constraint remsg_conversations_public_username_check
  check (public_username is null or public_username ~ '^[A-Za-z][A-Za-z0-9_]{4,31}$');
alter table public.remsg_conversations drop constraint if exists remsg_conversations_title_len;
alter table public.remsg_conversations add constraint remsg_conversations_title_len
  check (char_length(title) <= 128 and char_length(description) <= 500);

-- ---------------------------------------------------------------- members
alter table public.remsg_members
  add column if not exists role text not null default 'member',
  add column if not exists last_read_at timestamptz not null default now(),
  add column if not exists muted_until timestamptz,
  add column if not exists pinned_at timestamptz,
  add column if not exists archived boolean not null default false;
alter table public.remsg_members drop constraint if exists remsg_members_role_check;
alter table public.remsg_members add constraint remsg_members_role_check
  check (role in ('owner','admin','member','subscriber'));
-- the creator of a pre-2.0 conversation becomes its owner
update public.remsg_members m set role = 'owner'
  from public.remsg_conversations c
  where c.id = m.conversation_id and c.owner_id = m.user_id and m.role = 'member';

-- ---------------------------------------------------------------- messages
alter table public.remsg_messages drop constraint if exists remsg_messages_body_check;
alter table public.remsg_messages
  add column if not exists kind text not null default 'text',
  add column if not exists media_url text,
  add column if not exists media_meta jsonb not null default '{}'::jsonb,
  add column if not exists reply_to_id uuid references public.remsg_messages(id) on delete set null,
  add column if not exists thread_root_id uuid references public.remsg_messages(id) on delete cascade,
  add column if not exists client_id text,
  add column if not exists edited_at timestamptz,
  add column if not exists deleted_at timestamptz,
  add column if not exists views integer not null default 0,
  add column if not exists comments_count integer not null default 0;
alter table public.remsg_messages drop constraint if exists remsg_messages_kind_check;
alter table public.remsg_messages add constraint remsg_messages_kind_check
  check (kind in ('text','image','file','system'));
alter table public.remsg_messages drop constraint if exists remsg_messages_body_len;
alter table public.remsg_messages add constraint remsg_messages_body_len check (
  char_length(body) <= 10000 and
  (char_length(body) > 0 or media_url is not null or kind = 'system' or deleted_at is not null));
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'remsg_messages_sender_client_uniq') then
    alter table public.remsg_messages add constraint remsg_messages_sender_client_uniq unique (sender_id, client_id);
  end if;
end $$;
create index if not exists remsg_messages_thread_idx on public.remsg_messages(thread_root_id, created_at)
  where thread_root_id is not null;

-- ---------------------------------------------------------------- reactions, views, folders
create table if not exists public.remsg_reactions (
  message_id uuid not null references public.remsg_messages(id) on delete cascade,
  conversation_id uuid not null references public.remsg_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 16),
  created_at timestamptz not null default now(),
  primary key (message_id, user_id, emoji)
);
create index if not exists remsg_reactions_conv_idx on public.remsg_reactions(conversation_id);

create table if not exists public.remsg_post_views (
  message_id uuid not null references public.remsg_messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key (message_id, user_id)
);

create table if not exists public.remsg_folders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 24),
  emoji text,
  kinds text[] not null default '{}',     -- direct | group | channel | unread
  chat_ids uuid[] not null default '{}',
  position double precision not null default extract(epoch from now()),
  created_at timestamptz not null default now()
);
create index if not exists remsg_folders_user_idx on public.remsg_folders(user_id, position);

-- ---------------------------------------------------------------- helpers
create or replace function public.remsg_role(p_conversation uuid)
returns text language sql stable security definer set search_path = '' as $$
  select m.role from public.remsg_members m
  where m.conversation_id = p_conversation and m.user_id = (select auth.uid());
$$;
revoke all on function public.remsg_role(uuid) from public, anon;
grant execute on function public.remsg_role(uuid) to authenticated;

create or replace function private.remsg_can_reach(p_from uuid, p_to uuid, p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_from = p_to or coalesce((
    select case coalesce(p.privacy ->> p_key, 'everyone')
      when 'everyone' then true
      when 'contacts' then exists (select 1 from public.friendships f where f.user_id = p_to and f.friend_id = p_from)
      else false end
    from public.remsg_profiles p where p.user_id = p_to), true);
$$;
revoke all on function private.remsg_can_reach(uuid, uuid, text) from public, anon, authenticated;

-- ---------------------------------------------------------------- RLS
alter table public.remsg_reactions enable row level security;
alter table public.remsg_post_views enable row level security;
alter table public.remsg_folders enable row level security;

drop policy if exists "remsg create own conversations" on public.remsg_conversations;
drop policy if exists "remsg conversations visible to members" on public.remsg_conversations;
create policy "remsg conversations visible to members" on public.remsg_conversations
  for select to authenticated using (public.remsg_is_member(id) or is_public);
revoke insert, update, delete on public.remsg_conversations from authenticated;
grant select on public.remsg_conversations to authenticated;

drop policy if exists "remsg owner adds members" on public.remsg_members;
drop policy if exists "remsg member updates own state" on public.remsg_members;
create policy "remsg member updates own state" on public.remsg_members
  for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
revoke insert, update, delete on public.remsg_members from authenticated;
grant select on public.remsg_members to authenticated;
grant update (last_read_at, muted_until, pinned_at, archived) on public.remsg_members to authenticated;

drop policy if exists "remsg messages visible to members" on public.remsg_messages;
create policy "remsg messages visible to members" on public.remsg_messages
  for select to authenticated using (public.remsg_is_member(conversation_id));
drop policy if exists "remsg members send messages" on public.remsg_messages;
create policy "remsg members send messages" on public.remsg_messages
  for insert to authenticated with check (
    sender_id = (select auth.uid())
    and kind <> 'system' and views = 0 and comments_count = 0 and deleted_at is null
    and public.remsg_is_member(conversation_id)
    and (
      (select c.kind from public.remsg_conversations c where c.id = conversation_id) <> 'channel'
      or public.remsg_role(conversation_id) in ('owner','admin')
      or (thread_root_id is not null and (select c.comments_enabled from public.remsg_conversations c where c.id = conversation_id))
    )
  );
drop policy if exists "remsg sender edits own" on public.remsg_messages;
create policy "remsg sender edits own" on public.remsg_messages
  for update to authenticated using (sender_id = (select auth.uid())) with check (sender_id = (select auth.uid()));
revoke update, delete on public.remsg_messages from authenticated;
grant select, insert on public.remsg_messages to authenticated;
grant update (body, edited_at) on public.remsg_messages to authenticated;

drop policy if exists "remsg reactions visible to members" on public.remsg_reactions;
create policy "remsg reactions visible to members" on public.remsg_reactions
  for select to authenticated using (public.remsg_is_member(conversation_id));
drop policy if exists "remsg react own" on public.remsg_reactions;
create policy "remsg react own" on public.remsg_reactions
  for insert to authenticated with check (
    user_id = (select auth.uid()) and public.remsg_is_member(conversation_id)
    and exists (select 1 from public.remsg_messages m where m.id = message_id and m.conversation_id = remsg_reactions.conversation_id));
drop policy if exists "remsg unreact own" on public.remsg_reactions;
create policy "remsg unreact own" on public.remsg_reactions
  for delete to authenticated using (user_id = (select auth.uid()));
grant select, insert, delete on public.remsg_reactions to authenticated;

drop policy if exists "remsg folders own" on public.remsg_folders;
create policy "remsg folders own" on public.remsg_folders
  for all to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
grant select, insert, update, delete on public.remsg_folders to authenticated;
-- post views are written only by remsg_mark_read (security definer)
revoke all on public.remsg_post_views from anon, authenticated;

-- ---------------------------------------------------------------- triggers
-- Old trigger copied every REMsg message into the Remember activity feed:
-- that flooded «Уведомления» (and would explode for channels). REMsg 2 notifies by itself.
drop trigger if exists notifications_remsg_message_insert on public.remsg_messages;

create or replace function public.remsg_touch_conversation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.thread_root_id is null then
    update public.remsg_conversations set
      updated_at = new.created_at,
      last_message_id = new.id,
      last_message_at = new.created_at,
      last_sender_id = new.sender_id,
      last_message_preview = case
        when new.kind = 'image' and new.body = '' then '🖼 Фото'
        when new.kind = 'image' then '🖼 ' || left(new.body, 140)
        when new.kind = 'file' then '📎 ' || left(coalesce(new.media_meta ->> 'name', 'Файл'), 140)
        else left(new.body, 160) end
    where id = new.conversation_id;
  else
    update public.remsg_messages set comments_count = comments_count + 1 where id = new.thread_root_id;
  end if;
  return new;
end $$;
revoke all on function public.remsg_touch_conversation() from public, anon, authenticated;
drop trigger if exists remsg_message_touch_conversation on public.remsg_messages;
create trigger remsg_message_touch_conversation after insert on public.remsg_messages
  for each row execute function public.remsg_touch_conversation();

create or replace function private.remsg_message_guard()
returns trigger language plpgsql set search_path = '' as $$
begin
  -- an edited message keeps its identity; only body/edited_at may change via the client grant
  if new.body is distinct from old.body and old.deleted_at is null then new.edited_at := now(); end if;
  return new;
end $$;
drop trigger if exists remsg_message_guard on public.remsg_messages;
create trigger remsg_message_guard before update on public.remsg_messages
  for each row execute function private.remsg_message_guard();

create or replace function private.remsg_view_count()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update public.remsg_messages set views = views + 1 where id = new.message_id;
  return new;
end $$;
drop trigger if exists remsg_post_view_count on public.remsg_post_views;
create trigger remsg_post_view_count after insert on public.remsg_post_views
  for each row execute function private.remsg_view_count();

-- backfill previews for existing chats
update public.remsg_conversations c set
  last_message_id = m.id, last_message_at = m.created_at, last_sender_id = m.sender_id,
  last_message_preview = left(m.body, 160)
from (select distinct on (conversation_id) * from public.remsg_messages
      where thread_root_id is null order by conversation_id, created_at desc) m
where m.conversation_id = c.id and c.last_message_id is null;

-- ---------------------------------------------------------------- RPC: profiles
-- Public view of messenger profiles with privacy applied (avatar/last seen).
create or replace function public.remsg_get_profiles(p_ids uuid[])
returns table (
  user_id uuid, nickname text, verified boolean, display_name text, avatar_url text, avatar_color text,
  bio text, accent text, frame text, cover text, emoji_status text, status_text text, birthday date,
  links jsonb, widgets jsonb, last_seen_at timestamptz, last_seen_hidden boolean, has_messenger boolean,
  is_contact boolean)
language sql stable security definer set search_path = '' as $$
  select p.id, p.nickname, p.verified,
    coalesce(nullif(mp.display_name, ''), nullif(p.display_name, ''), p.nickname),
    case when private.remsg_can_reach((select auth.uid()), p.id, 'avatar')
      then coalesce(mp.avatar_url, nullif(p.avatar_url, '')) end,
    coalesce(mp.avatar_color, p.avatar_color, '#3390EC'),
    coalesce(mp.bio, ''), coalesce(mp.accent, '#3390EC'), coalesce(mp.frame, 'none'), coalesce(mp.cover, 'gradient'),
    mp.emoji_status, coalesce(mp.status_text, ''), mp.birthday,
    coalesce(mp.links, '[]'::jsonb), coalesce(mp.widgets, '[]'::jsonb),
    case when private.remsg_can_reach((select auth.uid()), p.id, 'last_seen') then mp.last_seen_at end,
    not private.remsg_can_reach((select auth.uid()), p.id, 'last_seen'),
    mp.user_id is not null,
    exists (select 1 from public.friendships f where f.user_id = (select auth.uid()) and f.friend_id = p.id)
  from public.profiles p
  left join public.remsg_profiles mp on mp.user_id = p.id
  where p.id = any(p_ids) and (select auth.uid()) is not null
  limit 500;
$$;
revoke all on function public.remsg_get_profiles(uuid[]) from public, anon;
grant execute on function public.remsg_get_profiles(uuid[]) to authenticated;

create or replace function public.remsg_search_users(p_query text)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select p.id from public.profiles p
  left join public.remsg_profiles mp on mp.user_id = p.id
  where (select auth.uid()) is not null and char_length(trim(p_query)) >= 2
    and (p.nickname ilike trim(leading '@' from trim(p_query)) || '%'
      or coalesce(nullif(mp.display_name, ''), p.display_name) ilike '%' || trim(p_query) || '%')
  order by (p.nickname ilike trim(leading '@' from trim(p_query))) desc, p.nickname
  limit 30;
$$;
revoke all on function public.remsg_search_users(text) from public, anon;
grant execute on function public.remsg_search_users(text) to authenticated;

create or replace function public.remsg_touch_presence()
returns void language sql security definer set search_path = '' as $$
  update public.remsg_profiles set last_seen_at = now() where user_id = (select auth.uid());
$$;
revoke all on function public.remsg_touch_presence() from public, anon;
grant execute on function public.remsg_touch_presence() to authenticated;

-- ---------------------------------------------------------------- RPC: chats
create or replace function public.remsg_open_direct(p_peer uuid)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); k text; cid uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.profiles where id = p_peer) then raise exception 'user_not_found'; end if;
  k := least(me::text, p_peer::text) || ':' || greatest(me::text, p_peer::text);
  select id into cid from public.remsg_conversations where direct_key = k;
  if cid is null then
    -- adopt a pre-2.0 direct chat between the same two people instead of creating a duplicate
    select c.id into cid from public.remsg_conversations c
      where c.kind = 'direct' and c.direct_key is null
        and exists (select 1 from public.remsg_members a where a.conversation_id = c.id and a.user_id = me)
        and exists (select 1 from public.remsg_members b where b.conversation_id = c.id and b.user_id = p_peer)
        and (select count(*) from public.remsg_members x where x.conversation_id = c.id) = case when me = p_peer then 1 else 2 end
      order by c.created_at limit 1;
    if cid is not null then update public.remsg_conversations set direct_key = k where id = cid; end if;
  end if;
  if cid is null then
    if not private.remsg_can_reach(me, p_peer, 'messages') then raise exception 'privacy_restricted'; end if;
    insert into public.remsg_conversations(kind, title, owner_id, direct_key)
      values ('direct', '', me, k) on conflict (direct_key) where direct_key is not null do nothing
      returning id into cid;
    if cid is null then select id into cid from public.remsg_conversations where direct_key = k; end if;
    insert into public.remsg_members(conversation_id, user_id, role) values (cid, me, 'member') on conflict do nothing;
    if p_peer <> me then
      insert into public.remsg_members(conversation_id, user_id, role) values (cid, p_peer, 'member') on conflict do nothing;
    end if;
  end if;
  return cid;
end $$;
revoke all on function public.remsg_open_direct(uuid) from public, anon;
grant execute on function public.remsg_open_direct(uuid) to authenticated;

create or replace function public.remsg_create_chat(
  p_kind text, p_title text, p_description text default '', p_members uuid[] default '{}',
  p_is_public boolean default false, p_public_username text default null, p_avatar_color text default '#3390EC')
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); cid uuid; u uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if p_kind not in ('group','channel') then raise exception 'bad_kind'; end if;
  if char_length(trim(coalesce(p_title, ''))) = 0 then raise exception 'title_required'; end if;
  insert into public.remsg_conversations(kind, title, description, owner_id, is_public, public_username, avatar_color)
    values (p_kind, trim(p_title), coalesce(p_description, ''), me, coalesce(p_is_public, false),
            nullif(trim(coalesce(p_public_username, '')), ''), coalesce(p_avatar_color, '#3390EC'))
    returning id into cid;
  insert into public.remsg_members(conversation_id, user_id, role) values (cid, me, 'owner');
  foreach u in array coalesce(p_members, '{}') loop
    if u <> me and exists (select 1 from public.profiles where id = u)
       and private.remsg_can_reach(me, u, 'groups') then
      insert into public.remsg_members(conversation_id, user_id, role)
        values (cid, u, case when p_kind = 'channel' then 'subscriber' else 'member' end) on conflict do nothing;
    end if;
  end loop;
  insert into public.remsg_messages(conversation_id, sender_id, kind, body)
    values (cid, me, 'system', case when p_kind = 'channel' then 'Канал создан' else 'Группа создана' end);
  return cid;
end $$;
revoke all on function public.remsg_create_chat(text, text, text, uuid[], boolean, text, text) from public, anon;
grant execute on function public.remsg_create_chat(text, text, text, uuid[], boolean, text, text) to authenticated;

create or replace function public.remsg_update_chat(
  p_chat uuid, p_title text, p_description text, p_avatar_url text, p_avatar_color text,
  p_is_public boolean, p_public_username text, p_comments_enabled boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if public.remsg_role(p_chat) not in ('owner','admin') then raise exception 'forbidden'; end if;
  update public.remsg_conversations set
    title = coalesce(nullif(trim(p_title), ''), title),
    description = coalesce(p_description, description),
    avatar_url = p_avatar_url,
    avatar_color = coalesce(p_avatar_color, avatar_color),
    is_public = coalesce(p_is_public, is_public),
    public_username = nullif(trim(coalesce(p_public_username, '')), ''),
    comments_enabled = coalesce(p_comments_enabled, comments_enabled),
    updated_at = now()
  where id = p_chat and kind <> 'direct';
end $$;
revoke all on function public.remsg_update_chat(uuid, text, text, text, text, boolean, text, boolean) from public, anon;
grant execute on function public.remsg_update_chat(uuid, text, text, text, text, boolean, text, boolean) to authenticated;

create or replace function public.remsg_add_members(p_chat uuid, p_members uuid[])
returns integer language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); k text; u uuid; n integer := 0;
begin
  select kind into k from public.remsg_conversations where id = p_chat;
  if k is null or k = 'direct' then raise exception 'bad_chat'; end if;
  if public.remsg_role(p_chat) not in ('owner','admin') then raise exception 'forbidden'; end if;
  foreach u in array coalesce(p_members, '{}') loop
    if exists (select 1 from public.profiles where id = u) and private.remsg_can_reach(me, u, 'groups') then
      insert into public.remsg_members(conversation_id, user_id, role)
        values (p_chat, u, case when k = 'channel' then 'subscriber' else 'member' end) on conflict do nothing;
      if found then n := n + 1; end if;
    end if;
  end loop;
  return n;
end $$;
revoke all on function public.remsg_add_members(uuid, uuid[]) from public, anon;
grant execute on function public.remsg_add_members(uuid, uuid[]) to authenticated;

create or replace function public.remsg_set_role(p_chat uuid, p_user uuid, p_role text)
returns void language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  if public.remsg_role(p_chat) <> 'owner' then raise exception 'forbidden'; end if;
  if p_role not in ('admin','member','subscriber') then raise exception 'bad_role'; end if;
  select kind into k from public.remsg_conversations where id = p_chat;
  if p_role = 'member' and k = 'channel' then p_role := 'subscriber'; end if;
  if p_role = 'subscriber' and k <> 'channel' then p_role := 'member'; end if;
  update public.remsg_members set role = p_role
    where conversation_id = p_chat and user_id = p_user and role <> 'owner';
end $$;
revoke all on function public.remsg_set_role(uuid, uuid, text) from public, anon;
grant execute on function public.remsg_set_role(uuid, uuid, text) to authenticated;

-- Remove a member (owner/admin) or leave (self). An owner who leaves hands the chat over.
create or replace function public.remsg_remove_member(p_chat uuid, p_user uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); my_role text := public.remsg_role(p_chat); their_role text; heir uuid;
begin
  select role into their_role from public.remsg_members where conversation_id = p_chat and user_id = p_user;
  if their_role is null then return; end if;
  if p_user <> me then
    if my_role not in ('owner','admin') or their_role = 'owner' or (my_role = 'admin' and their_role = 'admin') then
      raise exception 'forbidden';
    end if;
  end if;
  delete from public.remsg_members where conversation_id = p_chat and user_id = p_user;
  if their_role = 'owner' then
    select user_id into heir from public.remsg_members where conversation_id = p_chat
      order by (role = 'admin') desc, joined_at limit 1;
    if heir is null then
      delete from public.remsg_conversations where id = p_chat;
    else
      update public.remsg_members set role = 'owner' where conversation_id = p_chat and user_id = heir;
      update public.remsg_conversations set owner_id = heir where id = p_chat;
    end if;
  end if;
end $$;
revoke all on function public.remsg_remove_member(uuid, uuid) from public, anon;
grant execute on function public.remsg_remove_member(uuid, uuid) to authenticated;

create or replace function public.remsg_join_public(p_chat uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare k text;
begin
  select kind into k from public.remsg_conversations where id = p_chat and is_public;
  if k is null then raise exception 'not_public'; end if;
  insert into public.remsg_members(conversation_id, user_id, role)
    values (p_chat, (select auth.uid()), case when k = 'channel' then 'subscriber' else 'member' end)
    on conflict do nothing;
end $$;
revoke all on function public.remsg_join_public(uuid) from public, anon;
grant execute on function public.remsg_join_public(uuid) to authenticated;

create or replace function public.remsg_mark_read(p_chat uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); prev timestamptz;
begin
  select last_read_at into prev from public.remsg_members where conversation_id = p_chat and user_id = me;
  if prev is null then return; end if;
  update public.remsg_members set last_read_at = now() where conversation_id = p_chat and user_id = me;
  insert into public.remsg_post_views(message_id, user_id)
    select m.id, me from public.remsg_messages m
    join public.remsg_conversations c on c.id = m.conversation_id and c.kind = 'channel'
    where m.conversation_id = p_chat and m.thread_root_id is null and m.kind <> 'system'
      and m.created_at > prev - interval '1 second'
    order by m.created_at desc limit 200
    on conflict do nothing;
end $$;
revoke all on function public.remsg_mark_read(uuid) from public, anon;
grant execute on function public.remsg_mark_read(uuid) to authenticated;

create or replace function public.remsg_delete_message(p_message uuid)
returns void language plpgsql security definer set search_path = '' as $$
declare m record;
begin
  select id, conversation_id, sender_id into m from public.remsg_messages where id = p_message;
  if m.id is null then return; end if;
  if m.sender_id <> (select auth.uid()) and coalesce(public.remsg_role(m.conversation_id), '') not in ('owner','admin') then
    raise exception 'forbidden';
  end if;
  update public.remsg_messages set body = '', media_url = null, media_meta = '{}'::jsonb, deleted_at = now()
    where id = p_message;
end $$;
revoke all on function public.remsg_delete_message(uuid) from public, anon;
grant execute on function public.remsg_delete_message(uuid) to authenticated;

-- One round trip for the chat list: conversation + my membership + unread + direct peer.
create or replace function public.remsg_chat_list()
returns table (
  id uuid, kind text, title text, description text, avatar_url text, avatar_color text, is_public boolean,
  public_username text, owner_id uuid, comments_enabled boolean, created_at timestamptz,
  last_message_id uuid, last_message_at timestamptz, last_message_preview text, last_sender_id uuid,
  role text, last_read_at timestamptz, muted_until timestamptz, pinned_at timestamptz, archived boolean,
  unread integer, members_count integer, peer_id uuid, peer_last_read_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.title, c.description, c.avatar_url, c.avatar_color, c.is_public, c.public_username,
    c.owner_id, c.comments_enabled, c.created_at, c.last_message_id, c.last_message_at, c.last_message_preview,
    c.last_sender_id, m.role, m.last_read_at, m.muted_until, m.pinned_at, m.archived,
    (select count(*)::int from public.remsg_messages x
       where x.conversation_id = c.id and x.thread_root_id is null and x.sender_id <> m.user_id
         and x.created_at > m.last_read_at and x.deleted_at is null),
    (select count(*)::int from public.remsg_members y where y.conversation_id = c.id),
    peer.user_id, peer.last_read_at
  from public.remsg_members m
  join public.remsg_conversations c on c.id = m.conversation_id
  left join lateral (
    select o.user_id, o.last_read_at from public.remsg_members o
    where c.kind = 'direct' and o.conversation_id = c.id and o.user_id <> m.user_id limit 1) peer on true
  where m.user_id = (select auth.uid());
$$;
revoke all on function public.remsg_chat_list() from public, anon;
grant execute on function public.remsg_chat_list() to authenticated;

create or replace function public.remsg_find_public(p_query text)
returns table (id uuid, kind text, title text, description text, public_username text, avatar_url text,
  avatar_color text, members_count integer)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.title, c.description, c.public_username, c.avatar_url, c.avatar_color,
    (select count(*)::int from public.remsg_members y where y.conversation_id = c.id)
  from public.remsg_conversations c
  where c.is_public and (select auth.uid()) is not null and char_length(trim(p_query)) >= 2
    and (c.public_username ilike trim(leading '@' from trim(p_query)) || '%' or c.title ilike '%' || trim(p_query) || '%')
  order by c.title limit 20;
$$;
revoke all on function public.remsg_find_public(text) from public, anon;
grant execute on function public.remsg_find_public(text) to authenticated;

-- ---------------------------------------------------------------- storage
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('remsg-media', 'remsg-media', true, 10485760,
        array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do nothing;
drop policy if exists "remsg media upload" on storage.objects;
create policy "remsg media upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'remsg-media' and (
    ((storage.foldername(name))[1] = 'u' and (storage.foldername(name))[2] = (select auth.uid())::text)
    or ((storage.foldername(name))[1] = 'c' and public.remsg_is_member(((storage.foldername(name))[2])::uuid))
  ));
drop policy if exists "remsg media read" on storage.objects;
create policy "remsg media read" on storage.objects for select using (bucket_id = 'remsg-media');

-- ---------------------------------------------------------------- realtime
do $$
declare t text;
begin
  foreach t in array array['remsg_messages','remsg_members','remsg_reactions','remsg_conversations'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;
alter table public.remsg_messages replica identity full;
alter table public.remsg_members replica identity full;
alter table public.remsg_reactions replica identity full;

-- marker for the app: lets the client detect whether this migration was applied
create or replace function public.remsg_schema_version() returns integer
language sql immutable as $$ select 2 $$;
grant execute on function public.remsg_schema_version() to authenticated, anon;
