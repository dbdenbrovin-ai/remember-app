\set ON_ERROR_STOP 1
insert into auth.users(id,email,raw_user_meta_data) values
 ('11111111-1111-1111-1111-111111111111','a@x','{"nickname":"misha","display_name":"Миша"}'),
 ('22222222-2222-2222-2222-222222222222','b@x','{"nickname":"anya"}'),
 ('33333333-3333-3333-3333-333333333333','c@x','{"nickname":"Misha"}');
select nickname, display_name from profiles order by nickname;
set role authenticated;
-- A
set request.jwt.claim.sub='11111111-1111-1111-1111-111111111111';
select send_friend_request('anya') as r1;
select send_friend_request('ANYA') as r2;
insert into lists(name,emoji) values ('Покупки','🛒') returning name, owner_id;
select count(*) as a_lists from lists;
-- B declines
set request.jwt.claim.sub='22222222-2222-2222-2222-222222222222';
select count(*) as b_lists_before from lists;
select respond_friend_request((select id from friend_requests where to_id=auth.uid() and status='pending'), false);
select count(*) as b_friends from friendships;
-- A again, B accepts
set request.jwt.claim.sub='11111111-1111-1111-1111-111111111111';
select send_friend_request('anya') as r3;
set request.jwt.claim.sub='22222222-2222-2222-2222-222222222222';
select respond_friend_request((select id from friend_requests where to_id=auth.uid() and status='pending'), true);
select count(*) as b_friends from friendships;
-- A shares list with B
set request.jwt.claim.sub='11111111-1111-1111-1111-111111111111';
select add_list_member((select id from lists where name='Покупки'), '22222222-2222-2222-2222-222222222222');
insert into tasks(list_id,title,assigned_to) select id,'Молоко','22222222-2222-2222-2222-222222222222' from lists where name='Покупки';
set request.jwt.claim.sub='22222222-2222-2222-2222-222222222222';
select l.name, l.is_shared, (select count(*) from tasks) tasks, (select count(*) from list_members) members from lists l;
update tasks set done=true returning title, done;
insert into task_steps(task_id,title) select id,'2 пакета' from tasks returning title;
-- C (stranger) sees nothing, cannot inject
set request.jwt.claim.sub='33333333-3333-3333-3333-333333333333';
select (select count(*) from lists) l, (select count(*) from tasks) t, (select count(*) from task_steps) s, (select count(*) from list_members) m;
do $$ begin
  begin insert into tasks(list_id,title) select id,'hack' from lists; exception when others then raise notice 'ok blocked'; end;
end $$;
do $$ declare lid uuid; begin
  set local role postgres; select id into lid from lists limit 1; set local role authenticated;
  begin insert into tasks(list_id,title) values (lid,'hack'); raise exception 'LEAK'; exception when insufficient_privilege then raise notice 'insert blocked: %', sqlerrm; end;
  begin perform add_list_member(lid, auth.uid()); raise exception 'LEAK2'; exception when raise_exception then if sqlerrm like 'LEAK%' then raise; end if; raise notice 'add_member blocked: %', sqlerrm; end;
end $$;
-- B cannot delete A's list, but can leave
set request.jwt.claim.sub='22222222-2222-2222-2222-222222222222';
delete from lists; select count(*) as still_lists from lists;
select remove_list_member((select id from lists limit 1), auth.uid());
select count(*) as b_lists_after_leave from lists;
reset role;
select nickname_available('misha') a, nickname_available('free_name') b, nickname_available('x') c;
