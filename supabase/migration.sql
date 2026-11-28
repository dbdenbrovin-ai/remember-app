-- =====================================================================
--  Remember! — схема базы данных Supabase (одна миграция)
--  Вставить целиком в Supabase → SQL Editor → Run.  Можно запускать повторно.
-- =====================================================================
create extension if not exists citext with schema extensions;

-- ---------- Профили ----------
create table if not exists public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  nickname     extensions.citext not null unique
               check (nickname ~ '^[A-Za-z0-9_.]{3,24}$'),
  display_name text not null default '',
  avatar_color text not null default '#5B6CF0',
  avatar_emoji text,
  created_at   timestamptz not null default now()
);

-- Профиль создаётся автоматически при регистрации (nickname/display_name из metadata)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare nick text; base text; n int := 0;
begin
  base := coalesce(nullif(regexp_replace(new.raw_user_meta_data->>'nickname','[^A-Za-z0-9_.]','','g'),''),
                   'user' || substr(replace(new.id::text,'-',''),1,8));
  if length(base) < 3 then base := base || '_' || substr(replace(new.id::text,'-',''),1,4); end if;
  base := left(base, 20);
  nick := base;
  while exists (select 1 from public.profiles where nickname = nick::extensions.citext) loop
    n := n + 1; nick := base || n::text;
  end loop;
  insert into public.profiles (id, nickname, display_name, avatar_color)
  values (new.id, nick,
          coalesce(nullif(new.raw_user_meta_data->>'display_name',''), nick),
          coalesce(new.raw_user_meta_data->>'avatar_color', '#5B6CF0'));
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- Свободен ли никнейм (можно вызывать до входа)
create or replace function public.nickname_available(p_nick text) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select p_nick ~ '^[A-Za-z0-9_.]{3,24}$'
     and not exists (select 1 from public.profiles where nickname = p_nick::extensions.citext);
$$;

-- ---------- Друзья ----------
create table if not exists public.friend_requests (
  id         uuid primary key default gen_random_uuid(),
  from_id    uuid not null references public.profiles(id) on delete cascade,
  to_id      uuid not null references public.profiles(id) on delete cascade,
  status     text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  responded_at timestamptz,
  check (from_id <> to_id)
);
create unique index if not exists friend_requests_pending_uq
  on public.friend_requests (least(from_id,to_id), greatest(from_id,to_id)) where status = 'pending';

create table if not exists public.friendships (
  user_id    uuid not null references public.profiles(id) on delete cascade,
  friend_id  uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, friend_id),
  check (user_id <> friend_id)
);

create or replace function public.are_friends(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.friendships where user_id = a and friend_id = b);
$$;

-- Отправить заявку по никнейму. Если встречная заявка уже есть — сразу дружба.
create or replace function public.send_friend_request(p_nickname text) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare me uuid := auth.uid(); target uuid; rev uuid;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  select id into target from public.profiles where nickname = p_nickname::citext;
  if target is null then raise exception 'user_not_found'; end if;
  if target = me then raise exception 'cannot_add_self'; end if;
  if public.are_friends(me, target) then return 'already_friends'; end if;
  select id into rev from public.friend_requests
    where from_id = target and to_id = me and status = 'pending';
  if rev is not null then
    perform public.respond_friend_request(rev, true);
    return 'accepted';
  end if;
  if exists (select 1 from public.friend_requests where from_id = me and to_id = target and status='pending') then
    return 'already_sent';
  end if;
  insert into public.friend_requests (from_id, to_id) values (me, target);
  return 'sent';
end $$;

create or replace function public.respond_friend_request(p_request uuid, p_accept boolean) returns void
language plpgsql security definer set search_path = public as $$
declare r public.friend_requests;
begin
  select * into r from public.friend_requests where id = p_request for update;
  if r.id is null or r.status <> 'pending' then raise exception 'request_not_found'; end if;
  if r.to_id <> auth.uid() then raise exception 'forbidden'; end if;
  update public.friend_requests set status = case when p_accept then 'accepted' else 'declined' end,
         responded_at = now() where id = p_request;
  if p_accept then
    insert into public.friendships (user_id, friend_id) values (r.from_id, r.to_id), (r.to_id, r.from_id)
      on conflict do nothing;
  end if;
end $$;

create or replace function public.cancel_friend_request(p_request uuid) returns void
language sql security definer set search_path = public as $$
  delete from public.friend_requests where id = p_request and from_id = auth.uid() and status = 'pending';
$$;

create or replace function public.remove_friend(p_friend uuid) returns void
language sql security definer set search_path = public as $$
  delete from public.friendships
   where (user_id = auth.uid() and friend_id = p_friend) or (user_id = p_friend and friend_id = auth.uid());
$$;

-- ---------- Списки ----------
create table if not exists public.lists (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  name       text not null check (length(name) between 1 and 120),
  emoji      text,
  color      text not null default '#5B6CF0',
  theme      text not null default 'solid',
  is_shared  boolean not null default false,
  position   double precision not null default extract(epoch from now()),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.list_members (
  list_id  uuid not null references public.lists(id) on delete cascade,
  user_id  uuid not null references public.profiles(id) on delete cascade,
  role     text not null default 'member' check (role in ('owner','member')),
  added_at timestamptz not null default now(),
  primary key (list_id, user_id)
);
create index if not exists list_members_user_idx on public.list_members(user_id);

create or replace function public.is_list_member(p_list uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.list_members where list_id = p_list and user_id = auth.uid());
$$;
create or replace function public.is_list_owner(p_list uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.lists where id = p_list and owner_id = auth.uid());
$$;

create or replace function public.handle_new_list() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.list_members (list_id, user_id, role) values (new.id, new.owner_id, 'owner')
    on conflict do nothing;
  return new;
end $$;
drop trigger if exists on_list_created on public.lists;
create trigger on_list_created after insert on public.lists
  for each row execute function public.handle_new_list();

-- Пригласить друга в список (только владелец, только друга)
create or replace function public.add_list_member(p_list uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.is_list_owner(p_list) then raise exception 'forbidden'; end if;
  if not public.are_friends(auth.uid(), p_user) then raise exception 'not_friends'; end if;
  insert into public.list_members (list_id, user_id) values (p_list, p_user) on conflict do nothing;
  update public.lists set is_shared = true, updated_at = now() where id = p_list;
end $$;

-- Удалить участника (владелец) или выйти из списка (сам участник)
create or replace function public.remove_list_member(p_list uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_user <> auth.uid() and not public.is_list_owner(p_list) then raise exception 'forbidden'; end if;
  if exists (select 1 from public.lists where id = p_list and owner_id = p_user) then
    raise exception 'owner_cannot_leave';
  end if;
  delete from public.list_members where list_id = p_list and user_id = p_user;
  update public.tasks set assigned_to = null where list_id = p_list and assigned_to = p_user;
end $$;

-- ---------- Задачи ----------
create table if not exists public.tasks (
  id          uuid primary key default gen_random_uuid(),
  list_id     uuid not null references public.lists(id) on delete cascade,
  created_by  uuid default auth.uid() references public.profiles(id) on delete set null,
  title       text not null check (length(title) between 1 and 500),
  notes       text not null default '',
  done        boolean not null default false,
  done_at     timestamptz,
  important   boolean not null default false,
  due_date    date,
  reminder_at timestamptz,
  my_day      date,
  assigned_to uuid references public.profiles(id) on delete set null,
  position    double precision not null default extract(epoch from now()),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index if not exists tasks_list_idx on public.tasks(list_id);
create index if not exists tasks_assigned_idx on public.tasks(assigned_to);

create table if not exists public.task_steps (
  id         uuid primary key default gen_random_uuid(),
  task_id    uuid not null references public.tasks(id) on delete cascade,
  list_id    uuid not null references public.lists(id) on delete cascade,
  title      text not null check (length(title) between 1 and 300),
  done       boolean not null default false,
  position   double precision not null default extract(epoch from now()),
  created_at timestamptz not null default now()
);
create index if not exists task_steps_task_idx on public.task_steps(task_id);

create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin new.updated_at := now(); return new; end $$;
drop trigger if exists tasks_touch on public.tasks;
create trigger tasks_touch before update on public.tasks for each row execute function public.touch_updated_at();
drop trigger if exists lists_touch on public.lists;
create trigger lists_touch before update on public.lists for each row execute function public.touch_updated_at();

-- Назначать можно только участника списка
create or replace function public.check_task_assignee() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.assigned_to is not null and not exists
     (select 1 from public.list_members where list_id = new.list_id and user_id = new.assigned_to) then
    raise exception 'assignee_not_member';
  end if;
  if tg_op = 'UPDATE' and new.list_id <> old.list_id and not public.is_list_member(new.list_id) then
    raise exception 'forbidden';
  end if;
  return new;
end $$;
drop trigger if exists tasks_check_assignee on public.tasks;
create trigger tasks_check_assignee before insert or update on public.tasks
  for each row execute function public.check_task_assignee();

-- step.list_id всегда равен list_id задачи (для RLS и realtime-фильтра)
create or replace function public.step_fill_list() returns trigger
language plpgsql security definer set search_path = public as $$
begin select list_id into new.list_id from public.tasks where id = new.task_id; return new; end $$;
drop trigger if exists steps_fill_list on public.task_steps;
create trigger steps_fill_list before insert or update on public.task_steps
  for each row execute function public.step_fill_list();

-- ---------- RLS ----------
alter table public.profiles        enable row level security;
alter table public.friend_requests enable row level security;
alter table public.friendships     enable row level security;
alter table public.lists           enable row level security;
alter table public.list_members    enable row level security;
alter table public.tasks           enable row level security;
alter table public.task_steps      enable row level security;

drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated using (true);
drop policy if exists profiles_update on public.profiles;
create policy profiles_update on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists fr_select on public.friend_requests;
create policy fr_select on public.friend_requests for select to authenticated
  using (from_id = auth.uid() or to_id = auth.uid());

drop policy if exists fs_select on public.friendships;
create policy fs_select on public.friendships for select to authenticated
  using (user_id = auth.uid() or friend_id = auth.uid());

drop policy if exists lists_select on public.lists;
create policy lists_select on public.lists for select to authenticated using (owner_id = auth.uid() or public.is_list_member(id));
drop policy if exists lists_insert on public.lists;
create policy lists_insert on public.lists for insert to authenticated with check (owner_id = auth.uid());
drop policy if exists lists_update on public.lists;
create policy lists_update on public.lists for update to authenticated
  using (public.is_list_member(id)) with check (public.is_list_member(id));
drop policy if exists lists_delete on public.lists;
create policy lists_delete on public.lists for delete to authenticated using (owner_id = auth.uid());

drop policy if exists lm_select on public.list_members;
create policy lm_select on public.list_members for select to authenticated using (public.is_list_member(list_id));

drop policy if exists tasks_all on public.tasks;
create policy tasks_all on public.tasks for all to authenticated
  using (public.is_list_member(list_id)) with check (public.is_list_member(list_id));
drop policy if exists steps_all on public.task_steps;
create policy steps_all on public.task_steps for all to authenticated
  using (public.is_list_member(list_id)) with check (public.is_list_member(list_id));

-- владелец не может передать список чужому через update owner_id
create or replace function public.lists_guard() returns trigger language plpgsql as $$
begin
  if new.owner_id <> old.owner_id then raise exception 'cannot_change_owner'; end if;
  return new;
end $$;
drop trigger if exists lists_guard on public.lists;
create trigger lists_guard before update on public.lists for each row execute function public.lists_guard();

-- права на функции
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.handle_new_list() from public, anon, authenticated;
grant execute on function public.nickname_available(text) to anon, authenticated;
grant execute on function public.send_friend_request(text), public.respond_friend_request(uuid, boolean),
  public.cancel_friend_request(uuid), public.remove_friend(uuid), public.add_list_member(uuid, uuid),
  public.remove_list_member(uuid, uuid), public.is_list_member(uuid), public.is_list_owner(uuid),
  public.are_friends(uuid, uuid) to authenticated;

grant select, update on public.profiles to authenticated;
grant select on public.friend_requests, public.friendships, public.list_members to authenticated;
grant select, insert, update, delete on public.lists, public.tasks, public.task_steps to authenticated;

-- ---------- Realtime ----------
alter table public.tasks           replica identity full;
alter table public.task_steps      replica identity full;
alter table public.lists           replica identity full;
alter table public.list_members    replica identity full;
alter table public.friend_requests replica identity full;
alter table public.friendships     replica identity full;
do $$
declare t text;
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
  foreach t in array array['tasks','task_steps','lists','list_members','friend_requests','friendships','profiles'] loop
    if not exists (select 1 from pg_publication_tables
                   where pubname='supabase_realtime' and schemaname='public' and tablename=t) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end $$;

notify pgrst, 'reload schema';
-- Готово.

-- =====================================================================
--  v1.1 — галочка подтверждения (verified) и фото-аватарки (avatar_url)
-- =====================================================================
alter table public.profiles add column if not exists verified   boolean not null default false;
alter table public.profiles add column if not exists avatar_url text;

-- Клиент не может сам поставить себе галочку или подменить id:
-- изменять verified может только postgres / service_role (SQL Editor, админка).
create or replace function public.profiles_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if current_user not in ('postgres', 'service_role', 'supabase_admin') then
    new.verified := old.verified;
    new.id := old.id;
    new.created_at := old.created_at;
  end if;
  if new.avatar_url is not null and length(new.avatar_url) > 1000 then
    raise exception 'avatar_url_too_long';
  end if;
  return new;
end $$;
drop trigger if exists profiles_guard on public.profiles;
create trigger profiles_guard before update on public.profiles
  for each row execute function public.profiles_guard();

-- Второй замок: обновлять можно только эти колонки
revoke update on public.profiles from authenticated, anon;
grant update (display_name, nickname, avatar_color, avatar_emoji, avatar_url) on public.profiles to authenticated;

-- Права для service_role (серверные проверки/админка; в приложение этот ключ не попадает)
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- ---------- Storage: публичный бакет avatars ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true,
  file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "avatars_public_read" on storage.objects;
create policy "avatars_public_read" on storage.objects for select
  using (bucket_id = 'avatars');
drop policy if exists "avatars_owner_insert" on storage.objects;
create policy "avatars_owner_insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "avatars_owner_update" on storage.objects;
create policy "avatars_owner_update" on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);
drop policy if exists "avatars_owner_delete" on storage.objects;
create policy "avatars_owner_delete" on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------- Галочка для mih ----------
update public.profiles set verified = true where lower(nickname::text) = 'mih';

notify pgrst, 'reload schema';
-- Готово (v1.1).

-- =====================================================================
-- v1.2 — офлайн-режим (можно выполнять повторно)
-- Приложение создаёт строки со своими UUID и присылает updated_at момента
-- правки. Конфликты: «последняя запись побеждает» (last-write-wins).
-- =====================================================================
alter table public.task_steps add column if not exists updated_at timestamptz not null default now();

create or replace function public.touch_updated_at() returns trigger language plpgsql as $$
begin
  if tg_op = 'INSERT' then
    -- время клиента принимаем, но не из будущего (защита от неверных часов)
    if new.updated_at is null or new.updated_at > now() + interval '5 minutes' then
      new.updated_at := now();
    end if;
    return new;
  end if;
  if new.updated_at is not null and new.updated_at is distinct from old.updated_at then
    -- офлайн-правка со своим временем: если на сервере уже есть более
    -- поздняя правка — эта проигрывает и молча пропускается
    if new.updated_at < old.updated_at - interval '2 seconds' then
      return null;
    end if;
    new.updated_at := least(greatest(new.updated_at, old.updated_at), now() + interval '5 minutes');
  else
    new.updated_at := now();
  end if;
  return new;
end $$;

drop trigger if exists tasks_touch on public.tasks;
create trigger tasks_touch before insert or update on public.tasks
  for each row execute function public.touch_updated_at();
drop trigger if exists lists_touch on public.lists;
create trigger lists_touch before insert or update on public.lists
  for each row execute function public.touch_updated_at();
drop trigger if exists steps_touch on public.task_steps;
create trigger steps_touch before insert or update on public.task_steps
  for each row execute function public.touch_updated_at();

create index if not exists tasks_updated_idx on public.tasks(updated_at);

notify pgrst, 'reload schema';

-- =====================================================================
-- v1.4 — пятизначные коды приглашения в друзья
-- =====================================================================
-- Отдельная таблица не раскрывает коды через обычный поиск профилей.
create table if not exists public.friend_invite_codes (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  code text not null unique check (code ~ '^[0-9]{5}$'),
  created_at timestamptz not null default now()
);
alter table public.friend_invite_codes enable row level security;
drop policy if exists friend_invite_codes_select_own on public.friend_invite_codes;
create policy friend_invite_codes_select_own on public.friend_invite_codes
  for select to authenticated using ((select auth.uid()) = user_id);
revoke all on public.friend_invite_codes from anon, authenticated;
grant select on public.friend_invite_codes to authenticated;

create or replace function public.assign_friend_invite_code() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare candidate text; inserted integer;
begin
  loop
    candidate := lpad(floor(random() * 100000)::integer::text, 5, '0');
    insert into public.friend_invite_codes(user_id, code)
      values (new.id, candidate) on conflict do nothing;
    get diagnostics inserted = row_count;
    exit when inserted = 1;
  end loop;
  return new;
end $$;
revoke execute on function public.assign_friend_invite_code() from public, anon, authenticated;
drop trigger if exists profiles_assign_friend_invite_code on public.profiles;
create trigger profiles_assign_friend_invite_code after insert on public.profiles
  for each row execute function public.assign_friend_invite_code();

-- Выдать уникальный код уже зарегистрированным пользователям.
do $$
declare p record; candidate text; inserted integer;
begin
  for p in select id from public.profiles loop
    loop
      candidate := lpad(floor(random() * 100000)::integer::text, 5, '0');
      insert into public.friend_invite_codes(user_id, code)
        values (p.id, candidate) on conflict do nothing;
      get diagnostics inserted = row_count;
      exit when inserted = 1 or exists (select 1 from public.friend_invite_codes where user_id = p.id);
    end loop;
  end loop;
end $$;

-- Создать заявку по коду. Ввод ограничен 30 попытками в час на пользователя.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;
grant usage on schema private to authenticated;

create table if not exists public.friend_invite_code_attempts (
  user_id uuid not null references auth.users(id) on delete cascade,
  attempted_at timestamptz not null default now()
);
create index if not exists friend_invite_code_attempts_user_time_idx
  on public.friend_invite_code_attempts(user_id, attempted_at desc);
alter table public.friend_invite_code_attempts enable row level security;
revoke all on public.friend_invite_code_attempts from public, anon, authenticated;

create or replace function private.send_friend_request_by_code(p_code text) returns text
language plpgsql security definer set search_path = public, pg_temp as $$
declare me uuid := auth.uid(); target uuid; rev uuid; attempts integer;
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if p_code !~ '^[0-9]{5}$' then raise exception 'invalid_friend_code'; end if;
  perform pg_advisory_xact_lock(hashtextextended(me::text, 0));
  delete from public.friend_invite_code_attempts
    where user_id = me and attempted_at < now() - interval '1 day';
  select count(*) into attempts from public.friend_invite_code_attempts
    where user_id = me and attempted_at > now() - interval '1 hour';
  if attempts >= 30 then raise exception 'friend_code_rate_limited'; end if;
  insert into public.friend_invite_code_attempts(user_id) values (me);
  select user_id into target from public.friend_invite_codes where code = p_code;
  -- Возвращаем статус, а не исключение: вставка попытки должна закоммититься.
  if target is null then return 'friend_code_not_found'; end if;
  if target = me then raise exception 'cannot_add_self'; end if;
  if public.are_friends(me, target) then return 'already_friends'; end if;
  select id into rev from public.friend_requests
    where from_id = target and to_id = me and status = 'pending';
  if rev is not null then
    perform public.respond_friend_request(rev, true);
    return 'accepted';
  end if;
  if exists (select 1 from public.friend_requests where from_id = me and to_id = target and status = 'pending') then
    return 'already_sent';
  end if;
  insert into public.friend_requests (from_id, to_id) values (me, target);
  return 'sent';
end $$;
revoke execute on function private.send_friend_request_by_code(text) from public, anon;
grant execute on function private.send_friend_request_by_code(text) to authenticated;

-- PostgREST вызывает только эту public-функцию; привилегированный поиск остаётся в private.
create or replace function public.send_friend_request_by_code(p_code text) returns text
language sql security invoker set search_path = public, private, pg_temp as $$
  select private.send_friend_request_by_code(p_code);
$$;
revoke execute on function public.send_friend_request_by_code(text) from public, anon;
grant execute on function public.send_friend_request_by_code(text) to authenticated;

notify pgrst, 'reload schema';
