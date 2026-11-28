import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:remember/sync/sync_core.dart';
import 'package:remember/sync/supabase_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Сервер-заглушка с той же логикой, что триггер touch_updated_at (LWW).
class FakeServer implements RemoteApi {
  final Map<String, Map<String, Row>> t = {for (final x in syncTables) x: {}};
  bool offline = false;
  final calls = <String>[];
  Set<String> forbiddenIds = {};

  void _check(String id) {
    if (offline) throw const SocketException('Failed host lookup');
    if (forbiddenIds.contains(id)) {
      throw const PostgrestException(message: 'new row violates row-level security policy', code: '42501');
    }
  }

  @override
  Future<void> insert(String table, Row row) async {
    _check(row['id']);
    calls.add('insert $table ${row['id']}');
    if (table == 'tasks' && !t['lists']!.containsKey(row['list_id'])) {
      throw const PostgrestException(message: 'violates foreign key constraint', code: '23503');
    }
    t[table]!.putIfAbsent(row['id'], () => Row.from(row));
  }

  @override
  Future<void> update(String table, String id, Row patch) async {
    _check(id);
    calls.add('update $table $id');
    final old = t[table]![id];
    if (old == null) return; // 0 строк — удалено
    final nt = parseTs(patch['updated_at']);
    final ot = parseTs(old['updated_at']);
    if (nt != null && ot != null && nt.isBefore(ot.subtract(const Duration(seconds: 2)))) return; // LWW: старое проигрывает
    old.addAll(patch);
  }

  @override
  Future<void> delete(String table, String id) async {
    _check(id);
    calls.add('delete $table $id');
    t[table]!.remove(id);
    if (table == 'lists') {
      t['tasks']!.removeWhere((_, r) => r['list_id'] == id);
      t['task_steps']!.removeWhere((_, r) => r['list_id'] == id);
    }
    if (table == 'tasks') t['task_steps']!.removeWhere((_, r) => r['task_id'] == id);
  }

  List<Row> snap(String table) => t[table]!.values.map((r) => Row.from(r)).toList();
}

void main() {
  late DateTime now;
  late MemoryLocalDb db;
  late SyncCore core;
  late FakeServer server;

  setUp(() {
    now = DateTime.utc(2026, 11, 28, 12);
    db = MemoryLocalDb();
    core = SyncCore(db, clock: () => now);
    server = FakeServer();
  });

  void tick([int s = 10]) => now = now.add(Duration(seconds: s));

  Future<void> syncAll() async {
    await core.flush(server, classifyError);
    for (final tb in syncTables) {
      core.mergeRemote(tb, server.snap(tb));
    }
  }

  test('офлайн: создание/правка/удаление работают локально и копятся в очереди', () async {
    server.offline = true;
    core.insert('lists', {'id': 'L1', 'owner_id': 'u', 'name': 'Покупки'});
    tick();
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'Хлеб', 'done': false});
    tick();
    core.insert('tasks', {'id': 'T2', 'list_id': 'L1', 'title': 'Молоко', 'done': false});
    tick();
    core.update('tasks', 'T1', {'done': true});
    expect(core.row('tasks', 'T1')!['done'], true);
    final r = await core.flush(server, classifyError);
    expect(r.stoppedOffline, true);
    expect(core.pendingCount, greaterThan(0));
    expect(server.t['tasks'], isEmpty);
  });

  test('после появления интернета очередь уходит по порядку, затем pull', () async {
    server.offline = true;
    core.insert('lists', {'id': 'L1', 'owner_id': 'u', 'name': 'Покупки'});
    tick();
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'Хлеб', 'done': false});
    tick();
    core.update('lists', 'L1', {'name': 'Продукты'});
    tick();
    core.update('tasks', 'T1', {'done': true});
    await core.flush(server, classifyError);
    server.offline = false;
    final r = await core.flush(server, classifyError);
    expect(r.stoppedOffline, false);
    expect(r.dropped, 0);
    expect(core.pendingCount, 0);
    // список вставлен раньше задачи (иначе FK упал бы)
    expect(server.calls.first, 'insert lists L1');
    expect(server.t['lists']!['L1']!['name'], 'Продукты');
    expect(server.t['tasks']!['T1']!['done'], true);
  });

  test('сжатие очереди: правки новой строки сливаются во вставку', () async {
    server.offline = true;
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'A'});
    core.update('tasks', 'T1', {'title': 'B'});
    core.update('tasks', 'T1', {'important': true});
    expect(core.pendingCount, 1);
    expect(core.outbox.single.op, 'insert');
    expect(core.outbox.single.data['title'], 'B');
  });

  test('удаление строки, которой ещё нет на сервере, убирает её из очереди целиком', () async {
    server.offline = true;
    core.insert('lists', {'id': 'L1', 'owner_id': 'u', 'name': 'X'});
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'A'});
    core.insert('task_steps', {'id': 'S1', 'task_id': 'T1', 'list_id': 'L1', 'title': 's'});
    core.delete('lists', 'L1');
    expect(core.pendingCount, 0);
    expect(core.rows('tasks'), isEmpty);
    expect(core.rows('task_steps'), isEmpty);
  });

  test('удаление офлайн не воскрешается при pull', () async {
    server.t['lists']!['L1'] = {'id': 'L1', 'name': 'X', 'updated_at': '2026-11-28T11:00:00Z'};
    server.t['tasks']!['T1'] = {'id': 'T1', 'list_id': 'L1', 'title': 'A', 'updated_at': '2026-11-28T11:00:00Z'};
    await syncAll();
    expect(core.row('tasks', 'T1'), isNotNull);
    server.offline = true;
    core.delete('tasks', 'T1');
    for (final tb in syncTables) {
      core.mergeRemote(tb, server.snap(tb)); // старый снимок, задача ещё есть на сервере
    }
    expect(core.row('tasks', 'T1'), isNull);
    server.offline = false;
    await syncAll();
    expect(server.t['tasks'], isEmpty);
    expect(core.pendingCount, 0);
  });

  test('конфликт LWW: более поздняя правка на сервере побеждает старую офлайн-правку', () async {
    server.t['lists']!['L1'] = {'id': 'L1', 'name': 'X', 'updated_at': '2026-11-28T11:00:00Z'};
    server.t['tasks']!['T1'] = {'id': 'T1', 'list_id': 'L1', 'title': 'Старое', 'updated_at': '2026-11-28T11:00:00Z'};
    await syncAll();
    server.offline = true;
    core.update('tasks', 'T1', {'title': 'Моё офлайн'}); // 12:00
    // друг правит позже, в 12:30
    server.t['tasks']!['T1']!.addAll({'title': 'Друга', 'updated_at': '2026-11-28T12:30:00Z'});
    // пока офлайн, pull со свежими данными не затирает локальную правку? — затирает, т.к. серверная новее
    core.mergeRemote('tasks', server.snap('tasks'));
    expect(core.row('tasks', 'T1')!['title'], 'Друга');
    server.offline = false;
    await syncAll();
    expect(server.t['tasks']!['T1']!['title'], 'Друга');
    expect(core.row('tasks', 'T1')!['title'], 'Друга');
  });

  test('конфликт LWW: более поздняя офлайн-правка побеждает', () async {
    server.t['lists']!['L1'] = {'id': 'L1', 'name': 'X', 'updated_at': '2026-11-28T11:00:00Z'};
    server.t['tasks']!['T1'] = {'id': 'T1', 'list_id': 'L1', 'title': 'Старое', 'updated_at': '2026-11-28T11:00:00Z'};
    await syncAll();
    server.offline = true;
    server.t['tasks']!['T1']!.addAll({'title': 'Друга', 'updated_at': '2026-11-28T11:30:00Z'});
    core.update('tasks', 'T1', {'title': 'Моё офлайн'}); // 12:00 — позже
    core.mergeRemote('tasks', server.snap('tasks')); // локальная новее — остаётся
    expect(core.row('tasks', 'T1')!['title'], 'Моё офлайн');
    server.offline = false;
    await syncAll();
    expect(server.t['tasks']!['T1']!['title'], 'Моё офлайн');
    expect(core.row('tasks', 'T1')!['title'], 'Моё офлайн');
  });

  test('строку удалили на сервере — локальная правка не создаёт её снова', () async {
    server.t['lists']!['L1'] = {'id': 'L1', 'name': 'X', 'updated_at': '2026-11-28T11:00:00Z'};
    server.t['tasks']!['T1'] = {'id': 'T1', 'list_id': 'L1', 'title': 'A', 'updated_at': '2026-11-28T11:00:00Z'};
    await syncAll();
    server.offline = true;
    core.update('tasks', 'T1', {'title': 'B'});
    server.t['tasks']!.remove('T1');
    server.offline = false;
    await syncAll();
    expect(server.t['tasks'], isEmpty);
    expect(core.row('tasks', 'T1'), isNull);
    expect(core.pendingCount, 0);
  });

  test('постоянная ошибка (нет прав) выбрасывает операцию и не блокирует очередь', () async {
    server.t['lists']!['L1'] = {'id': 'L1', 'name': 'X', 'updated_at': '2026-11-28T11:00:00Z'};
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'A'});
    core.insert('tasks', {'id': 'T2', 'list_id': 'L1', 'title': 'B'});
    server.forbiddenIds = {'T1'};
    final r = await core.flush(server, classifyError);
    expect(r.dropped, 1);
    expect(r.sent, 1);
    expect(core.pendingCount, 0);
    expect(server.t['tasks']!.keys, ['T2']);
    for (final tb in syncTables) {
      core.mergeRemote(tb, server.snap(tb));
    }
    expect(core.row('tasks', 'T1'), isNull); // откатилось к серверу
  });

  test('чужие изменения приходят при pull, новые строки с сервера появляются', () async {
    server.t['lists']!['L1'] = {'id': 'L1', 'name': 'X', 'updated_at': '2026-11-28T11:00:00Z'};
    server.t['tasks']!['T9'] = {'id': 'T9', 'list_id': 'L1', 'title': 'От друга', 'updated_at': '2026-11-28T11:00:00Z'};
    await syncAll();
    expect(core.row('tasks', 'T9')!['title'], 'От друга');
  });

  test('очередь и данные переживают перезапуск приложения', () async {
    server.offline = true;
    core.insert('lists', {'id': 'L1', 'owner_id': 'u', 'name': 'X'});
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'A'});
    core.delete('tasks', 'T1');
    core.insert('tasks', {'id': 'T2', 'list_id': 'L1', 'title': 'B'});
    await Future<void>.delayed(Duration.zero);
    final core2 = SyncCore(db, clock: () => now);
    await core2.load();
    expect(core2.rows('tasks').map((r) => r['id']), ['T2']);
    expect(core2.pendingCount, core.pendingCount);
    server.offline = false;
    await core2.flush(server, classifyError);
    expect(server.t['tasks']!.keys, ['T2']);
    // новые операции продолжают нумерацию
    core2.insert('tasks', {'id': 'T3', 'list_id': 'L1', 'title': 'C'});
    expect(core2.outbox.single.seq, greaterThan(2));
  });

  test('сетевая ошибка в середине очереди: отправленное не повторяется', () async {
    core.insert('lists', {'id': 'L1', 'owner_id': 'u', 'name': 'X'});
    await core.flush(server, classifyError);
    core.insert('tasks', {'id': 'T1', 'list_id': 'L1', 'title': 'A'});
    core.insert('tasks', {'id': 'T2', 'list_id': 'L1', 'title': 'B'});
    var n = 0;
    final flaky = _Flaky(server, () => ++n == 2);
    final r = await core.flush(flaky, classifyError);
    expect(r.sent, 1);
    expect(r.stoppedOffline, true);
    expect(core.outbox.single.id, 'T2');
    await core.flush(server, classifyError);
    expect(server.t['tasks']!.keys.toSet(), {'T1', 'T2'});
  });

  test('классификация ошибок', () {
    expect(classifyError(const SocketException('x')), FailKind.network);
    expect(classifyError(const PostgrestException(message: 'jwt expired', code: 'PGRST303')), FailKind.network);
    expect(classifyError(const PostgrestException(message: 'rls', code: '42501')), FailKind.permanent);
    expect(classifyError(const PostgrestException(message: 'fk', code: '23503')), FailKind.permanent);
    expect(classifyError(const PostgrestException(message: 'bad gateway', code: '502')), FailKind.network);
  });
}

class _Flaky implements RemoteApi {
  _Flaky(this.inner, this.fail);
  final RemoteApi inner;
  final bool Function() fail;
  @override
  Future<void> insert(String table, Row row) async {
    if (fail()) throw const SocketException('offline');
    await inner.insert(table, row);
  }

  @override
  Future<void> update(String table, String id, Row patch) => inner.update(table, id, patch);
  @override
  Future<void> delete(String table, String id) => inner.delete(table, id);
}
