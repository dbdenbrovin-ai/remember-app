-- Remember!: поставить галочку подтверждения пользователю mih
-- Supabase → SQL Editor → вставить → Run. (Требует колонку verified из migration.sql v1.1)
update public.profiles set verified = true where lower(nickname::text) = 'mih';
-- Проверка:
select nickname, display_name, verified from public.profiles where lower(nickname::text) = 'mih';
-- Чтобы подтвердить другого пользователя — замените 'mih' на его ник.
