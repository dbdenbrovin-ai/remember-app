-- REMsg v1.5: integrate messenger into the primary Remember! Supabase project.
-- Uses public.profiles and auth.users; does not create a second identity store.
-- Remember msg! schema. Apply only to the dedicated Remember Messenger project.
create extension if not exists pgcrypto with schema extensions;

-- REMsg uses the existing Remember! profile and auth identity; no duplicate accounts.
alter table public.profiles add column if not exists messenger_username text;
alter table public.profiles add column if not exists friend_code text;
alter table public.profiles add column if not exists messenger_bio text not null default '';
alter table public.profiles add column if not exists messenger_premium_until timestamptz;

do $$
declare r record; candidate text; code text;
begin
  for r in select id, nickname from public.profiles where messenger_username is null or friend_code is null loop
    candidate := lower(regexp_replace(r.nickname::text, '[^a-z0-9_]', '', 'g'));
    if char_length(candidate) < 3 then candidate := 'user_' || left(replace(r.id::text,'-',''),8); end if;
    candidate := left(candidate,24);
    if exists(select 1 from public.profiles p where p.messenger_username=candidate and p.id<>r.id) then
      candidate := left(candidate,16) || '_' || left(replace(r.id::text,'-',''),7);
    end if;
    while exists(select 1 from public.profiles p where p.messenger_username=candidate and p.id<>r.id) loop
      candidate := left(candidate,17) || '_' || substr(md5(r.id::text || clock_timestamp()::text),1,6);
    end loop;
    loop
      code := lpad((floor(random()*100000))::int::text,5,'0');
      exit when not exists(select 1 from public.profiles p where p.friend_code=code and p.id<>r.id);
    end loop;
    update public.profiles set messenger_username=candidate, friend_code=code where id=r.id;
  end loop;
end $$;

alter table public.profiles alter column messenger_username set not null;
alter table public.profiles alter column friend_code set not null;
create unique index if not exists profiles_messenger_username_uq on public.profiles(messenger_username);
create unique index if not exists profiles_friend_code_uq on public.profiles(friend_code);

create or replace function public.messenger_prepare_profile()
returns trigger language plpgsql security definer set search_path = public, extensions as $$
declare candidate text; code text;
begin
  if new.messenger_username is null or btrim(new.messenger_username)='' then
    candidate := lower(regexp_replace(coalesce(new.nickname::text,'user'), '[^a-z0-9_]', '', 'g'));
    if char_length(candidate)<3 then candidate := 'user_' || left(replace(new.id::text,'-',''),8); end if;
    candidate := left(candidate,24);
    if exists(select 1 from public.profiles p where p.messenger_username=candidate and p.id<>new.id) then
      candidate := left(candidate,16) || '_' || left(replace(new.id::text,'-',''),7);
    end if;
    while exists(select 1 from public.profiles p where p.messenger_username=candidate and p.id<>new.id) loop
      candidate := left(candidate,17) || '_' || substr(md5(new.id::text || clock_timestamp()::text),1,6);
    end loop;
    new.messenger_username := candidate;
  end if;
  if new.friend_code is null then
    loop
      code := lpad((floor(random()*100000))::int::text,5,'0');
      exit when not exists(select 1 from public.profiles p where p.friend_code=code and p.id<>new.id);
    end loop;
    new.friend_code := code;
  end if;
  return new;
end $$;
drop trigger if exists profiles_messenger_prepare on public.profiles;
create trigger profiles_messenger_prepare before insert on public.profiles
for each row execute function public.messenger_prepare_profile();
revoke all on function public.messenger_prepare_profile() from public, anon, authenticated;

create or replace view public.messenger_profiles with (security_invoker = true) as
select id, messenger_username as username, display_name, friend_code, avatar_url,
       messenger_bio as bio, verified, messenger_premium_until as premium_until, created_at
from public.profiles;


-- Acceptance is recorded per authenticated user and terms version.
create table if not exists public.messenger_terms_acceptances (
  user_id uuid primary key references auth.users(id) on delete cascade,
  terms_version text not null,
  accepted_at timestamptz not null default now()
);
alter table public.messenger_terms_acceptances enable row level security;
drop policy if exists "users read own REMsg terms acceptance" on public.messenger_terms_acceptances;
create policy "users read own REMsg terms acceptance" on public.messenger_terms_acceptances for select to authenticated using (user_id=auth.uid());
drop policy if exists "users record own REMsg terms acceptance" on public.messenger_terms_acceptances;
create policy "users record own REMsg terms acceptance" on public.messenger_terms_acceptances for insert to authenticated with check (user_id=auth.uid());
drop policy if exists "users update own REMsg terms acceptance" on public.messenger_terms_acceptances;
create policy "users update own REMsg terms acceptance" on public.messenger_terms_acceptances for update to authenticated using (user_id=auth.uid()) with check (user_id=auth.uid());
grant select, insert, update on public.messenger_terms_acceptances to authenticated;

create table public.messenger_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('admin')),
  created_at timestamptz not null default now()
);

create table public.messenger_conversations (
  id uuid primary key default gen_random_uuid(),
  title text not null default '',
  kind text not null check (kind in ('direct','group','channel','bot')),
  owner_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.messenger_members (
  conversation_id uuid not null references public.messenger_conversations(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  member_role text not null default 'member' check (member_role in ('owner','admin','member')),
  joined_at timestamptz not null default now(),
  primary key (conversation_id,user_id)
);

create table public.messenger_messages (
  id uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.messenger_conversations(id) on delete cascade,
  sender_id uuid not null references auth.users(id) on delete cascade,
  body text not null default '',
  attachment_path text,
  attachment_bytes bigint check (attachment_bytes is null or attachment_bytes <= 3145728),
  created_at timestamptz not null default now(),
  edited_at timestamptz
);

create table public.messenger_contacts (
  owner_id uuid not null references auth.users(id) on delete cascade,
  contact_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key(owner_id,contact_id), check (owner_id <> contact_id)
);

create table public.messenger_folders (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null check (char_length(name) between 1 and 32),
  conversation_ids uuid[] not null default '{}',
  created_at timestamptz not null default now()
);

create table public.messenger_stories (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  media_path text not null,
  caption text not null default '',
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '24 hours')
);

create or replace function public.messenger_enforce_story_quota()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtext(new.user_id::text));
  if not exists(select 1 from public.messenger_profiles p where p.id=new.user_id and p.premium_until>now())
    and (select count(*) from public.messenger_stories s where s.user_id=new.user_id and s.created_at >= date_trunc('day',now())) >= 2 then
    raise exception 'Free accounts can post two stories per day';
  end if;
  return new;
end $$;
revoke all on function public.messenger_enforce_story_quota() from public,anon,authenticated;
create trigger messenger_story_daily_limit before insert on public.messenger_stories
for each row execute function public.messenger_enforce_story_quota();

create table public.messenger_bots (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  username text not null unique check (username ~ '^[a-zA-Z0-9_]{5,32}_bot$'),
  display_name text not null,
  description text not null default '',
  token_hash text not null,
  created_at timestamptz not null default now()
);

create or replace function public.messenger_create_bot(p_username text,p_display_name text,p_description text default '')
returns text language plpgsql security invoker set search_path = '' as $$
declare token text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  token := encode(extensions.gen_random_bytes(32),'hex');
  insert into public.messenger_bots(owner_id,username,display_name,description,token_hash)
  values(auth.uid(),p_username,p_display_name,coalesce(p_description,''),encode(extensions.digest(token,'sha256'),'hex'));
  return token;
end $$;
revoke all on function public.messenger_create_bot(text,text,text) from public,anon;
grant execute on function public.messenger_create_bot(text,text,text) to authenticated;

create table public.messenger_packs (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  kind text not null check (kind in ('emoji','sticker')),
  premium_only boolean not null default true,
  items jsonb not null default '[]',
  created_at timestamptz not null default now()
);

create index messenger_messages_conversation_time on public.messenger_messages(conversation_id,created_at desc);
create index messenger_members_user on public.messenger_members(user_id,conversation_id);
create index messenger_stories_expiry on public.messenger_stories(expires_at);

create or replace function public.messenger_is_admin()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.messenger_roles r where r.user_id = (select auth.uid()) and r.role = 'admin');
$$;
revoke all on function public.messenger_is_admin() from public, anon;
grant execute on function public.messenger_is_admin() to authenticated;

create or replace function public.messenger_is_member(p_conversation uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists(select 1 from public.messenger_members m where m.conversation_id=p_conversation and m.user_id=(select auth.uid()));
$$;
revoke all on function public.messenger_is_member(uuid) from public, anon;
grant execute on function public.messenger_is_member(uuid) to authenticated;

create or replace function public.messenger_create_conversation(
  p_kind text, p_title text, p_members uuid[]
) returns uuid language plpgsql security invoker set search_path = '' as $$
declare cid uuid; member uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if p_kind not in ('direct','group','channel','bot') then raise exception 'Invalid conversation type'; end if;
  insert into public.messenger_conversations(title,kind,owner_id)
  values(coalesce(p_title,''),p_kind,auth.uid()) returning id into cid;
  insert into public.messenger_members(conversation_id,user_id,member_role) values(cid,auth.uid(),'owner');
  foreach member in array coalesce(p_members,'{}'::uuid[]) loop
    if member <> auth.uid() then
      insert into public.messenger_members(conversation_id,user_id) values(cid,member) on conflict do nothing;
    end if;
  end loop;
  return cid;
end $$;
grant execute on function public.messenger_create_conversation(text,text,uuid[]) to authenticated;
revoke all on function public.messenger_create_conversation(text,text,uuid[]) from public, anon;

create or replace function public.messenger_create_story(p_media_path text,p_caption text default '')
returns uuid language plpgsql security invoker set search_path = '' as $$
declare sid uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if not exists(select 1 from public.messenger_profiles p where p.id=auth.uid() and p.premium_until>now())
    and (select count(*) from public.messenger_stories s where s.user_id=auth.uid() and s.created_at >= date_trunc('day',now())) >= 2 then
    raise exception 'Free accounts can post two stories per day';
  end if;
  insert into public.messenger_stories(user_id,media_path,caption) values(auth.uid(),p_media_path,coalesce(p_caption,'')) returning id into sid;
  return sid;
end $$;
grant execute on function public.messenger_create_story(text,text) to authenticated;
revoke all on function public.messenger_create_story(text,text) from public, anon;

create or replace function public.messenger_grant_premium(p_user uuid,p_days int default 30)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.messenger_is_admin() then raise exception 'Admin only'; end if;
  update public.messenger_profiles set premium_until=greatest(coalesce(premium_until,now()),now()) + make_interval(days=>greatest(1,least(p_days,3650))) where id=p_user;
end $$;
revoke all on function public.messenger_grant_premium(uuid,int) from public, anon;
grant execute on function public.messenger_grant_premium(uuid,int) to authenticated;

alter table public.messenger_roles enable row level security;
alter table public.messenger_conversations enable row level security;
alter table public.messenger_members enable row level security;
alter table public.messenger_messages enable row level security;
alter table public.messenger_contacts enable row level security;
alter table public.messenger_folders enable row level security;
alter table public.messenger_stories enable row level security;
alter table public.messenger_bots enable row level security;
alter table public.messenger_packs enable row level security;

create policy "roles visible to self and admins" on public.messenger_roles for select to authenticated using (user_id=auth.uid() or public.messenger_is_admin());
create policy "conversations visible to members" on public.messenger_conversations for select to authenticated using (public.messenger_is_member(id));
create policy "users create conversations" on public.messenger_conversations for insert to authenticated with check (owner_id=auth.uid());
create policy "conversation owners update" on public.messenger_conversations for update to authenticated using (owner_id=auth.uid()) with check (owner_id=auth.uid());
create policy "members visible in shared conversations" on public.messenger_members for select to authenticated using (public.messenger_is_member(conversation_id));
create policy "conversation owners add members" on public.messenger_members for insert to authenticated with check (exists(select 1 from public.messenger_conversations c where c.id=conversation_id and c.owner_id=auth.uid()));
create policy "members remove self or owner" on public.messenger_members for delete to authenticated using (user_id=auth.uid() or exists(select 1 from public.messenger_conversations c where c.id=conversation_id and c.owner_id=auth.uid()));
create policy "messages visible to members" on public.messenger_messages for select to authenticated using (public.messenger_is_member(conversation_id));
create policy "members send messages" on public.messenger_messages for insert to authenticated with check (sender_id=auth.uid() and public.messenger_is_member(conversation_id));
create policy "sender edits own messages" on public.messenger_messages for update to authenticated using (sender_id=auth.uid() and public.messenger_is_member(conversation_id)) with check (sender_id=auth.uid() and public.messenger_is_member(conversation_id));
create policy "contacts private to owner" on public.messenger_contacts for select to authenticated using (owner_id=auth.uid());
create policy "add own contacts" on public.messenger_contacts for insert to authenticated with check (owner_id=auth.uid());
create policy "remove own contacts" on public.messenger_contacts for delete to authenticated using (owner_id=auth.uid());
create policy "folders private to owner" on public.messenger_folders for all to authenticated using (owner_id=auth.uid()) with check (owner_id=auth.uid());
create policy "stories visible to signed in users" on public.messenger_stories for select to authenticated using (expires_at>now());
create policy "owners delete their stories" on public.messenger_stories for delete to authenticated using (user_id=auth.uid());
create policy "owners publish stories subject to daily quota" on public.messenger_stories for insert to authenticated with check (user_id=auth.uid());
create policy "bots visible to owner and admins" on public.messenger_bots for select to authenticated using (owner_id=auth.uid() or public.messenger_is_admin());
create policy "users create own bots" on public.messenger_bots for insert to authenticated with check (owner_id=auth.uid());
create policy "bot owner manages bots" on public.messenger_bots for update using (owner_id=auth.uid()) with check (owner_id=auth.uid());
create policy "premium packs visible to premium users" on public.messenger_packs for select to authenticated using (owner_id=auth.uid() or not premium_only or exists(select 1 from public.messenger_profiles p where p.id=auth.uid() and p.premium_until>now()));
create policy "premium owners create packs" on public.messenger_packs for insert to authenticated with check (owner_id=auth.uid() and exists(select 1 from public.messenger_profiles p where p.id=auth.uid() and p.premium_until>now()));
create policy "pack owner manages packs" on public.messenger_packs for update using (owner_id=auth.uid()) with check (owner_id=auth.uid());

grant select on public.messenger_profiles,public.messenger_roles,public.messenger_conversations,public.messenger_members,public.messenger_messages,public.messenger_contacts,public.messenger_folders,public.messenger_stories,public.messenger_bots,public.messenger_packs to authenticated;
grant update on public.messenger_profiles to authenticated;
grant update (messenger_username, display_name, avatar_url, messenger_bio) on public.profiles to authenticated;
grant insert,update,delete on public.messenger_contacts,public.messenger_folders to authenticated;
grant insert,update,delete on public.messenger_messages to authenticated;
grant insert,update,delete on public.messenger_conversations,public.messenger_members to authenticated;
grant insert,update,delete on public.messenger_stories,public.messenger_bots,public.messenger_packs to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('messenger-media','messenger-media',false,4194304,array['image/jpeg','image/png','image/webp','image/gif','video/mp4','application/pdf','application/octet-stream'])
on conflict(id) do update set public=false,file_size_limit=4194304;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('messenger-stories','messenger-stories',false,null,array['image/jpeg','image/png','image/webp','image/gif','video/mp4'])
on conflict(id) do update set public=false,file_size_limit=null;
create policy "members read messenger attachments" on storage.objects for select to authenticated using (bucket_id='messenger-media' and (storage.foldername(name))[1] in (select m.conversation_id::text from public.messenger_members m where m.user_id=auth.uid()));
create policy "signed users read active stories" on storage.objects for select to authenticated using (bucket_id='messenger-media' and exists(select 1 from public.messenger_stories s where s.media_path=name and s.expires_at>now()));
create policy "signed users read profile avatars" on storage.objects for select to authenticated using (bucket_id='messenger-media' and exists(select 1 from public.messenger_profiles p where p.avatar_url=name));
create policy "premium users read premium pack media" on storage.objects for select to authenticated using (bucket_id='messenger-media' and exists(select 1 from public.messenger_packs p cross join lateral jsonb_array_elements(p.items) as item(value) where item.value->>'path'=name and (p.owner_id=auth.uid() or not p.premium_only or exists(select 1 from public.messenger_profiles me where me.id=auth.uid() and me.premium_until>now()))));
create policy "signed users read active story files" on storage.objects for select to authenticated using (bucket_id='messenger-stories' and exists(select 1 from public.messenger_stories s where s.media_path=name and s.expires_at>now()));
create policy "users upload own story files" on storage.objects for insert to authenticated with check (bucket_id='messenger-stories' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "members upload messenger attachments" on storage.objects for insert to authenticated with check (bucket_id='messenger-media' and (storage.foldername(name))[1] in (select m.conversation_id::text from public.messenger_members m where m.user_id=auth.uid()) and (metadata->>'size')::bigint <= 4194304);
create policy "owners upload own profile media" on storage.objects for insert to authenticated with check (bucket_id='messenger-media' and (storage.foldername(name))[1]=auth.uid()::text);
create policy "owners replace own profile media" on storage.objects for update to authenticated using (bucket_id='messenger-media' and (storage.foldername(name))[1]=auth.uid()::text) with check (bucket_id='messenger-media' and (storage.foldername(name))[1]=auth.uid()::text);

do $
begin
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messenger_messages') then
    alter publication supabase_realtime add table public.messenger_messages;
  end if;
  if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='messenger_conversations') then
    alter publication supabase_realtime add table public.messenger_conversations;
  end if;
end $;
