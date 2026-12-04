-- Persisted, user-scoped activity notifications for Remember! (no Firebase).
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references auth.users(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  type text not null check (type in ('friend_request','list_added','task_added','remsg_message')),
  title text not null,
  body text not null default '',
  data jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index if not exists notifications_recipient_created_idx on public.notifications (recipient_id, created_at desc);
create index if not exists notifications_unread_idx on public.notifications (recipient_id) where read_at is null;
alter table public.notifications enable row level security;
revoke all on public.notifications from anon, authenticated;
grant select, update on public.notifications to authenticated;

drop policy if exists "Users read own notifications" on public.notifications;
create policy "Users read own notifications" on public.notifications for select to authenticated
  using ((select auth.uid()) = recipient_id);
drop policy if exists "Users mark own notifications read" on public.notifications;
create policy "Users mark own notifications read" on public.notifications for update to authenticated
  using ((select auth.uid()) = recipient_id)
  with check ((select auth.uid()) = recipient_id);

create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create or replace function private.notify_friend_request()
returns trigger language plpgsql security definer set search_path = pg_catalog, public as $$
begin
  if new.status = 'pending' then
    insert into public.notifications(recipient_id, actor_id, type, title, body, data)
    values (new.to_id, new.from_id, 'friend_request', 'Новая заявка в друзья',
      'Кто-то хочет добавить вас в друзья', jsonb_build_object('request_id', new.id));
  end if;
  return new;
end;
$$;
revoke all on function private.notify_friend_request() from public, anon, authenticated;

create or replace function private.notify_list_member_added()
returns trigger language plpgsql security definer set search_path = pg_catalog, public as $$
declare v_owner uuid; v_name text;
begin
  select l.owner_id, l.name into v_owner, v_name from public.lists l where l.id = new.list_id;
  if new.user_id <> v_owner then
    insert into public.notifications(recipient_id, actor_id, type, title, body, data)
    values (new.user_id, v_owner, 'list_added', 'Вас добавили в список',
      coalesce(v_name, 'Общий список'), jsonb_build_object('list_id', new.list_id));
  end if;
  return new;
end;
$$;
revoke all on function private.notify_list_member_added() from public, anon, authenticated;

create or replace function private.notify_task_added()
returns trigger language plpgsql security definer set search_path = pg_catalog, public as $$
declare v_name text; v_recipient uuid;
begin
  select l.name into v_name from public.lists l where l.id = new.list_id;
  for v_recipient in
    select distinct x.user_id from (
      select lm.user_id from public.list_members lm where lm.list_id = new.list_id
      union all select new.assigned_to where new.assigned_to is not null
    ) x
    where x.user_id <> coalesce(new.created_by, '00000000-0000-0000-0000-000000000000'::uuid)
  loop
    insert into public.notifications(recipient_id, actor_id, type, title, body, data)
    values (v_recipient, new.created_by, 'task_added', 'Новая задача в списке',
      new.title, jsonb_build_object('list_id', new.list_id, 'task_id', new.id, 'list_name', v_name));
  end loop;
  return new;
end;
$$;
revoke all on function private.notify_task_added() from public, anon, authenticated;

create or replace function private.notify_remsg_message()
returns trigger language plpgsql security definer set search_path = pg_catalog, public as $$
declare v_recipient uuid;
begin
  for v_recipient in
    select rm.user_id from public.remsg_members rm
    where rm.conversation_id = new.conversation_id and rm.user_id <> new.sender_id
  loop
    insert into public.notifications(recipient_id, actor_id, type, title, body, data)
    values (v_recipient, new.sender_id, 'remsg_message', 'Новое сообщение в REMsg',
      left(coalesce(new.body, ''), 180),
      jsonb_build_object('conversation_id', new.conversation_id, 'message_id', new.id));
  end loop;
  return new;
end;
$$;
revoke all on function private.notify_remsg_message() from public, anon, authenticated;

drop trigger if exists notifications_friend_request_insert on public.friend_requests;
create trigger notifications_friend_request_insert after insert on public.friend_requests
  for each row execute function private.notify_friend_request();
drop trigger if exists notifications_list_member_insert on public.list_members;
create trigger notifications_list_member_insert after insert on public.list_members
  for each row execute function private.notify_list_member_added();
drop trigger if exists notifications_task_insert on public.tasks;
create trigger notifications_task_insert after insert on public.tasks
  for each row execute function private.notify_task_added();
drop trigger if exists notifications_remsg_message_insert on public.remsg_messages;
create trigger notifications_remsg_message_insert after insert on public.remsg_messages
  for each row execute function private.notify_remsg_message();

do $$
begin
  if not exists (select 1 from pg_publication_tables where pubname='supabase_realtime'
    and schemaname='public' and tablename='notifications') then
    alter publication supabase_realtime add table public.notifications;
  end if;
end $$;
