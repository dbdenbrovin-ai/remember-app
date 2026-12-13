-- =====================================================================
-- REMsg 1.2.0: контакты (как в Telegram), смена @username, официальные боты
-- @remsg (коды входа) и @Stickers (стикерпаки и эмодзи-паки), сеансы устройств,
-- контрольный вопрос (спрашивается на экране входа), эмодзи-статус.
-- Idempotent: safe to run more than once in Supabase → SQL Editor.
-- Requires 20261203120000_remsg_v2_telegram.sql and 20261212230000_remsg_channel_verify_and_avatar.sql.
-- Usernames live in public.profiles.nickname (citext, unique) — that is the handle every
-- REMsg RPC already uses, so remsg_update_username changes it there.
-- =====================================================================

create schema if not exists private;
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- =====================================================================
-- 1. Contacts
-- =====================================================================
create table if not exists public.remsg_contacts (
  owner_id uuid not null references auth.users(id) on delete cascade,
  contact_user_id uuid not null references auth.users(id) on delete cascade,
  first_name text not null,
  last_name text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (owner_id, contact_user_id)
);
alter table public.remsg_contacts drop constraint if exists remsg_contacts_names_len;
alter table public.remsg_contacts add constraint remsg_contacts_names_len
  check (char_length(first_name) between 1 and 64 and char_length(last_name) <= 64);
alter table public.remsg_contacts drop constraint if exists remsg_contacts_not_self;
alter table public.remsg_contacts add constraint remsg_contacts_not_self check (owner_id <> contact_user_id);
create index if not exists remsg_contacts_contact_idx on public.remsg_contacts(contact_user_id);
alter table public.remsg_contacts enable row level security;
drop policy if exists "remsg contacts own" on public.remsg_contacts;
create policy "remsg contacts own" on public.remsg_contacts
  for all to authenticated using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
revoke all on public.remsg_contacts from anon;
grant select, insert, update, delete on public.remsg_contacts to authenticated;

create or replace function public.remsg_upsert_contact(p_contact_user_id uuid, p_first_name text, p_last_name text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); f text := left(trim(coalesce(p_first_name, '')), 64); l text := left(trim(coalesce(p_last_name, '')), 64);
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if p_contact_user_id is null or p_contact_user_id = me then raise exception 'bad_contact'; end if;
  if f = '' then raise exception 'first_name_required'; end if;
  if not exists (select 1 from public.profiles where id = p_contact_user_id) then raise exception 'user_not_found'; end if;
  insert into public.remsg_contacts(owner_id, contact_user_id, first_name, last_name)
    values (me, p_contact_user_id, f, l)
    on conflict (owner_id, contact_user_id) do update
      set first_name = excluded.first_name, last_name = excluded.last_name, updated_at = now();
  return jsonb_build_object('ok', true, 'contact_user_id', p_contact_user_id, 'first_name', f, 'last_name', l);
end $$;
revoke all on function public.remsg_upsert_contact(uuid, text, text) from public, anon;
grant execute on function public.remsg_upsert_contact(uuid, text, text) to authenticated;

create or replace function public.remsg_delete_contact(p_contact_user_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then raise exception 'not_authenticated'; end if;
  delete from public.remsg_contacts where owner_id = me and contact_user_id = p_contact_user_id;
  return found;
end $$;
revoke all on function public.remsg_delete_contact(uuid) from public, anon;
grant execute on function public.remsg_delete_contact(uuid) to authenticated;

drop function if exists public.remsg_list_contacts();
create or replace function public.remsg_list_contacts()
returns table (contact_user_id uuid, first_name text, last_name text, nickname text, created_at timestamptz, updated_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select c.contact_user_id, c.first_name, c.last_name, p.nickname::text, c.created_at, c.updated_at
  from public.remsg_contacts c
  left join public.profiles p on p.id = c.contact_user_id
  where c.owner_id = (select auth.uid())
  order by lower(c.first_name), lower(c.last_name)
  limit 5000;
$$;
revoke all on function public.remsg_list_contacts() from public, anon;
grant execute on function public.remsg_list_contacts() to authenticated;

-- privacy «Мои контакты»: Remember friends OR people the target saved as REMsg contacts (like Telegram).
create or replace function private.remsg_can_reach(p_from uuid, p_to uuid, p_key text)
returns boolean language sql stable security definer set search_path = '' as $$
  select p_from = p_to or coalesce((
    select case coalesce(p.privacy ->> p_key, 'everyone')
      when 'everyone' then true
      when 'contacts' then exists (select 1 from public.friendships f where f.user_id = p_to and f.friend_id = p_from)
                        or exists (select 1 from public.remsg_contacts k where k.owner_id = p_to and k.contact_user_id = p_from)
      else false end
    from public.remsg_profiles p where p.user_id = p_to), true);
$$;
revoke all on function private.remsg_can_reach(uuid, uuid, text) from public, anon, authenticated;

-- =====================================================================
-- 2. Change @username (public.profiles.nickname)
-- =====================================================================
create or replace function private.remsg_reserved_username(p text)
returns boolean language sql immutable set search_path = '' as $$
  select lower(coalesce(p, '')) in ('remsg', 'stickers', 'admin', 'support', 'system', 'bot');
$$;

-- Guard also direct profile edits: reserved names and «mih» (the verifier) cannot be taken.
create or replace function private.remsg_guard_nickname()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.nickname is distinct from old.nickname then
    if private.remsg_reserved_username(new.nickname::text) then raise exception 'username_reserved'; end if;
    if lower(new.nickname::text) = 'mih' and lower(old.nickname::text) <> 'mih' then raise exception 'username_reserved'; end if;
  end if;
  return new;
end $$;
drop trigger if exists remsg_guard_nickname on public.profiles;
create trigger remsg_guard_nickname before update of nickname on public.profiles
  for each row execute function private.remsg_guard_nickname();

create or replace function public.remsg_update_username(p_username text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); u text := lower(trim(leading '@' from trim(coalesce(p_username, '')))); cur text;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if u !~ '^[a-z0-9_]{3,24}$' then return jsonb_build_object('ok', false, 'error', 'username_invalid'); end if;
  select nickname::text into cur from public.profiles where id = me;
  if cur is null then return jsonb_build_object('ok', false, 'error', 'user_not_found'); end if;
  if lower(cur) = u then
    if cur <> u then
      begin
        update public.profiles set nickname = u where id = me;
      exception when others then null;
      end;
    end if;
    return jsonb_build_object('ok', true, 'username', u);
  end if;
  if private.remsg_reserved_username(u) or u = 'mih' then return jsonb_build_object('ok', false, 'error', 'username_reserved'); end if;
  if exists (select 1 from public.profiles where lower(nickname::text) = u and id <> me)
     or exists (select 1 from public.remsg_conversations where lower(public_username) = u) then
    return jsonb_build_object('ok', false, 'error', 'username_taken');
  end if;
  begin
    update public.profiles set nickname = u where id = me;
  exception
    when unique_violation then return jsonb_build_object('ok', false, 'error', 'username_taken');
    when check_violation then return jsonb_build_object('ok', false, 'error', 'username_invalid');
  end;
  return jsonb_build_object('ok', true, 'username', u);
end $$;
revoke all on function public.remsg_update_username(text) from public, anon;
grant execute on function public.remsg_update_username(text) to authenticated;

-- =====================================================================
-- 3. Official verified bots: @remsg and @Stickers
-- Bot messages are rows with sender_id = the user and sender_bot = 'remsg' | 'stickers';
-- clients render them as incoming messages from the verified bot.
-- =====================================================================
alter table public.remsg_conversations drop constraint if exists remsg_conversations_kind_check;
alter table public.remsg_conversations add constraint remsg_conversations_kind_check
  check (kind in ('direct','group','channel','bot'));
alter table public.remsg_conversations add column if not exists bot_handle text;
alter table public.remsg_conversations drop constraint if exists remsg_conversations_bot_handle_check;
alter table public.remsg_conversations add constraint remsg_conversations_bot_handle_check
  check (bot_handle is null or (bot_handle in ('remsg','stickers') and kind = 'bot'));
create unique index if not exists remsg_conversations_bot_uidx
  on public.remsg_conversations(owner_id, bot_handle) where bot_handle is not null;

alter table public.remsg_messages add column if not exists sender_bot text;
alter table public.remsg_messages drop constraint if exists remsg_messages_sender_bot_check;
alter table public.remsg_messages add constraint remsg_messages_sender_bot_check
  check (sender_bot is null or sender_bot in ('remsg','stickers'));
alter table public.remsg_messages drop constraint if exists remsg_messages_kind_check;
alter table public.remsg_messages add constraint remsg_messages_kind_check
  check (kind in ('text','image','file','system','sticker'));

-- clients may never forge bot messages or edit them
drop policy if exists "remsg members send messages" on public.remsg_messages;
create policy "remsg members send messages" on public.remsg_messages
  for insert to authenticated with check (
    sender_id = (select auth.uid())
    and sender_bot is null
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
  for update to authenticated using (sender_id = (select auth.uid()) and sender_bot is null)
  with check (sender_id = (select auth.uid()) and sender_bot is null);

-- chat list preview: stickers, custom emoji tokens; bot messages do not count as «mine»
create or replace function public.remsg_touch_conversation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.thread_root_id is null then
    update public.remsg_conversations set
      updated_at = new.created_at,
      last_message_id = new.id,
      last_message_at = new.created_at,
      last_sender_id = case when new.sender_bot is null then new.sender_id end,
      last_message_preview = case
        when new.kind = 'image' and new.body = '' then '🖼 Фото'
        when new.kind = 'image' then '🖼 ' || left(regexp_replace(new.body, '\[ce:[^\]]*\]', '✨', 'g'), 140)
        when new.kind = 'file' then '📎 ' || left(coalesce(new.media_meta ->> 'name', 'Файл'), 140)
        when new.kind = 'sticker' then trim(coalesce(new.media_meta ->> 'emoji', '') || ' Стикер')
        else left(regexp_replace(new.body, '\[ce:[^\]]*\]', '✨', 'g'), 160) end
    where id = new.conversation_id;
  else
    update public.remsg_messages set comments_count = comments_count + 1 where id = new.thread_root_id;
  end if;
  return new;
end $$;
revoke all on function public.remsg_touch_conversation() from public, anon, authenticated;

create or replace function private.remsg_bot_title(p_handle text) returns text
language sql immutable set search_path = '' as $$
  select case p_handle when 'remsg' then 'REMsg' when 'stickers' then 'Stickers' end;
$$;

-- Find or create the user's chat with an official bot (no auth.uid() inside — usable from other RPCs).
create or replace function private.remsg_ensure_bot_chat(p_user uuid, p_handle text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare h text := lower(trim(leading '@' from trim(coalesce(p_handle, '')))); cid uuid; descr text; col text; welcome text;
begin
  if p_user is null then raise exception 'not_authenticated'; end if;
  if h = 'remsg' then
    descr := 'Официальный бот REMsg: коды входа и уведомления безопасности.';
    col := '#3390EC';
    welcome := E'👋 Привет! Я официальный бот REMsg.\n\nСюда приходят коды для входа в ваш аккаунт с новых устройств. Никому не сообщайте эти коды — сотрудники REMsg никогда их не спрашивают.\n\nЕсли у вас не будет доступа к своим устройствам, войти можно по контрольному вопросу — его задают прямо на экране входа (Настройки → Конфиденциальность → Контрольный вопрос).';
  elsif h = 'stickers' then
    descr := 'Создавайте свои стикерпаки и эмодзи-паки и делитесь ими со всеми.';
    col := '#FF9500';
    welcome := E'🎨 Привет! Я помогу создать свои стикеры и эмодзи.\n\n/newpack — новый стикерпак\n/newemojipack — новый эмодзи-пак\n/addsticker — добавить картинку в пак\n/mypacks — мои паки\n/publish — опубликовать пак для всех\n/delpack — удалить пак\n\nОпубликованные паки сразу появляются у всех в панели «Эмодзи / Стикеры», а свои эмодзи можно поставить в статус.';
  else
    raise exception 'bot_not_found';
  end if;
  select id into cid from public.remsg_conversations where owner_id = p_user and bot_handle = h limit 1;
  if cid is null then
    begin
      insert into public.remsg_conversations(kind, title, description, owner_id, avatar_color, bot_handle, is_verified)
        values ('bot', private.remsg_bot_title(h), descr, p_user, col, h, true)
        returning id into cid;
      -- read marker just before the welcome, so it shows as 1 unread
      insert into public.remsg_members(conversation_id, user_id, role, last_read_at)
        values (cid, p_user, 'member', now() - interval '1 second') on conflict do nothing;
      insert into public.remsg_messages(conversation_id, sender_id, kind, body, sender_bot)
        values (cid, p_user, 'text', welcome, h);
      return cid;
    exception when unique_violation then
      select id into cid from public.remsg_conversations where owner_id = p_user and bot_handle = h limit 1;
    end;
  end if;
  insert into public.remsg_members(conversation_id, user_id, role) values (cid, p_user, 'member') on conflict do nothing;
  return cid;
end $$;
revoke all on function private.remsg_ensure_bot_chat(uuid, text) from public, anon, authenticated;

create or replace function public.remsg_open_bot_chat(p_bot_handle text)
returns uuid language plpgsql security definer set search_path = '' as $$
begin
  return private.remsg_ensure_bot_chat((select auth.uid()), p_bot_handle);
end $$;
revoke all on function public.remsg_open_bot_chat(text) from public, anon;
grant execute on function public.remsg_open_bot_chat(text) to authenticated;

-- Bot replies for the interactive @Stickers chat (client-driven commands). For @remsg the body is
-- ignored and a fixed help text is posted, so login-code messages can never be forged.
create or replace function public.remsg_bot_reply(p_bot_handle text, p_body text, p_meta jsonb default '{}'::jsonb)
returns uuid language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); h text := lower(trim(leading '@' from trim(coalesce(p_bot_handle, '')))); cid uuid; mid uuid; b text; m jsonb;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  cid := private.remsg_ensure_bot_chat(me, h);
  if h = 'remsg' then
    b := E'Я присылаю только коды входа и уведомления безопасности 🔐\n\nКонтрольный вопрос можно задать или изменить в Настройки → Конфиденциальность.';
    m := '{}'::jsonb;
  else
    b := left(trim(coalesce(p_body, '')), 4000);
    if b = '' then raise exception 'empty_body'; end if;
    m := coalesce(p_meta, '{}'::jsonb) - 'login_code';
    if jsonb_typeof(m) <> 'object' or char_length(m::text) > 4000 then m := '{}'::jsonb; end if;
  end if;
  insert into public.remsg_messages(conversation_id, sender_id, kind, body, sender_bot, media_meta)
    values (cid, me, 'text', b, h, m) returning id into mid;
  return mid;
end $$;
revoke all on function public.remsg_bot_reply(text, text, jsonb) from public, anon;
grant execute on function public.remsg_bot_reply(text, text, jsonb) to authenticated;

-- chat list (+ bot_handle; bot messages count as unread)
drop function if exists public.remsg_chat_list();
create or replace function public.remsg_chat_list()
returns table (
  id uuid, kind text, title text, description text, avatar_url text, avatar_color text, is_public boolean,
  public_username text, owner_id uuid, comments_enabled boolean, created_at timestamptz,
  last_message_id uuid, last_message_at timestamptz, last_message_preview text, last_sender_id uuid,
  role text, last_read_at timestamptz, muted_until timestamptz, pinned_at timestamptz, archived boolean,
  unread integer, members_count integer, peer_id uuid, peer_last_read_at timestamptz, is_verified boolean,
  bot_handle text)
language sql stable security definer set search_path = '' as $$
  select c.id, c.kind, c.title, c.description, c.avatar_url, c.avatar_color, c.is_public, c.public_username,
    c.owner_id, c.comments_enabled, c.created_at, c.last_message_id, c.last_message_at, c.last_message_preview,
    c.last_sender_id, m.role, m.last_read_at, m.muted_until, m.pinned_at, m.archived,
    (select count(*)::int from public.remsg_messages x
       where x.conversation_id = c.id and x.thread_root_id is null
         and (x.sender_id <> m.user_id or x.sender_bot is not null)
         and x.created_at > m.last_read_at and x.deleted_at is null),
    (select count(*)::int from public.remsg_members y where y.conversation_id = c.id),
    peer.user_id, peer.last_read_at, c.is_verified, c.bot_handle
  from public.remsg_members m
  join public.remsg_conversations c on c.id = m.conversation_id
  left join lateral (
    select o.user_id, o.last_read_at from public.remsg_members o
    where c.kind = 'direct' and o.conversation_id = c.id and o.user_id <> m.user_id limit 1) peer on true
  where m.user_id = (select auth.uid());
$$;
revoke all on function public.remsg_chat_list() from public, anon;
grant execute on function public.remsg_chat_list() to authenticated;

-- public search (+ official bots first). For a bot the id is the user's bot chat if it exists,
-- otherwise a placeholder — clients call remsg_open_bot_chat(bot_handle) on tap.
drop function if exists public.remsg_find_public(text);
create or replace function public.remsg_find_public(p_query text)
returns table (id uuid, kind text, title text, description text, public_username text, avatar_url text,
  avatar_color text, members_count integer, is_verified boolean, bot_handle text)
language sql stable security definer set search_path = '' as $$
  select x.id, x.kind, x.title, x.description, x.public_username, x.avatar_url, x.avatar_color, x.members_count, x.is_verified, x.bot_handle
  from (
    select coalesce((select c.id from public.remsg_conversations c
                      where c.owner_id = (select auth.uid()) and c.bot_handle = b.handle limit 1), b.placeholder) as id,
      'bot'::text as kind, b.title, b.descr as description, b.handle as public_username, null::text as avatar_url,
      b.color as avatar_color, 0 as members_count, true as is_verified, b.handle as bot_handle, 0 as ord
    from (values
      ('remsg', 'REMsg', 'Официальный бот REMsg: коды входа и безопасность', '#3390EC', '00000000-0000-0000-0000-0000000000b1'::uuid),
      ('stickers', 'Stickers', 'Свои стикерпаки и эмодзи-паки', '#FF9500', '00000000-0000-0000-0000-0000000000b2'::uuid)
    ) as b(handle, title, descr, color, placeholder)
    where (select auth.uid()) is not null
      and char_length(trim(leading '@' from trim(coalesce(p_query, '')))) >= 2
      and (b.handle like lower(trim(leading '@' from trim(p_query))) || '%'
        or lower(b.title) like lower(trim(leading '@' from trim(p_query))) || '%')
    union all
    select c.id, c.kind, c.title, c.description, c.public_username, c.avatar_url, c.avatar_color,
      (select count(*)::int from public.remsg_members y where y.conversation_id = c.id), c.is_verified, c.bot_handle, 1
    from public.remsg_conversations c
    where c.is_public and c.kind in ('group','channel') and (select auth.uid()) is not null and char_length(trim(p_query)) >= 2
      and (c.public_username ilike trim(leading '@' from trim(p_query)) || '%' or c.title ilike '%' || trim(p_query) || '%')
  ) x
  order by x.ord, x.is_verified desc, x.title
  limit 22;
$$;
revoke all on function public.remsg_find_public(text) from public, anon;
grant execute on function public.remsg_find_public(text) to authenticated;

-- people search: never return users squatting the bots' names above the bots (bots come from remsg_find_public)
create or replace function public.remsg_search_users(p_query text)
returns setof uuid language sql stable security definer set search_path = '' as $$
  select p.id from public.profiles p
  left join public.remsg_profiles mp on mp.user_id = p.id
  where (select auth.uid()) is not null and char_length(trim(p_query)) >= 2
    and (p.nickname ilike trim(leading '@' from trim(p_query)) || '%'
      or coalesce(nullif(mp.display_name, ''), p.display_name) ilike '%' || trim(p_query) || '%'
      or exists (select 1 from public.remsg_contacts k where k.owner_id = (select auth.uid()) and k.contact_user_id = p.id
                 and (k.first_name || ' ' || k.last_name) ilike '%' || trim(p_query) || '%'))
  order by (p.nickname ilike trim(leading '@' from trim(p_query))) desc, p.nickname
  limit 30;
$$;
revoke all on function public.remsg_search_users(text) from public, anon;
grant execute on function public.remsg_search_users(text) to authenticated;

-- =====================================================================
-- 4. Device sessions, @remsg login codes, on-screen security question
-- =====================================================================
create table if not exists public.remsg_device_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null,
  device_name text not null default '',
  platform text not null default '',
  verified boolean not null default false,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (user_id, device_id)
);
create table if not exists public.remsg_security_questions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  question text not null,
  answer_hash text not null,
  updated_at timestamptz not null default now()
);
alter table public.remsg_security_questions
  add column if not exists failed_attempts integer not null default 0,
  add column if not exists locked_until timestamptz;
create table if not exists public.remsg_login_codes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null,
  code_hash text not null,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.remsg_login_codes add column if not exists attempts integer not null default 0;
create index if not exists remsg_login_codes_lookup_idx on public.remsg_login_codes(user_id, device_id, created_at desc);

alter table public.remsg_device_sessions enable row level security;
alter table public.remsg_security_questions enable row level security;
alter table public.remsg_login_codes enable row level security;
drop policy if exists "remsg device sessions own read" on public.remsg_device_sessions;
create policy "remsg device sessions own read" on public.remsg_device_sessions
  for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.remsg_device_sessions from anon, authenticated;
grant select on public.remsg_device_sessions to authenticated;
-- answer hashes and code hashes are never readable by clients
revoke all on public.remsg_security_questions from anon, authenticated;
revoke all on public.remsg_login_codes from anon, authenticated;

create or replace function private.remsg_norm_answer(p text) returns text
language sql immutable set search_path = '' as $$
  select replace(lower(regexp_replace(trim(coalesce(p, '')), '\s+', ' ', 'g')), 'ё', 'е');
$$;

create or replace function private.remsg_mark_device(p_user uuid, p_device text, p_name text, p_platform text, p_verified boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  insert into public.remsg_device_sessions(user_id, device_id, device_name, platform, verified, last_seen_at)
    values (p_user, p_device, left(coalesce(p_name, ''), 80), left(coalesce(p_platform, ''), 32), coalesce(p_verified, false), now())
    on conflict (user_id, device_id) do update set
      device_name = case when excluded.device_name <> '' then excluded.device_name else public.remsg_device_sessions.device_name end,
      platform = case when excluded.platform <> '' then excluded.platform else public.remsg_device_sessions.platform end,
      verified = public.remsg_device_sessions.verified or excluded.verified,
      last_seen_at = now();
end $$;
revoke all on function private.remsg_mark_device(uuid, text, text, text, boolean) from public, anon, authenticated;

create or replace function public.remsg_begin_device_login(p_device_id text, p_device_name text default '', p_platform text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  me uuid := (select auth.uid());
  d text := left(trim(coalesce(p_device_id, '')), 128);
  dn text := left(coalesce(nullif(trim(coalesce(p_device_name, '')), ''), 'Новое устройство'), 80);
  pf text := left(trim(coalesce(p_platform, '')), 32);
  q text; others integer; is_trusted boolean; code text; rb bytea; cid uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if char_length(d) < 8 then raise exception 'bad_device'; end if;
  select s.question into q from public.remsg_security_questions s where s.user_id = me;
  select s.verified into is_trusted from public.remsg_device_sessions s where s.user_id = me and s.device_id = d;
  if coalesce(is_trusted, false) then
    perform private.remsg_mark_device(me, d, dn, pf, true);
    return jsonb_build_object('status', 'trusted', 'has_security_question', q is not null);
  end if;
  perform private.remsg_mark_device(me, d, dn, pf, false);
  select count(*)::int into others from public.remsg_device_sessions s
    where s.user_id = me and s.device_id <> d and s.verified and s.last_seen_at > now() - interval '30 days';
  if others = 0 then
    if q is null then
      -- just updated the app / no other active devices: trust this one and ask to set a security question
      perform private.remsg_mark_device(me, d, dn, pf, true);
      return jsonb_build_object('status', 'setup_security_question', 'has_security_question', false);
    end if;
    -- no other devices could receive a code: the security question is asked on screen
    return jsonb_build_object('status', 'question_required', 'has_security_question', true, 'security_question', q);
  end if;
  -- other devices are logged in: send a code to the user's @remsg chat (at most one per minute)
  if not exists (select 1 from public.remsg_login_codes c where c.user_id = me and c.device_id = d and c.used_at is null
                   and c.expires_at > now() and c.created_at > now() - interval '60 seconds') then
    rb := extensions.gen_random_bytes(3);
    code := lpad((((get_byte(rb, 0) << 16) | (get_byte(rb, 1) << 8) | get_byte(rb, 2)) % 100000)::text, 5, '0');
    update public.remsg_login_codes set used_at = now() where user_id = me and device_id = d and used_at is null;
    insert into public.remsg_login_codes(user_id, device_id, code_hash, expires_at)
      values (me, d, extensions.crypt(code, extensions.gen_salt('bf', 8)), now() + interval '10 minutes');
    cid := private.remsg_ensure_bot_chat(me, 'remsg');
    insert into public.remsg_messages(conversation_id, sender_id, kind, body, sender_bot, media_meta)
      values (cid, me, 'text',
        format(E'Код для входа в REMsg: %s\n\nКто-то входит в ваш аккаунт с устройства «%s»%s. Код действует 10 минут.\n\n⚠️ Никому не сообщайте этот код. Если это не вы — проигнорируйте сообщение и смените пароль.',
               code, dn, case when pf <> '' then ' (' || pf || ')' else '' end),
        'remsg', jsonb_build_object('login_code', code, 'device_name', dn, 'platform', pf));
  end if;
  return jsonb_build_object('status', 'code_required', 'has_security_question', q is not null, 'security_question', q);
end $$;
revoke all on function public.remsg_begin_device_login(text, text, text) from public, anon;
grant execute on function public.remsg_begin_device_login(text, text, text) to authenticated;

create or replace function public.remsg_verify_login_code(p_device_id text, p_code text, p_device_name text default '', p_platform text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); d text := left(trim(coalesce(p_device_id, '')), 128); c record; hq boolean;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  select * into c from public.remsg_login_codes x
    where x.user_id = me and x.device_id = d and x.used_at is null and x.expires_at > now()
    order by x.created_at desc limit 1;
  if c.id is null then return jsonb_build_object('ok', false, 'error', 'code_expired'); end if;
  if c.attempts >= 5 then
    update public.remsg_login_codes set used_at = now() where id = c.id;
    return jsonb_build_object('ok', false, 'error', 'too_many_attempts');
  end if;
  if extensions.crypt(regexp_replace(coalesce(p_code, ''), '\D', '', 'g'), c.code_hash) <> c.code_hash then
    update public.remsg_login_codes set attempts = attempts + 1 where id = c.id;
    return jsonb_build_object('ok', false, 'error', 'invalid_code', 'attempts_left', greatest(0, 4 - c.attempts));
  end if;
  update public.remsg_login_codes set used_at = now() where id = c.id;
  perform private.remsg_mark_device(me, d, p_device_name, p_platform, true);
  hq := exists (select 1 from public.remsg_security_questions s where s.user_id = me);
  return jsonb_build_object('ok', true, 'status', 'trusted', 'has_security_question', hq);
end $$;
revoke all on function public.remsg_verify_login_code(text, text, text, text) from public, anon;
grant execute on function public.remsg_verify_login_code(text, text, text, text) to authenticated;

create or replace function public.remsg_verify_security_question(p_device_id text, p_answer text, p_device_name text default '', p_platform text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); d text := left(trim(coalesce(p_device_id, '')), 128); s record;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if char_length(d) < 8 then raise exception 'bad_device'; end if;
  select * into s from public.remsg_security_questions x where x.user_id = me;
  if s.user_id is null then return jsonb_build_object('ok', false, 'error', 'no_security_question'); end if;
  if s.locked_until is not null and s.locked_until > now() then
    return jsonb_build_object('ok', false, 'error', 'locked', 'locked_until', s.locked_until);
  end if;
  if extensions.crypt(private.remsg_norm_answer(p_answer), s.answer_hash) <> s.answer_hash then
    update public.remsg_security_questions set
      failed_attempts = case when failed_attempts + 1 >= 5 then 0 else failed_attempts + 1 end,
      locked_until = case when failed_attempts + 1 >= 5 then now() + interval '15 minutes' else locked_until end
      where user_id = me;
    return jsonb_build_object('ok', false, 'error', case when s.failed_attempts + 1 >= 5 then 'locked' else 'wrong_answer' end,
                              'attempts_left', greatest(0, 4 - s.failed_attempts));
  end if;
  update public.remsg_security_questions set failed_attempts = 0, locked_until = null where user_id = me;
  update public.remsg_login_codes set used_at = now() where user_id = me and device_id = d and used_at is null;
  perform private.remsg_mark_device(me, d, p_device_name, p_platform, true);
  return jsonb_build_object('ok', true, 'status', 'trusted', 'has_security_question', true);
end $$;
revoke all on function public.remsg_verify_security_question(text, text, text, text) from public, anon;
grant execute on function public.remsg_verify_security_question(text, text, text, text) to authenticated;

-- Only an already trusted device may set/replace the question (otherwise a password alone
-- would let someone set their own question and skip the code).
drop function if exists public.remsg_set_security_question(text, text);
create or replace function public.remsg_set_security_question(p_question text, p_answer text, p_device_id text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); q text := left(trim(coalesce(p_question, '')), 200); a text := private.remsg_norm_answer(p_answer);
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.remsg_device_sessions s where s.user_id = me
                   and s.device_id = left(trim(coalesce(p_device_id, '')), 128) and s.verified) then
    return jsonb_build_object('ok', false, 'error', 'device_not_verified');
  end if;
  if char_length(q) < 3 then return jsonb_build_object('ok', false, 'error', 'question_too_short'); end if;
  if char_length(a) < 2 or char_length(a) > 100 then return jsonb_build_object('ok', false, 'error', 'answer_too_short'); end if;
  insert into public.remsg_security_questions(user_id, question, answer_hash, updated_at, failed_attempts, locked_until)
    values (me, q, extensions.crypt(a, extensions.gen_salt('bf', 8)), now(), 0, null)
    on conflict (user_id) do update set question = excluded.question, answer_hash = excluded.answer_hash,
      updated_at = now(), failed_attempts = 0, locked_until = null;
  return jsonb_build_object('ok', true, 'question', q);
end $$;
revoke all on function public.remsg_set_security_question(text, text, text) from public, anon;
grant execute on function public.remsg_set_security_question(text, text, text) to authenticated;

create or replace function public.remsg_my_security_question()
returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('has_security_question', s.user_id is not null, 'question', s.question, 'updated_at', s.updated_at)
  from (select 1) one
  left join public.remsg_security_questions s on s.user_id = (select auth.uid());
$$;
revoke all on function public.remsg_my_security_question() from public, anon;
grant execute on function public.remsg_my_security_question() to authenticated;

create or replace function public.remsg_touch_device_session(p_device_id text, p_device_name text default '', p_platform text default '')
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); d text := left(trim(coalesce(p_device_id, '')), 128);
begin
  if me is null or char_length(d) < 8 then return; end if;
  perform private.remsg_mark_device(me, d, p_device_name, p_platform, false);
end $$;
revoke all on function public.remsg_touch_device_session(text, text, text) from public, anon;
grant execute on function public.remsg_touch_device_session(text, text, text) to authenticated;

create or replace function public.remsg_revoke_device_session(p_device_id text)
returns void language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); d text := left(trim(coalesce(p_device_id, '')), 128);
begin
  if me is null then return; end if;
  delete from public.remsg_device_sessions where user_id = me and device_id = d;
  update public.remsg_login_codes set used_at = now() where user_id = me and device_id = d and used_at is null;
end $$;
revoke all on function public.remsg_revoke_device_session(text) from public, anon;
grant execute on function public.remsg_revoke_device_session(text) to authenticated;

create or replace function public.remsg_list_device_sessions()
returns table (device_id text, device_name text, platform text, verified boolean, last_seen_at timestamptz, created_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select s.device_id, s.device_name, s.platform, s.verified, s.last_seen_at, s.created_at
  from public.remsg_device_sessions s where s.user_id = (select auth.uid())
  order by s.last_seen_at desc limit 50;
$$;
revoke all on function public.remsg_list_device_sessions() from public, anon;
grant execute on function public.remsg_list_device_sessions() to authenticated;

-- =====================================================================
-- 5. Public sticker packs, custom emoji packs, emoji status
-- =====================================================================
alter table public.remsg_profiles add column if not exists status_emoji_url text;
alter table public.remsg_profiles drop constraint if exists remsg_profiles_status_emoji_url_len;
alter table public.remsg_profiles add constraint remsg_profiles_status_emoji_url_len
  check (status_emoji_url is null or char_length(status_emoji_url) <= 1000);

create table if not exists public.remsg_packs (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('sticker', 'emoji')),
  title text not null,
  short_name text not null unique,
  creator_id uuid not null references auth.users(id) on delete cascade,
  is_public boolean not null default true,
  created_at timestamptz not null default now()
);
alter table public.remsg_packs drop constraint if exists remsg_packs_title_len;
alter table public.remsg_packs add constraint remsg_packs_title_len check (char_length(title) between 1 and 64);
alter table public.remsg_packs drop constraint if exists remsg_packs_short_name_check;
alter table public.remsg_packs add constraint remsg_packs_short_name_check check (short_name ~ '^[a-z0-9_]{3,32}$');
create index if not exists remsg_packs_creator_idx on public.remsg_packs(creator_id);

create table if not exists public.remsg_pack_items (
  id uuid primary key default gen_random_uuid(),
  pack_id uuid not null references public.remsg_packs(id) on delete cascade,
  image_url text not null,
  emoji_tag text not null default '',
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);
alter table public.remsg_pack_items drop constraint if exists remsg_pack_items_len;
alter table public.remsg_pack_items add constraint remsg_pack_items_len
  check (char_length(image_url) <= 1000 and char_length(emoji_tag) <= 16);
create index if not exists remsg_pack_items_pack_idx on public.remsg_pack_items(pack_id, sort_order);
create index if not exists remsg_pack_items_url_idx on public.remsg_pack_items(image_url);

alter table public.remsg_packs enable row level security;
alter table public.remsg_pack_items enable row level security;
drop policy if exists "remsg packs read" on public.remsg_packs;
create policy "remsg packs read" on public.remsg_packs
  for select to authenticated using (is_public or creator_id = (select auth.uid()));
drop policy if exists "remsg packs creator delete" on public.remsg_packs;
create policy "remsg packs creator delete" on public.remsg_packs
  for delete to authenticated using (creator_id = (select auth.uid()));
drop policy if exists "remsg pack items read" on public.remsg_pack_items;
create policy "remsg pack items read" on public.remsg_pack_items
  for select to authenticated using (exists (select 1 from public.remsg_packs p where p.id = pack_id
    and (p.is_public or p.creator_id = (select auth.uid()))));
drop policy if exists "remsg pack items creator delete" on public.remsg_pack_items;
create policy "remsg pack items creator delete" on public.remsg_pack_items
  for delete to authenticated using (exists (select 1 from public.remsg_packs p where p.id = pack_id and p.creator_id = (select auth.uid())));
revoke all on public.remsg_packs, public.remsg_pack_items from anon, authenticated;
grant select, delete on public.remsg_packs, public.remsg_pack_items to authenticated;

-- an emoji status image must be an item of a custom EMOJI pack (never a sticker)
create or replace function private.remsg_is_emoji_item(p_url text, p_user uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.remsg_pack_items i join public.remsg_packs p on p.id = i.pack_id
    where i.image_url = p_url and p.kind = 'emoji' and (p.is_public or p.creator_id = p_user));
$$;
revoke all on function private.remsg_is_emoji_item(text, uuid) from public, anon, authenticated;

create or replace function private.remsg_guard_status_emoji()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status_emoji_url is not null
     and (tg_op = 'INSERT' or new.status_emoji_url is distinct from old.status_emoji_url)
     and not private.remsg_is_emoji_item(new.status_emoji_url, new.user_id) then
    raise exception 'not_custom_emoji';
  end if;
  return new;
end $$;
drop trigger if exists remsg_guard_status_emoji on public.remsg_profiles;
create trigger remsg_guard_status_emoji before insert or update on public.remsg_profiles
  for each row execute function private.remsg_guard_status_emoji();

create or replace function private.remsg_media_url_ok(p_url text, p_user uuid)
returns boolean language sql immutable set search_path = '' as $$
  select p_url ~ '^https?://' and char_length(p_url) <= 1000
    and position(('/remsg-media/u/' || p_user::text || '/') in p_url) > 0;
$$;

drop function if exists public.remsg_create_pack(text, text, text);
create or replace function public.remsg_create_pack(p_kind text, p_title text, p_short_name text, p_is_public boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); k text := lower(trim(coalesce(p_kind, ''))); t text := left(trim(coalesce(p_title, '')), 64);
  s text := lower(trim(leading '@' from trim(coalesce(p_short_name, '')))); pid uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if k = 'stickers' then k := 'sticker'; end if;
  if k not in ('sticker', 'emoji') then return jsonb_build_object('ok', false, 'error', 'bad_kind'); end if;
  if t = '' then return jsonb_build_object('ok', false, 'error', 'title_required'); end if;
  if s !~ '^[a-z0-9_]{3,32}$' then return jsonb_build_object('ok', false, 'error', 'short_name_invalid'); end if;
  if (select count(*) from public.remsg_packs where creator_id = me) >= 50 then
    return jsonb_build_object('ok', false, 'error', 'too_many_packs');
  end if;
  begin
    insert into public.remsg_packs(kind, title, short_name, creator_id, is_public)
      values (k, t, s, me, coalesce(p_is_public, true)) returning id into pid;
  exception when unique_violation then
    return jsonb_build_object('ok', false, 'error', 'short_name_taken');
  end;
  return jsonb_build_object('ok', true, 'id', pid, 'kind', k, 'title', t, 'short_name', s, 'is_public', coalesce(p_is_public, true));
end $$;
revoke all on function public.remsg_create_pack(text, text, text, boolean) from public, anon;
grant execute on function public.remsg_create_pack(text, text, text, boolean) to authenticated;

create or replace function public.remsg_set_pack_public(p_pack_id uuid, p_public boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); n integer;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.remsg_packs where id = p_pack_id and creator_id = me) then
    return jsonb_build_object('ok', false, 'error', 'forbidden');
  end if;
  select count(*)::int into n from public.remsg_pack_items where pack_id = p_pack_id;
  if coalesce(p_public, true) and n = 0 then return jsonb_build_object('ok', false, 'error', 'pack_empty'); end if;
  update public.remsg_packs set is_public = coalesce(p_public, true) where id = p_pack_id;
  return jsonb_build_object('ok', true, 'id', p_pack_id, 'is_public', coalesce(p_public, true), 'items', n);
end $$;
revoke all on function public.remsg_set_pack_public(uuid, boolean) from public, anon;
grant execute on function public.remsg_set_pack_public(uuid, boolean) to authenticated;

create or replace function public.remsg_add_pack_item(p_pack_id uuid, p_image_url text, p_emoji_tag text default '')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); u text := trim(coalesce(p_image_url, '')); e text := left(trim(coalesce(p_emoji_tag, '')), 16);
  n integer; iid uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.remsg_packs where id = p_pack_id and creator_id = me) then
    return jsonb_build_object('ok', false, 'error', 'forbidden');
  end if;
  if not private.remsg_media_url_ok(u, me) then return jsonb_build_object('ok', false, 'error', 'bad_image_url'); end if;
  select count(*)::int into n from public.remsg_pack_items where pack_id = p_pack_id;
  if n >= 120 then return jsonb_build_object('ok', false, 'error', 'pack_full'); end if;
  insert into public.remsg_pack_items(pack_id, image_url, emoji_tag, sort_order)
    values (p_pack_id, u, e, n) returning id into iid;
  return jsonb_build_object('ok', true, 'id', iid, 'pack_id', p_pack_id, 'image_url', u, 'emoji_tag', e, 'sort_order', n);
end $$;
revoke all on function public.remsg_add_pack_item(uuid, text, text) from public, anon;
grant execute on function public.remsg_add_pack_item(uuid, text, text) to authenticated;

create or replace function public.remsg_delete_pack_item(p_item_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); u text;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  delete from public.remsg_pack_items i using public.remsg_packs p
    where i.id = p_item_id and p.id = i.pack_id and p.creator_id = me
    returning i.image_url into u;
  if u is null then return false; end if;
  update public.remsg_profiles set status_emoji_url = null where status_emoji_url = u;
  return true;
end $$;
revoke all on function public.remsg_delete_pack_item(uuid) from public, anon;
grant execute on function public.remsg_delete_pack_item(uuid) to authenticated;

create or replace function public.remsg_delete_pack(p_pack_id uuid)
returns boolean language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid());
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if not exists (select 1 from public.remsg_packs where id = p_pack_id and creator_id = me) then return false; end if;
  update public.remsg_profiles set status_emoji_url = null
    where status_emoji_url in (select image_url from public.remsg_pack_items where pack_id = p_pack_id);
  delete from public.remsg_packs where id = p_pack_id and creator_id = me;
  return true;
end $$;
revoke all on function public.remsg_delete_pack(uuid) from public, anon;
grant execute on function public.remsg_delete_pack(uuid) to authenticated;

-- every public pack (plus my own drafts) with its items
create or replace function public.remsg_list_public_packs(p_kind text default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(x.j order by x.created_at), '[]'::jsonb)
  from (
    select p.created_at, jsonb_build_object(
      'id', p.id, 'kind', p.kind, 'title', p.title, 'short_name', p.short_name, 'creator_id', p.creator_id,
      'is_public', p.is_public, 'created_at', p.created_at,
      'items', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'image_url', i.image_url, 'emoji_tag', i.emoji_tag)
                                   order by i.sort_order, i.created_at)
                         from public.remsg_pack_items i where i.pack_id = p.id), '[]'::jsonb)) as j
    from public.remsg_packs p
    where (select auth.uid()) is not null
      and (p.is_public or p.creator_id = (select auth.uid()))
      and (p_kind is null or p.kind = case when lower(p_kind) = 'stickers' then 'sticker' else lower(p_kind) end)
      and (p.creator_id = (select auth.uid()) or exists (select 1 from public.remsg_pack_items i where i.pack_id = p.id))
    order by p.created_at
    limit 300
  ) x;
$$;
revoke all on function public.remsg_list_public_packs(text) from public, anon;
grant execute on function public.remsg_list_public_packs(text) to authenticated;

create or replace function public.remsg_set_status_emoji(p_emoji_url text, p_emoji_text text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := (select auth.uid()); u text := nullif(trim(coalesce(p_emoji_url, '')), ''); t text := nullif(left(trim(coalesce(p_emoji_text, '')), 16), '');
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if u is not null and not private.remsg_is_emoji_item(u, me) then
    return jsonb_build_object('ok', false, 'error', 'not_custom_emoji');
  end if;
  update public.remsg_profiles set
    status_emoji_url = u,
    emoji_status = case when u is not null then null else t end,
    updated_at = now()
  where user_id = me;
  if not found then return jsonb_build_object('ok', false, 'error', 'profile_not_found'); end if;
  return jsonb_build_object('ok', true, 'status_emoji_url', u, 'emoji_status', case when u is not null then null else t end);
end $$;
revoke all on function public.remsg_set_status_emoji(text, text) from public, anon;
grant execute on function public.remsg_set_status_emoji(text, text) to authenticated;

-- profiles (+ status_emoji_url; is_contact also counts saved REMsg contacts)
drop function if exists public.remsg_get_profiles(uuid[]);
create or replace function public.remsg_get_profiles(p_ids uuid[])
returns table (
  user_id uuid, nickname text, verified boolean, display_name text, avatar_url text, avatar_color text,
  bio text, accent text, frame text, cover text, emoji_status text, status_text text, birthday date,
  links jsonb, widgets jsonb, last_seen_at timestamptz, last_seen_hidden boolean, has_messenger boolean,
  is_contact boolean, status_emoji_url text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.nickname::text, p.verified,
    coalesce(nullif(mp.display_name, ''), nullif(p.display_name, ''), p.nickname::text),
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
      or exists (select 1 from public.remsg_contacts k where k.owner_id = (select auth.uid()) and k.contact_user_id = p.id),
    mp.status_emoji_url
  from public.profiles p
  left join public.remsg_profiles mp on mp.user_id = p.id
  where p.id = any(p_ids) and (select auth.uid()) is not null
  limit 500;
$$;
revoke all on function public.remsg_get_profiles(uuid[]) from public, anon;
grant execute on function public.remsg_get_profiles(uuid[]) to authenticated;

-- ---------------------------------------------------------------- storage
-- Sticker / emoji images are uploaded by their creator to remsg-media under u/<uid>/packs/...
-- (already allowed by the "remsg media upload" policy from 20261212230000). Make sure PNG/WebP/GIF
-- (transparent stickers) are accepted by the bucket.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('remsg-media', 'remsg-media', true, 10485760, array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do nothing;
update storage.buckets set allowed_mime_types = (
  select array_agg(distinct m) from unnest(coalesce(allowed_mime_types, '{}') || array['image/jpeg','image/png','image/webp','image/gif']) m)
where id = 'remsg-media' and allowed_mime_types is not null;
drop policy if exists "remsg media upload" on storage.objects;
create policy "remsg media upload" on storage.objects for insert to authenticated with check (
  bucket_id = 'remsg-media' and (
    ((storage.foldername(name))[1] = 'u' and (storage.foldername(name))[2] = (select auth.uid())::text)
    or ((storage.foldername(name))[1] = 'c' and public.remsg_is_member(((storage.foldername(name))[2])::uuid))
  ));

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

-- ---------------------------------------------------------------- marker
create or replace function public.remsg_schema_version() returns integer
language sql immutable as $$ select 4 $$;
grant execute on function public.remsg_schema_version() to authenticated, anon;

notify pgrst, 'reload schema';
