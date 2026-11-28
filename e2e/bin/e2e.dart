// Сквозной тест против реального Supabase: 3 тестовых пользователя, друзья, общий список, realtime.
// Запуск: dart run bin/e2e.dart  (берёт ключи из ../.supabase.env; секретный ключ используется
// только здесь, на сервере сборки, для создания/удаления тестовых пользователей).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'package:supabase/supabase.dart';

late String url, pub, secret;
final created = <String>[];
var failures = 0;

void ok(bool cond, String what) {
  stdout.writeln('${cond ? '  ✅' : '  ❌'} $what');
  if (!cond) failures++;
}

Future<String> adminCreate(String email, String pass, String nick, String name) async {
  final r = await http.post(Uri.parse('$url/auth/v1/admin/users'),
      headers: {'apikey': secret, 'Authorization': 'Bearer $secret', 'content-type': 'application/json'},
      body: jsonEncode({'email': email, 'password': pass, 'email_confirm': true,
        'user_metadata': {'nickname': nick, 'display_name': name}}));
  if (r.statusCode >= 300) throw 'create user failed: ${r.statusCode} ${r.body}';
  final id = jsonDecode(r.body)['id'] as String;
  created.add(id);
  return id;
}

Future<void> adminDelete(String id) async {
  final r = await http.delete(Uri.parse('$url/auth/v1/admin/users/$id'),
      headers: {'apikey': secret, 'Authorization': 'Bearer $secret'});
  stdout.writeln('  🧹 delete user $id → ${r.statusCode}');
}

Future<SupabaseClient> login(String email, String pass) async {
  final c = SupabaseClient(url, pub);
  await c.auth.signInWithPassword(email: email, password: pass);
  return c;
}

Future<void> main() async {
  final env = <String, String>{};
  for (final l in File('${Directory.current.path}/../.supabase.env').readAsLinesSync()) {
    final i = l.indexOf('=');
    if (i > 0) env[l.substring(0, i).trim()] = l.substring(i + 1).trim();
  }
  url = env['SUPABASE_URL']!;
  pub = env['SUPABASE_PUBLISHABLE_KEY']!;
  secret = env['SUPABASE_SECRET_KEY']!;
  final tag = DateTime.now().millisecondsSinceEpoch.toRadixString(36);
  final pass = 'Test-$tag-Pass!9';
  var code = 0;
  try {
    stdout.writeln('1) Регистрация тестовых пользователей');
    final aId = await adminCreate('e2e.a.$tag@example.com', pass, 'e2ea_$tag', 'Тест А');
    final bId = await adminCreate('e2e.b.$tag@example.com', pass, 'e2eb_$tag', 'Тест Б');
    final cId = await adminCreate('e2e.c.$tag@example.com', pass, 'e2ec_$tag', 'Чужой');
    final a = await login('e2e.a.$tag@example.com', pass);
    final b = await login('e2e.b.$tag@example.com', pass);
    final c = await login('e2e.c.$tag@example.com', pass);
    ok(a.auth.currentUser?.id == aId && b.auth.currentUser?.id == bId, 'вход по e-mail/паролю (publishable key)');

    stdout.writeln('2) Схема и профили');
    try {
      final p = await a.from('profiles').select().eq('id', aId).single();
      ok(p['nickname'] == 'e2ea_$tag', 'профиль создан триггером, ник = ${p['nickname']}');
    } on PostgrestException catch (e) {
      stdout.writeln('  ⛔ Схема не установлена в Supabase (${e.code}: ${e.message}).');
      stdout.writeln('     Выполните supabase/migration.sql в SQL Editor и запустите тест снова.');
      code = 2;
      return;
    }
    ok(await a.rpc('nickname_available', params: {'p_nick': 'e2eb_$tag'}) == false, 'занятый ник определяется');
    ok(await a.rpc('nickname_available', params: {'p_nick': 'free_$tag'}) == true, 'свободный ник определяется');

    stdout.writeln('3) Заявка в друзья → отклонение');
    ok(await a.rpc('send_friend_request', params: {'p_nickname': 'e2eb_$tag'}) == 'sent', 'A отправил заявку B');
    var inc = await b.from('friend_requests').select().eq('to_id', bId).eq('status', 'pending');
    ok(inc.length == 1, 'B видит входящую заявку');
    ok((await c.from('friend_requests').select()).isEmpty, 'C не видит чужие заявки');
    await b.rpc('respond_friend_request', params: {'p_request': inc.first['id'], 'p_accept': false});
    ok((await a.from('friendships').select()).isEmpty, 'после отклонения дружбы нет');

    stdout.writeln('4) Повторная заявка → принятие');
    ok(await a.rpc('send_friend_request', params: {'p_nickname': 'e2eb_$tag'}) == 'sent', 'A отправил заявку снова');
    inc = await b.from('friend_requests').select().eq('to_id', bId).eq('status', 'pending');
    await b.rpc('respond_friend_request', params: {'p_request': inc.first['id'], 'p_accept': true});
    final fa = await a.from('friendships').select().eq('user_id', aId);
    final fb = await b.from('friendships').select().eq('user_id', bId);
    ok(fa.length == 1 && fb.length == 1, 'дружба в обе стороны');

    stdout.writeln('5) Общий список + RLS');
    final list = await a.from('lists').insert({'name': 'Покупки e2e', 'emoji': '🛒', 'color': '#3EBFA6'}).select().single();
    final listId = list['id'] as String;
    ok((await b.from('lists').select().eq('id', listId)).isEmpty, 'до приглашения B список не видит');
    await a.rpc('add_list_member', params: {'p_list': listId, 'p_user': bId});
    ok((await b.from('lists').select().eq('id', listId)).length == 1, 'после приглашения B видит список');
    try {
      await c.rpc('add_list_member', params: {'p_list': listId, 'p_user': cId});
      ok(false, 'C не может добавить себя в чужой список');
    } on PostgrestException {
      ok(true, 'C не может добавить себя в чужой список');
    }

    stdout.writeln('6) Realtime');
    final gotB = Completer<String>();
    final gotA = Completer<String>();
    final chB = b.channel('e2e-b-$tag')
      ..onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'tasks',
          callback: (p) { if (!gotB.isCompleted) gotB.complete(p.newRecord['title'] as String); });
    final chA = a.channel('e2e-a-$tag')
      ..onPostgresChanges(event: PostgresChangeEvent.update, schema: 'public', table: 'tasks',
          callback: (p) { if (!gotA.isCompleted && p.newRecord['done'] == true) gotA.complete(p.newRecord['title'] as String); });
    final subB = Completer<void>(), subA = Completer<void>();
    chB.subscribe((s, e) { if (s == RealtimeSubscribeStatus.subscribed && !subB.isCompleted) subB.complete(); });
    chA.subscribe((s, e) { if (s == RealtimeSubscribeStatus.subscribed && !subA.isCompleted) subA.complete(); });
    await Future.wait([subA.future, subB.future]).timeout(const Duration(seconds: 20));
    await Future.delayed(const Duration(seconds: 2));
    final task = await a.from('tasks').insert({'list_id': listId, 'title': 'Молоко', 'assigned_to': bId}).select().single();
    final t1 = await gotB.future.timeout(const Duration(seconds: 15), onTimeout: () => '');
    ok(t1 == 'Молоко', 'B получил новую задачу A в реальном времени');
    await b.from('tasks').update({'done': true}).eq('id', task['id']);
    final t2 = await gotA.future.timeout(const Duration(seconds: 15), onTimeout: () => '');
    ok(t2 == 'Молоко', 'A получил отметку «выполнено» от B в реальном времени');
    await b.from('task_steps').insert({'task_id': task['id'], 'list_id': listId, 'title': '2 пакета'});
    ok((await a.from('task_steps').select().eq('task_id', task['id'])).length == 1, 'шаги задачи общие');
    ok((await c.from('tasks').select()).isEmpty && (await c.from('lists').select()).isEmpty, 'C не видит чужие списки/задачи');
    try {
      await c.from('tasks').insert({'list_id': listId, 'title': 'hack'});
      ok(false, 'C не может писать в чужой список');
    } on PostgrestException {
      ok(true, 'C не может писать в чужой список');
    }
    await b.rpc('remove_list_member', params: {'p_list': listId, 'p_user': bId});
    ok((await b.from('lists').select().eq('id', listId)).isEmpty, 'B вышел из списка');
    stdout.writeln('7) v1.1: галочка и аватарки');
    try {
      await a.from('profiles').select('verified,avatar_url').eq('id', aId).single();
      var blocked = false;
      try {
        await a.from('profiles').update({'verified': true}).eq('id', aId);
      } on PostgrestException {
        blocked = true;
      }
      final v = await a.from('profiles').select('verified').eq('id', aId).single();
      ok(v['verified'] == false, 'пользователь не может сам поставить себе галочку${blocked ? ' (запрещено правами)' : ''}');
      final jpg = base64Decode('/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AKp//2Q==');
      await a.storage.from('avatars').uploadBinary('$aId/avatar.jpg', jpg,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
      final pubUrl = a.storage.from('avatars').getPublicUrl('$aId/avatar.jpg');
      final r = await http.get(Uri.parse(pubUrl));
      ok(r.statusCode == 200, 'аватарка загружена и доступна по публичной ссылке');
      var foreign = false;
      try {
        await a.storage.from('avatars').uploadBinary('$bId/avatar.jpg', jpg, fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg'));
      } on StorageException {
        foreign = true;
      }
      ok(foreign, 'нельзя загрузить аватар в чужую папку');
      await a.from('profiles').update({'avatar_url': '$pubUrl?v=1'}).eq('id', aId);
      final pb = await b.from('profiles').select('avatar_url').eq('id', aId).single();
      ok((pb['avatar_url'] as String?)?.startsWith(pubUrl) == true, 'друг видит новую аватарку');
      await a.storage.from('avatars').remove(['$aId/avatar.jpg']);
    } on PostgrestException catch (e) {
      stdout.writeln('  ⏭  v1.1 ещё не применена в Supabase (${e.message}) — пропускаю');
    }
    stdout.writeln('8) v1.2: офлайн-синхронизация (клиентские id, повторы, LWW)');
    {
      String uuid() {
        final r = Random.secure();
        String h(int n) => List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
        return '${h(8)}-${h(4)}-4${h(3)}-a${h(3)}-${h(12)}';
      }

      final lid = uuid(), tid = uuid(), sid = uuid();
      final ts = DateTime.now().toUtc().toIso8601String();
      final listRow = {'id': lid, 'owner_id': aId, 'name': 'Офлайн', 'color': '#5B6CF0', 'created_at': ts, 'updated_at': ts};
      await a.from('lists').upsert(listRow, onConflict: 'id', ignoreDuplicates: true);
      await a.from('lists').upsert(listRow, onConflict: 'id', ignoreDuplicates: true); // повтор после обрыва связи
      final taskRow = {'id': tid, 'list_id': lid, 'title': 'Создано офлайн', 'created_at': ts, 'updated_at': ts};
      await a.from('tasks').upsert(taskRow, onConflict: 'id', ignoreDuplicates: true);
      await a.from('tasks').upsert(taskRow, onConflict: 'id', ignoreDuplicates: true);
      ok((await a.from('tasks').select().eq('id', tid)).length == 1, 'строки с id клиента создаются, повтор отправки не дублирует');
      var v12 = true;
      try {
        await a.from('task_steps').select('updated_at').limit(1);
      } on PostgrestException {
        v12 = false;
      }
      if (v12) {
        await a.from('task_steps').upsert({'id': sid, 'task_id': tid, 'list_id': lid, 'title': 'шаг', 'updated_at': ts},
            onConflict: 'id', ignoreDuplicates: true);
        await a.from('tasks').update({'title': 'Свежая правка'}).eq('id', tid);
        final old = DateTime.now().toUtc().subtract(const Duration(minutes: 10)).toIso8601String();
        await a.from('tasks').update({'title': 'Старая офлайн-правка', 'updated_at': old}).eq('id', tid);
        final t1 = await a.from('tasks').select('title').eq('id', tid).single();
        ok(t1['title'] == 'Свежая правка', 'LWW: старая офлайн-правка не затирает более новую');
        final newer = DateTime.now().toUtc().add(const Duration(seconds: 30)).toIso8601String();
        await a.from('tasks').update({'title': 'Новая офлайн-правка', 'updated_at': newer}).eq('id', tid);
        final t2 = await a.from('tasks').select('title').eq('id', tid).single();
        ok(t2['title'] == 'Новая офлайн-правка', 'LWW: более новая офлайн-правка применяется');
        final fut = DateTime.now().toUtc().add(const Duration(days: 2)).toIso8601String();
        await a.from('task_steps').update({'done': true, 'updated_at': fut}).eq('id', sid);
        final st = await a.from('task_steps').select('done,updated_at').eq('id', sid).single();
        ok(st['done'] == true && DateTime.parse(st['updated_at']).isBefore(DateTime.now().toUtc().add(const Duration(minutes: 6))),
            'время из будущего обрезается (защита от неверных часов)');
      } else {
        String? code;
        try {
          await a.from('task_steps').upsert({'id': sid, 'task_id': tid, 'list_id': lid, 'title': 'шаг', 'updated_at': ts},
              onConflict: 'id', ignoreDuplicates: true);
        } on PostgrestException catch (e) {
          code = e.code;
        }
        ok(code == 'PGRST204', 'без v1.2 сервер отвечает PGRST204 — приложение повторит без updated_at ($code)');
        await a.from('task_steps').upsert({'id': sid, 'task_id': tid, 'list_id': lid, 'title': 'шаг'},
            onConflict: 'id', ignoreDuplicates: true);
        ok((await a.from('task_steps').select().eq('id', sid)).length == 1, 'повтор без updated_at проходит');
        stdout.writeln('  ⏭  v1.2 ещё не применена в Supabase — LWW-проверки пропущены');
      }
      await a.from('lists').delete().eq('id', lid);
      ok((await a.from('tasks').select().eq('id', tid)).isEmpty, 'удаление списка удаляет его задачи');
    }
    await a.removeChannel(chA);
    await b.removeChannel(chB);
    for (final cl in [a, b, c]) {
      await cl.dispose();
    }
  } catch (e, st) {
    stdout.writeln('  ❌ Ошибка: $e\n$st');
    failures++;
  } finally {
    stdout.writeln('9) Удаление тестовых пользователей');
    for (final id in created) {
      await adminDelete(id);
    }
    stdout.writeln(code == 2 ? 'ИТОГ: схема не установлена' : (failures == 0 ? 'ИТОГ: всё прошло ✅' : 'ИТОГ: ошибок $failures ❌'));
    exit(code != 0 ? code : (failures == 0 ? 0 : 1));
  }
}
