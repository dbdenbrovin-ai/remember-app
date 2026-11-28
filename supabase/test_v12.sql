\set ON_ERROR_STOP 1
insert into auth.users(id,email,raw_user_meta_data) values ('11111111-1111-1111-1111-111111111111','a@x','{"nickname":"aaa"}');
set role authenticated;
set request.jwt.claim.sub='11111111-1111-1111-1111-111111111111';
-- клиентский id и время
insert into lists(id,owner_id,name,updated_at) values ('aaaaaaaa-0000-0000-0000-000000000001','11111111-1111-1111-1111-111111111111','L', now() - interval '1 hour');
insert into tasks(id,list_id,title,updated_at) values ('bbbbbbbb-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','T', now() - interval '1 hour');
-- повторная вставка (ретрай) — без ошибки
insert into tasks(id,list_id,title) values ('bbbbbbbb-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','T') on conflict do nothing;
-- время из будущего обрезается
insert into task_steps(id,task_id,list_id,title,updated_at) values ('cccccccc-0000-0000-0000-000000000001','bbbbbbbb-0000-0000-0000-000000000001','aaaaaaaa-0000-0000-0000-000000000001','s', now() + interval '1 day');
select 'step future clamped', updated_at <= now() + interval '1 minute' from task_steps;
-- онлайн-правка без updated_at → now()
update tasks set title='online' where id='bbbbbbbb-0000-0000-0000-000000000001';
select 'online edit', title, updated_at > now() - interval '1 minute' from tasks;
-- старая офлайн-правка проигрывает
update tasks set title='old offline', updated_at = now() - interval '10 minutes' where id='bbbbbbbb-0000-0000-0000-000000000001';
select 'old offline loses', title = 'online' from tasks;
-- новая офлайн-правка (часы клиента чуть впереди) выигрывает
update tasks set title='new offline', updated_at = now() + interval '1 minute' where id='bbbbbbbb-0000-0000-0000-000000000001';
select 'new offline wins', title = 'new offline' from tasks;
update task_steps set done = true, updated_at = now() + interval '2 minutes' where id='cccccccc-0000-0000-0000-000000000001';
select 'step lww', done from task_steps;
reset role;
