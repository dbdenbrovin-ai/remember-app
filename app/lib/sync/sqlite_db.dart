import 'dart:async';
import 'dart:convert';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'sync_core.dart';

/// Локальная БД на устройстве (SQLite). Отдельный файл на каждого пользователя.
/// Все записи идут последовательно через одну очередь, чтобы порядок операций
/// в outbox на диске совпадал с порядком в памяти.
class SqliteLocalDb implements LocalDb {
  SqliteLocalDb._(this._db);
  final Database _db;
  Future<void> _chain = Future.value();

  static Future<SqliteLocalDb> open(String userId) async {
    final dir = await getDatabasesPath();
    final db = await openDatabase(
      p.join(dir, 'remember_$userId.db'),
      version: 1,
      onCreate: (db, v) async {
        await db.execute('create table rows (tbl text not null, id text not null, json text not null, primary key (tbl, id))');
        await db.execute('create table outbox (seq integer primary key, json text not null)');
        await db.execute('create table meta (k text primary key, v text not null)');
      },
    );
    return SqliteLocalDb._(db);
  }

  Future<void> _run(Future<void> Function() f) {
    final next = _chain.then((_) => f()).catchError((Object e) {
      // ignore: avoid_print
      print('local db error: $e');
    });
    _chain = next;
    return next;
  }

  Future<void> close() async {
    await _chain;
    await _db.close();
  }

  @override
  Future<LocalSnapshot> load() async {
    await _chain;
    final s = LocalSnapshot();
    for (final r in await _db.query('rows')) {
      (s.rows[r['tbl'] as String] ??= []).add(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map));
    }
    for (final r in await _db.query('outbox', orderBy: 'seq')) {
      s.outbox.add(Mutation.fromJson(Map<String, dynamic>.from(jsonDecode(r['json'] as String) as Map)));
    }
    for (final r in await _db.query('meta')) {
      s.meta[r['k'] as String] = r['v'] as String;
    }
    return s;
  }

  @override
  Future<void> putRows(String table, List<Row> rows) {
    final enc = rows.map((r) => [r['id'] as String, jsonEncode(r)]).toList();
    return _run(() => _db.transaction((tx) async {
          final b = tx.batch();
          for (final e in enc) {
            b.insert('rows', {'tbl': table, 'id': e[0], 'json': e[1]}, conflictAlgorithm: ConflictAlgorithm.replace);
          }
          await b.commit(noResult: true);
        }));
  }

  @override
  Future<void> deleteRows(String table, List<String> ids) => _run(() => _db.transaction((tx) async {
        final b = tx.batch();
        for (final id in ids) {
          b.delete('rows', where: 'tbl = ? and id = ?', whereArgs: [table, id]);
        }
        await b.commit(noResult: true);
      }));

  @override
  Future<void> putMutation(Mutation m) {
    final enc = m.encode();
    return _run(() async {
      await _db.insert('outbox', {'seq': m.seq, 'json': enc}, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  @override
  Future<void> deleteMutations(List<int> seqs) => _run(() async {
        if (seqs.isEmpty) return;
        await _db.delete('outbox', where: 'seq in (${List.filled(seqs.length, '?').join(',')})', whereArgs: seqs);
      });

  @override
  Future<void> setMeta(String key, String? value) => _run(() async {
        if (value == null) {
          await _db.delete('meta', where: 'k = ?', whereArgs: [key]);
        } else {
          await _db.insert('meta', {'k': key, 'v': value}, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      });
}
