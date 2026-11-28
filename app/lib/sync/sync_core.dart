/// Офлайн-ядро синхронизации Remember!
///
/// Локальная БД — источник правды. Каждое изменение сразу применяется локально
/// и кладётся в очередь (outbox). Когда появляется интернет, очередь
/// отправляется на сервер строго по порядку, затем подтягиваются изменения
/// с сервера. Конфликты решаются по правилу «последняя запись побеждает»
/// (last-write-wins) по полю updated_at.
///
/// Файл не зависит от Flutter/Supabase — его логика покрыта unit-тестами.
library;

import 'dart:convert';

typedef Row = Map<String, dynamic>;

/// Таблицы, которые работают офлайн.
const syncTables = ['lists', 'tasks', 'task_steps'];

/// Дочерние связи для каскадного удаления (как ON DELETE CASCADE на сервере).
const _children = {
  'lists': [('tasks', 'list_id'), ('task_steps', 'list_id')],
  'tasks': [('task_steps', 'task_id')],
};

class Mutation {
  Mutation({required this.seq, required this.table, required this.op, required this.id, required this.data, required this.ts});
  final int seq;
  final String table;
  final String op; // insert | update | delete
  final String id;
  Row data;
  final DateTime ts;

  Map<String, dynamic> toJson() =>
      {'seq': seq, 'table': table, 'op': op, 'id': id, 'data': data, 'ts': ts.toUtc().toIso8601String()};
  factory Mutation.fromJson(Map<String, dynamic> j) => Mutation(
      seq: j['seq'] as int,
      table: j['table'] as String,
      op: j['op'] as String,
      id: j['id'] as String,
      data: Map<String, dynamic>.from(j['data'] as Map),
      ts: DateTime.parse(j['ts'] as String));
  String encode() => jsonEncode(toJson());
}

class LocalSnapshot {
  LocalSnapshot({Map<String, List<Row>>? rows, List<Mutation>? outbox, Map<String, String>? meta})
      : rows = rows ?? {},
        outbox = outbox ?? [],
        meta = meta ?? {};
  final Map<String, List<Row>> rows;
  final List<Mutation> outbox;
  final Map<String, String> meta;
}

/// Хранилище на устройстве (реализация — sqflite, в тестах — память).
abstract class LocalDb {
  Future<LocalSnapshot> load();
  Future<void> putRows(String table, List<Row> rows);
  Future<void> deleteRows(String table, List<String> ids);
  Future<void> putMutation(Mutation m);
  Future<void> deleteMutations(List<int> seqs);
  Future<void> setMeta(String key, String? value);
}

class MemoryLocalDb implements LocalDb {
  final Map<String, Map<String, Row>> rows = {};
  final Map<int, Mutation> outbox = {};
  final Map<String, String> meta = {};
  @override
  Future<LocalSnapshot> load() async => LocalSnapshot(
      rows: {for (final e in rows.entries) e.key: e.value.values.map((r) => Row.from(r)).toList()},
      outbox: (outbox.values.map((m) => Mutation.fromJson(jsonDecode(m.encode()))).toList()..sort((a, b) => a.seq.compareTo(b.seq))),
      meta: Map.of(meta));
  @override
  Future<void> putRows(String table, List<Row> r) async {
    final t = rows[table] ??= {};
    for (final x in r) {
      t[x['id'] as String] = Row.from(x);
    }
  }

  @override
  Future<void> deleteRows(String table, List<String> ids) async {
    for (final id in ids) {
      rows[table]?.remove(id);
    }
  }
  @override
  Future<void> putMutation(Mutation m) async => outbox[m.seq] = Mutation.fromJson(jsonDecode(m.encode()));
  @override
  Future<void> deleteMutations(List<int> seqs) async => seqs.forEach(outbox.remove);
  @override
  Future<void> setMeta(String key, String? value) async => value == null ? meta.remove(key) : meta[key] = value;
}

/// Сервер (реализация — Supabase).
abstract class RemoteApi {
  /// Вставка, повтор не должен ломаться (ON CONFLICT DO NOTHING).
  Future<void> insert(String table, Row row);
  Future<void> update(String table, String id, Row patch);
  Future<void> delete(String table, String id);
}

enum FailKind { network, permanent }

class FlushResult {
  int sent = 0;
  int dropped = 0;
  bool stoppedOffline = false;
  final List<String> errors = [];
  @override
  String toString() => 'FlushResult(sent: $sent, dropped: $dropped, offline: $stoppedOffline, errors: $errors)';
}

DateTime? parseTs(dynamic v) => v == null ? null : DateTime.tryParse(v.toString())?.toUtc();

class SyncCore {
  SyncCore(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final LocalDb db;

  /// Часы, скорректированные по времени сервера.
  DateTime Function() clock;

  final Map<String, Map<String, Row>> data = {for (final t in syncTables) t: <String, Row>{}};
  final List<Mutation> outbox = [];
  final Map<String, String> meta = {};
  int _seq = 0;
  int? _inFlight;
  bool _flushing = false;
  bool get flushing => _flushing;

  Future<void> load() async {
    final s = await db.load();
    for (final t in syncTables) {
      data[t] = {for (final r in s.rows[t] ?? const <Row>[]) r['id'] as String: r};
    }
    outbox
      ..clear()
      ..addAll(s.outbox);
    meta
      ..clear()
      ..addAll(s.meta);
    _seq = outbox.isEmpty ? 0 : outbox.map((m) => m.seq).reduce((a, b) => a > b ? a : b);
  }

  String _now() => clock().toUtc().toIso8601String();

  Iterable<Row> rows(String table) => data[table]!.values;
  Row? row(String table, String id) => data[table]![id];
  int get pendingCount => outbox.length;

  bool hasPending(String table, String id) => outbox.any((m) => m.table == table && m.id == id);
  bool _hasPendingInsert(String table, String id) =>
      outbox.any((m) => m.table == table && m.id == id && m.op == 'insert');

  Future<void> setMeta(String k, String? v) {
    if (v == null) {
      meta.remove(k);
    } else {
      meta[k] = v;
    }
    return db.setMeta(k, v);
  }

  Mutation _enqueue(String table, String op, String id, Row data) {
    final m = Mutation(seq: ++_seq, table: table, op: op, id: id, data: data, ts: clock());
    outbox.add(m);
    db.putMutation(m);
    return m;
  }

  // ------------------------------------------------------------ local writes
  Row insert(String table, Row row) {
    final r = Row.from(row);
    final ts = _now();
    r['updated_at'] ??= ts;
    r['created_at'] ??= ts;
    final id = r['id'] as String;
    data[table]![id] = r;
    db.putRows(table, [r]);
    _enqueue(table, 'insert', id, Row.from(r));
    return r;
  }

  void update(String table, String id, Row patch) {
    final p = Row.from(patch)..['updated_at'] = _now();
    final local = data[table]![id];
    if (local != null) {
      local.addAll(p);
      db.putRows(table, [local]);
    }
    // Сжатие очереди: если последняя операция — по этой же строке и ещё не
    // отправляется, сливаем изменения в неё (порядок с другими строками не меняется).
    final last = outbox.isEmpty ? null : outbox.last;
    if (last != null && last.table == table && last.id == id && last.seq != _inFlight &&
        (last.op == 'insert' || last.op == 'update')) {
      last.data.addAll(p);
      db.putMutation(last);
      return;
    }
    _enqueue(table, 'update', id, p);
  }

  void delete(String table, String id) {
    final neverSent = _hasPendingInsert(table, id) &&
        !outbox.any((m) => m.table == table && m.id == id && m.op == 'insert' && m.seq == _inFlight);
    _removeLocal(table, id);
    // убираем ожидающие операции по этой строке и её детям
    _dropMutationsFor(table, id);
    if (!neverSent) _enqueue(table, 'delete', id, {});
  }

  void _dropMutationsFor(String table, String id) {
    final ids = <(String, String)>{(table, id)};
    // дети, которые были созданы/изменены офлайн
    void collect(String t, String i) {
      for (final (ct, col) in _children[t] ?? const <(String, String)>[]) {
        for (final m in outbox.where((m) => m.table == ct && m.data[col] == i).toList()) {
          if (ids.add((ct, m.id))) collect(ct, m.id);
        }
      }
    }

    collect(table, id);
    final drop = outbox
        .where((m) => m.seq != _inFlight && ids.contains((m.table, m.id)) && m.op != 'delete')
        .map((m) => m.seq)
        .toList();
    if (drop.isEmpty) return;
    outbox.removeWhere((m) => drop.contains(m.seq));
    db.deleteMutations(drop);
  }

  void _removeLocal(String table, String id) {
    data[table]!.remove(id);
    db.deleteRows(table, [id]);
    for (final (ct, col) in _children[table] ?? const <(String, String)>[]) {
      final kids = data[ct]!.values.where((r) => r[col] == id).map((r) => r['id'] as String).toList();
      for (final k in kids) {
        _removeLocal(ct, k);
      }
    }
  }

  // ------------------------------------------------------------ push
  /// Отправляет очередь по порядку. При сетевой ошибке останавливается и
  /// оставляет операции на потом. Ошибки «навсегда» (нет прав, строка удалена,
  /// нарушено ограничение) — операция выбрасывается, строка будет исправлена
  /// при следующей загрузке с сервера.
  Future<FlushResult> flush(RemoteApi remote, FailKind Function(Object e) classify) async {
    final res = FlushResult();
    if (_flushing) return res;
    _flushing = true;
    try {
      while (outbox.isNotEmpty) {
        final m = outbox.first;
        _inFlight = m.seq;
        final payload = Row.from(m.data);
        try {
          switch (m.op) {
            case 'insert':
              await remote.insert(m.table, payload);
            case 'update':
              await remote.update(m.table, m.id, payload);
            case 'delete':
              await remote.delete(m.table, m.id);
          }
          res.sent++;
        } catch (e) {
          if (classify(e) == FailKind.network) {
            res.stoppedOffline = true;
            break;
          }
          res.dropped++;
          res.errors.add(e.toString());
        }
        _inFlight = null;
        // за время отправки строку могли ещё раз изменить — если в
        // мутацию что-то слили, отправим её ещё раз; иначе удаляем.
        final cur = outbox.where((x) => x.seq == m.seq).firstOrNull;
        if (cur != null && _sameMap(cur.data, payload)) {
          outbox.remove(cur);
          await db.deleteMutations([m.seq]);
        } else if (cur != null && cur.op == 'insert') {
          // вставка прошла, остаток превращаем в update
          outbox[outbox.indexOf(cur)] =
              Mutation(seq: cur.seq, table: cur.table, op: 'update', id: cur.id, data: cur.data, ts: cur.ts);
          await db.putMutation(outbox.firstWhere((x) => x.seq == cur.seq));
        }
      }
    } finally {
      _inFlight = null;
      _flushing = false;
    }
    return res;
  }

  static bool _sameMap(Row a, Row b) => jsonEncode(a) == jsonEncode(b);

  // ------------------------------------------------------------ pull
  /// Сливает полный снимок таблицы с сервера с локальными данными (LWW).
  /// Возвращает true, если что-то изменилось.
  bool mergeRemote(String table, List<Row> remote) {
    final local = data[table]!;
    final pendingDelete = <String>{};
    final pendingInsert = <String>{};
    final pendingAny = <String>{};
    for (final m in outbox.where((m) => m.table == table)) {
      pendingAny.add(m.id);
      if (m.op == 'delete') pendingDelete.add(m.id);
      if (m.op == 'insert') pendingInsert.add(m.id);
    }
    final seen = <String>{};
    final put = <Row>[];
    for (final r in remote) {
      final id = r['id'] as String;
      seen.add(id);
      if (pendingDelete.contains(id)) continue; // удалено офлайн — не воскрешаем
      final l = local[id];
      if (l != null && pendingAny.contains(id)) {
        final lt = parseTs(l['updated_at']);
        final rt = parseTs(r['updated_at']);
        if (lt != null && (rt == null || lt.isAfter(rt))) continue; // локальная правка новее
      }
      if (l != null && _sameMap(l, r)) continue;
      local[id] = Row.from(r);
      put.add(local[id]!);
    }
    final gone = <String>[];
    for (final id in local.keys.toList()) {
      if (seen.contains(id) || pendingInsert.contains(id)) continue;
      // на сервере строки больше нет — удалили другие участники
      gone.add(id);
    }
    for (final id in gone) {
      _dropMutationsFor(table, id);
      local.remove(id);
    }
    if (put.isNotEmpty) db.putRows(table, put);
    if (gone.isNotEmpty) db.deleteRows(table, gone);
    return put.isNotEmpty || gone.isNotEmpty;
  }
}
