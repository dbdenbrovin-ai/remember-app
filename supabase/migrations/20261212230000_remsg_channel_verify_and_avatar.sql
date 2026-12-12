-- REMsg 1.0.1: channel verified badges (granted only by @mih) + channel avatars for every owner/admin.
-- Idempotent: safe to run more than once in the Supabase SQL Editor.

-- ---------------------------------------------------------------- column
alter table public.remsg_conversations
  add column if not exists is_verified boolean not null default false;
alter table public.remsg_conversations drop constraint if exists remsg_conversations_avatar_url_len;
alter table public.remsg_conversations add constraint remsg_conversations_avatar_url_len
  check (avatar_url is null or char_length(avatar_url) <= 1000);
-- clients never write the table directly (only via security definer RPCs)
revoke insert, update, delete on public.remsg_conversations from authenticated, anon;

-- ---------------------------------------------------------------- verify (only @mih)
create or replace function public.remsg_set_chat_verified(p_chat_id uuid, p_verified boolean)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); k text;
begin
  if me is null or not exists (
    select 1 from public.profiles p where p.id = me and lower(p.nickname) = 'mih') then
    raise exception 'Only @mih can verify channels';
  end if;
  select c.kind into k from public.remsg_conversations c where c.id = p_chat_id;
  if k is null then raise exception 'Channel not found'; end if;
  if k <> 'channel' then raise exception 'Only channels can be verified'; end if;
  update public.remsg_conversations set is_verified = coalesce(p_verified, false), updated_at = now()
    where id = p_chat_id;
  return coalesce(p_verified, false);
end $$;
revoke all on function public.remsg_set_chat_verified(uuid, boolean) from public, anon;
grant execute on function public.remsg_set_chat_verified(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------- create chat with avatar
drop function if exists public.remsg_create_chat(text, text, text, uuid[], boolean, text, text);
create or replace function public.remsg_create_chat(
  p_kind text, p_title text, p_description text default '', p_members uuid[] default '{}',
  p_is_public boolean default false, p_public_username text default null, p_avatar_color text default '#3390EC',
  p_avatar_url text default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); cid uuid; u uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if p_kind not in ('group','channel') then raise exception 'bad_kind'; end if;
  if char_length(trim(coalesce(p_title, ''))) = 0 then raise exception 'title_required'; end if;
  insert into public.remsg_conversations(kind, title, description, owner_id, is_public, public_username, avatar_color, avatar_url)
    values (p_kind, trim(p_title), coalesce(p_description, ''), me, coalesce(p_is_public, false),
            nullif(trim(coalesce(p_public_username, '')), ''), coalesce(p_avatar_color, '#3390EC'),
            nullif(trim(coalesce(p_avatar_url, '')), ''))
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
revoke all on function public.remsg_create_chat(text, text, text, uuid[], boolean, text, text, text) from public, anon;
grant execute on function public.remsg_create_chat(text, text, text, uuid[], boolean, text, text, text) to authenticated;

-- ---------------------------------------------------------------- edit chat (owner/admin; avatar null = remove)
create or replace function public.remsg_update_chat(
  p_chat uuid, p_title text, p_description text, p_avatar_url text, p_avatar_color text,
  p_is_public boolean, p_public_username text, p_comments_enabled boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if coalesce(public.remsg_role(p_chat), '') not in ('owner','admin') then raise exception 'forbidden'; end if;
  update public.remsg_conversations set
    title = coalesce(nullif(trim(p_title), ''), title),
    description = coalesce(p_description, description),
    avatar_url = nullif(trim(coalesce(p_avatar_url, '')), ''),
    avatar_color = coalesce(p_avatar_color, avatar_color),
    is_public = coalesce(p_is_public, is_public),
    public_username = nullif(trim(coalesce(p_public_username, '')), ''),
    comments_enabled = coalesce(p_comments_enabled, comments_enabled),
    updated_at = now()
  where id = p_chat and kind <> 'direct';
end $$;
revoke all on function public.remsg_update_chat(uuid, text, text, text, text, boolean, text, boolean) from public, anon;
grant execute on function public.remsg_update_chat(uuid, text, text, text, text, boolean, text, boolean) to authenticated;

-- ---------------------------------------------------------------- chat list (+ is_verified)
drop function if exists public.remsg_chat_list();
create or replace function public.remsg_chat_list()
returns table (
  id uuid, kind text, title text, description text, avatar_url text, avatar_color text, is_public boolean,
  public_username text, owner_id uuid, comments_enabled boolean, created_at timestamptz,
  last_message_id uuid, last_message_at timestamptz, last_message_preview text, last_sender_id uuid,
  role text, last_read_at timestamptz, muted_until timestamptz, pinned_at timestamptz, archived boolean,
  unread integer, members_count integer, peer_id uuid, peer_last_read_at timestamptz, is_verified boolean)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.title, c.description, c.avatar_url, c.avatar_color, c.is_public, c.public_username,
    c.owner_id, c.comments_enabled, c.created_at, c.last_message_id, c.last_message_at, c.last_message_preview,
    c.last_sender_id, m.role, m.last_read_at, m.muted_until, m.pinned_at, m.archived,
    (select count(*)::int from public.remsg_messages x
       where x.conversation_id = c.id and x.thread_root_id is null and x.sender_id <> m.user_id
         and x.created_at > m.last_read_at and x.deleted_at is null),
    (select count(*)::int from public.remsg_members y where y.conversation_id = c.id),
    peer.user_id, peer.last_read_at, c.is_verified
  from public.remsg_members m
  join public.remsg_conversations c on c.id = m.conversation_id
  left join lateral (
    select o.user_id, o.last_read_at from public.remsg_members o
    where c.kind = 'direct' and o.conversation_id = c.id and o.user_id <> m.user_id limit 1) peer on true
  where m.user_id = (select auth.uid());
$$;
revoke all on function public.remsg_chat_list() from public, anon;
grant execute on function public.remsg_chat_list() to authenticated;

-- ---------------------------------------------------------------- public search (+ is_verified)
drop function if exists public.remsg_find_public(text);
create or replace function public.remsg_find_public(p_query text)
returns table (id uuid, kind text, title text, description text, public_username text, avatar_url text,
  avatar_color text, members_count integer, is_verified boolean)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.title, c.description, c.public_username, c.avatar_url, c.avatar_color,
    (select count(*)::int from public.remsg_members y where y.conversation_id = c.id), c.is_verified
  from public.remsg_conversations c
  where c.is_public and (select auth.uid()) is not null and char_length(trim(p_query)) >= 2
    and (c.public_username ilike trim(leading '@' from trim(p_query)) || '%' or c.title ilike '%' || trim(p_query) || '%')
  order by c.is_verified desc, c.title limit 20;
$$;
revoke all on function public.remsg_find_public(text) from public, anon;
grant execute on function public.remsg_find_public(text) to authenticated;

-- ---------------------------------------------------------------- storage: avatars for any authenticated user
-- Upload paths: u/<my uid>/... (own files, incl. a channel avatar picked before the channel exists)
--               c/<chat id>/... (members of that chat).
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
-- upsert:true needs UPDATE on objects the user owns
drop policy if exists "remsg media update own" on storage.objects;
create policy "remsg media update own" on storage.objects for update to authenticated
  using (bucket_id = 'remsg-media' and owner_id = (select auth.uid())::text)
  with check (bucket_id = 'remsg-media' and owner_id = (select auth.uid())::text);
drop policy if exists "remsg media delete own" on storage.objects;
create policy "remsg media delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'remsg-media' and owner_id = (select auth.uid())::text);
drop policy if exists "remsg media read" on storage.objects;
create policy "remsg media read" on storage.objects for select using (bucket_id = 'remsg-media');

-- ---------------------------------------------------------------- archive (already per member; make sure it exists)
alter table public.remsg_members add column if not exists archived boolean not null default false;
grant update (last_read_at, muted_until, pinned_at, archived) on public.remsg_members to authenticated;

-- ---------------------------------------------------------------- marker
create or replace function public.remsg_schema_version() returns integer
language sql immutable as $$ select 3 $$;
grant execute on function public.remsg_schema_version() to authenticated, anon;

notify pgrst, 'reload schema';
