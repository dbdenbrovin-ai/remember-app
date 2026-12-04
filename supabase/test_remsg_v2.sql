-- Behaviour test for REMsg 2.0 (local Postgres with test_stub.sql + migrations).
\set ON_ERROR_STOP 1
insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-00000000000a','a@x'),('00000000-0000-0000-0000-00000000000b','b@x'),('00000000-0000-0000-0000-00000000000c','c@x')
 on conflict do nothing;
insert into public.profiles(id,nickname,display_name,verified) values
 ('00000000-0000-0000-0000-00000000000a','mih','Миша',true),('00000000-0000-0000-0000-00000000000b','ann','Аня',false),('00000000-0000-0000-0000-00000000000c','eve','Ева',false)
 on conflict (id) do update set nickname = excluded.nickname, display_name = excluded.display_name, verified = excluded.verified;
grant usage on schema private to authenticated;

create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin perform set_config('request.jwt.claim.sub', u, false); execute 'set role authenticated'; end $$;

-- A opens a direct chat with B twice -> same id
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into public.remsg_profiles(user_id, source, display_name) values ((select auth.uid()), 'remember', 'Миша');
do $$ declare x uuid; y uuid; begin
  x := public.remsg_open_direct('00000000-0000-0000-0000-00000000000b');
  y := public.remsg_open_direct('00000000-0000-0000-0000-00000000000b');
  if x <> y then raise exception 'direct dedupe failed'; end if;
  perform pg_sleep(0);
end $$;
do $$ declare x uuid; begin
  x := public.remsg_open_direct('00000000-0000-0000-0000-00000000000b');
  insert into public.remsg_messages(conversation_id, sender_id, body, client_id) values (x, auth.uid(), 'Привет', 'c1');
  begin
    insert into public.remsg_messages(conversation_id, sender_id, body, client_id) values (x, auth.uid(), 'Привет', 'c1');
    raise exception 'client_id idempotency failed';
  exception when unique_violation then null; end;
  perform public.remsg_create_chat('channel', 'Новости', 'desc', array['00000000-0000-0000-0000-00000000000b'::uuid]);
end $$;
reset role;

-- B: sees the direct chat + channel, unread = 1 in direct, cannot post in channel, can comment
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
do $$ declare r record; ch uuid; post uuid; n int; begin
  select count(*) into n from public.remsg_chat_list();
  if n <> 2 then raise exception 'B should see 2 chats, got %', n; end if;
  select unread into n from public.remsg_chat_list() where kind = 'direct';
  if n <> 1 then raise exception 'unread should be 1, got %', n; end if;
  select id into ch from public.remsg_chat_list() where kind = 'channel';
  begin
    insert into public.remsg_messages(conversation_id, sender_id, body) values (ch, auth.uid(), 'spam');
    raise exception 'subscriber posted to channel';
  exception when insufficient_privilege then null; end;
  begin
    update public.remsg_members set role = 'owner' where conversation_id = ch and user_id = auth.uid();
    raise exception 'role escalation';
  exception when insufficient_privilege then null; end;
end $$;
reset role;

-- A posts in channel; B reads (view counter) and comments, reacts
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
insert into public.remsg_messages(conversation_id, sender_id, body)
  select id, auth.uid(), 'Первый пост' from public.remsg_conversations where kind = 'channel';
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
do $$ declare ch uuid; post uuid; v int; begin
  select id into ch from public.remsg_chat_list() where kind = 'channel';
  select id into post from public.remsg_messages where conversation_id = ch and kind = 'text';
  perform public.remsg_mark_read(ch);
  select views into v from public.remsg_messages where id = post;
  if v <> 1 then raise exception 'views should be 1, got %', v; end if;
  insert into public.remsg_messages(conversation_id, sender_id, body, thread_root_id) values (ch, auth.uid(), 'Круто!', post);
  insert into public.remsg_reactions(message_id, conversation_id, user_id, emoji) values (post, ch, auth.uid(), '🔥');
  select comments_count into v from public.remsg_messages where id = post;
  if v <> 1 then raise exception 'comments should be 1, got %', v; end if;
end $$;
reset role;

-- C (outsider) sees nothing
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
do $$ declare n int; begin
  select count(*) into n from public.remsg_messages; if n <> 0 then raise exception 'C leaked % messages', n; end if;
  select count(*) into n from public.remsg_conversations; if n <> 0 then raise exception 'C leaked chats'; end if;
  select count(*) into n from public.remsg_reactions; if n <> 0 then raise exception 'C leaked reactions'; end if;
  select count(*) into n from public.remsg_get_profiles(array['00000000-0000-0000-0000-00000000000a'::uuid]) where verified;
  if n <> 1 then raise exception 'verified flag missing'; end if;
end $$;
reset role;

-- privacy: B allows messages only from contacts -> C cannot open a direct chat
update public.remsg_profiles set privacy = jsonb_set(privacy, '{messages}', '"contacts"') where user_id = '00000000-0000-0000-0000-00000000000b';
insert into public.remsg_profiles(user_id, privacy) values ('00000000-0000-0000-0000-00000000000b',
  '{"last_seen":"nobody","avatar":"everyone","messages":"contacts","groups":"everyone"}') on conflict (user_id) do update set privacy = excluded.privacy;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
do $$ begin
  perform public.remsg_open_direct('00000000-0000-0000-0000-00000000000b');
  raise exception 'privacy not enforced';
exception when raise_exception then
  if sqlerrm <> 'privacy_restricted' then raise; end if;
end $$;
do $$ declare h boolean; begin
  select last_seen_hidden into h from public.remsg_get_profiles(array['00000000-0000-0000-0000-00000000000b'::uuid]);
  if not h then raise exception 'last seen not hidden'; end if;
end $$;
reset role;
select 'REMSG V2 TESTS PASSED' as result;
