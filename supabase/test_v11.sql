\set ON_ERROR_STOP 1
insert into auth.users(id,email,raw_user_meta_data) values ('44444444-4444-4444-4444-444444444444','m@x','{"nickname":"mih"}');
-- (migration.sql applied before)
select nickname, verified from profiles where nickname in ('mih','misha') order by 1;
set role authenticated;
set request.jwt.claim.sub='11111111-1111-1111-1111-111111111111';
update profiles set display_name='Миша2', avatar_url='https://x/a.jpg' where id=auth.uid();
do $$ begin
  begin update profiles set verified=true where id=auth.uid(); raise notice 'column update allowed?!'; exception when insufficient_privilege then raise notice 'verified column blocked: %', sqlerrm; end;
end $$;
select nickname, display_name, avatar_url, verified from profiles where id=auth.uid();
insert into storage.objects(bucket_id,name) values ('avatars','11111111-1111-1111-1111-111111111111/avatar.jpg');
do $$ begin
  begin insert into storage.objects(bucket_id,name) values ('avatars','22222222-2222-2222-2222-222222222222/avatar.jpg'); raise exception 'LEAK'; exception when insufficient_privilege then raise notice 'foreign folder blocked'; end;
end $$;
reset role;
select id, public from storage.buckets;
