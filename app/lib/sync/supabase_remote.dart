import 'package:supabase_flutter/supabase_flutter.dart';
import 'sync_core.dart';

/// Отправка очереди в Supabase. Использует только сессию пользователя (RLS).
class SupabaseRemote implements RemoteApi {
  SupabaseRemote(this.sb);
  final SupabaseClient sb;

  /// Если на сервере ещё не выполнена миграция v1.2 (нет updated_at у шагов),
  /// повторяем без этого поля, чтобы изменения не терялись.
  Future<void> _retryWithoutUpdatedAt(Row data, Future<void> Function(Row d) f) async {
    try {
      await f(data);
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST204' && e.message.contains('updated_at') && data.containsKey('updated_at')) {
        await f(Row.from(data)..remove('updated_at'));
      } else {
        rethrow;
      }
    }
  }

  @override
  Future<void> insert(String table, Row row) =>
      _retryWithoutUpdatedAt(row, (d) => sb.from(table).upsert(d, onConflict: 'id', ignoreDuplicates: true));

  @override
  Future<void> update(String table, String id, Row patch) =>
      _retryWithoutUpdatedAt(patch, (d) => sb.from(table).update(d).eq('id', id));

  @override
  Future<void> delete(String table, String id) => sb.from(table).delete().eq('id', id);
}

final _sqlState = RegExp(r'^[0-9A-Z]{5}$');

/// Сетевая/временная ошибка (повторим позже) или постоянная (выбросим операцию).
FailKind classifyError(Object e) {
  if (e is PostgrestException) {
    final c = e.code ?? '';
    if (c.startsWith('PGRST3')) return FailKind.network; // JWT истёк — обновится, повторим
    if (c.startsWith('PGRST')) return FailKind.permanent;
    if (_sqlState.hasMatch(c)) {
      // 08 — соединение, 53 — нехватка ресурсов, 57 — отмена/выключение, 40 — сериализация
      if (c.startsWith('08') || c.startsWith('53') || c.startsWith('57') || c.startsWith('40')) {
        return FailKind.network;
      }
      return FailKind.permanent;
    }
    final http = int.tryParse(c);
    if (http != null && http < 500 && http != 401 && http != 408 && http != 429) return FailKind.permanent;
    return FailKind.network;
  }
  return FailKind.network; // SocketException, ClientException, Timeout, Auth retryable…
}
