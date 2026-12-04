import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'models.dart';
import 'notifications.dart';
import 'sync/connection.dart';
import 'sync/sqlite_db.dart';
import 'sync/supabase_remote.dart';
import 'sync/sync_core.dart';

/// Состояние приложения. Офлайн-first: списки, задачи и шаги живут в локальной
/// SQLite-базе (SyncCore), изменения копятся в очереди и уходят на сервер,
/// когда появляется интернет. Друзья/участники/профиль кэшируются для просмотра.
class AppStore extends ChangeNotifier {
  AppStore({this.demo = false});
  final bool demo;

  SupabaseClient get sb => Supabase.instance.client;

  String? _demoUid;
  String? get uid => demo ? _demoUid : sb.auth.currentUser?.id;
  String get email => demo ? _demoEmail : (sb.auth.currentUser?.email ?? '');
  String _demoEmail = '';

  Profile? me;
  String? friendCode;
  List<TodoList> lists = [];
  Map<String, List<Member>> members = {};
  List<Task> tasks = [];
  List<TaskStep> steps = [];
  List<Profile> friends = [];
  List<FriendRequest> incoming = [];
  List<FriendRequest> outgoing = [];
  List<Map<String, dynamic>> activityNotifications = [];
  int get unreadActivityCount => activityNotifications.where((n) => n['read_at'] == null).length;
  bool loaded = false;

  /// Есть ли связь с сервером (не просто Wi‑Fi/мобильная сеть, а реальный ответ Supabase).
  NetState net = NetState.online;
  bool get online => net == NetState.online;

  /// Интернет есть, но сервер не отвечает
  bool get serverDown => net == NetState.serverDown;
  bool syncing = false;

  /// Только для демо/скриншотов: показать офлайн-режим
  bool forceOffline = false;
  bool forceServerDown = false;
  DateTime? lastSyncedAt;

  final _messages = StreamController<String>.broadcast();
  Stream<String> get messages => _messages.stream;

  SyncCore? _core;
  SqliteLocalDb? _db;
  String? _coreUid;
  Map<String, dynamic> _social = {};
  Duration _clockOffset = Duration.zero;

  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _probeTimer;
  final _backoff = Backoff();
  bool _deviceNet = true;
  Future<void>? _checking;
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  AppLifecycleListener? _life;
  bool _syncing = false;
  bool _again = false;

  /// Сколько изменений ещё не отправлено на сервер
  int get pendingCount => demo ? _demoPending.length : (_core?.pendingCount ?? 0);
  final Set<String> _demoPending = {};
  bool listPending(String id) => demo ? _demoPending.contains(id) : (_core?.hasPending('lists', id) ?? false);
  bool taskPending(String id) =>
      (demo && _demoPending.contains(id)) ||
      _core != null &&
      (_core!.hasPending('tasks', id) ||
          _core!.outbox.any((m) => m.table == 'task_steps' && (m.data['task_id'] == id ||
              steps.any((s) => s.id == m.id && s.taskId == id))));

  // ---------------------------------------------------------------- life
  Future<void> start() async {
    if (demo) return;
    final id = uid;
    if (id == null) return;
    if (_coreUid != id) {
      await _closeLocal();
      final db = await SqliteLocalDb.open(id);
      final core = SyncCore(db, clock: () => DateTime.now().add(_clockOffset));
      await core.load();
      _db = db;
      _core = core;
      _coreUid = id;
      final raw = core.meta['social'];
      _social = raw == null ? {} : Map<String, dynamic>.from(jsonDecode(raw) as Map);
      loaded = raw != null || core.rows('lists').isNotEmpty;
      _rebuild();
    }
    _connSub ??= Connectivity().onConnectivityChanged.listen((r) {
      _deviceNet = !(r.isEmpty || r.every((x) => x == ConnectivityResult.none));
      if (!_deviceNet) {
        _setNet(NetState.noInternet);
      } else {
        _backoff.reset();
        _checkOnline();
      }
    });
    _life ??= AppLifecycleListener(onResume: _checkOnline);
    await _checkOnline();
  }

  Future<void> stop() async {
    _debounce?.cancel();
    _probeTimer?.cancel();
    _probeTimer = null;
    await _connSub?.cancel();
    _connSub = null;
    _life?.dispose();
    _life = null;
    if (_channel != null) {
      try {
        await sb.removeChannel(_channel!);
      } catch (_) {}
    }
    _channel = null;
    await _closeLocal();
    me = null;
    lists = [];
    members = {};
    tasks = [];
    steps = [];
    friends = [];
    incoming = [];
    outgoing = [];
    activityNotifications = [];
    loaded = false;
    net = NetState.online;
    _backoff.reset();
    notifyListeners();
  }

  Future<void> _closeLocal() async {
    final db = _db;
    _db = null;
    _core = null;
    _coreUid = null;
    _social = {};
    if (db != null) await db.close();
  }

  // ---------------------------------------------------------------- connectivity
  Future<ServerProbe> _probe() async {
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await c.getUrl(Uri.parse('${AppConfig.supabaseUrl}/auth/v1/health')).timeout(const Duration(seconds: 7));
      req.headers.set('apikey', AppConfig.supabaseKey);
      final resp = await req.close().timeout(const Duration(seconds: 8));
      await resp.drain<void>();
      final date = resp.headers.value('date');
      if (date != null && resp.statusCode < 500) {
        final off = HttpDate.parse(date).difference(DateTime.now());
        // точность заголовка Date — 1 секунда; мелкий шум не учитываем
        _clockOffset = off.inSeconds.abs() >= 3 ? off : Duration.zero;
      }
      return probeFromStatus(resp.statusCode);
    } on TimeoutException {
      return ServerProbe.timeout;
    } catch (_) {
      return ServerProbe.error;
    } finally {
      c.close(force: true);
    }
  }

  /// Открывается ли вообще интернет (не наш сервер): generate_204 / Cloudflare.
  Future<bool> _internetReachable() async {
    Future<bool> hit(String url, int expect) async {
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 5);
      try {
        final req = await c.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 6));
        final resp = await req.close().timeout(const Duration(seconds: 6));
        await resp.drain<void>();
        return resp.statusCode == expect;
      } catch (_) {
        return false;
      } finally {
        c.close(force: true);
      }
    }

    final r = await Future.wait([
      hit('https://www.google.com/generate_204', 204),
      hit('https://cp.cloudflare.com/generate_204', 204),
    ]);
    return r.any((x) => x);
  }

  /// Проверить связь (без параллельных проверок).
  Future<void> _checkOnline() {
    if (demo || uid == null) return Future.value();
    return _checking ??= _doCheck().whenComplete(() => _checking = null);
  }

  Future<void> _doCheck() async {
    final sp = await _probe();
    final state = classifyConnection(
      server: sp,
      deviceHasNetwork: _deviceNet,
      internetReachable: sp == ServerProbe.ok ? true : (_deviceNet && await _internetReachable()),
    );
    if (state != NetState.online) {
      _setNet(state);
      if (!loaded) {
        loaded = true;
        notifyListeners();
      }
      return;
    }
    final was = online;
    _setNet(NetState.online);
    if (_channel == null || !was) _subscribe();
    await sync();
  }

  /// Связь пропала во время запроса — выясняем, что именно (интернет или сервер).
  void _connectionLost() {
    if (online) {
      // пока проверка не закончилась — сразу переходим в офлайн, причину уточнит _checkOnline
      _setNet(_deviceNet ? NetState.serverDown : NetState.noInternet, check: false);
    }
    _checkOnline();
  }

  void _setNet(NetState v, {bool check = true}) {
    _probeTimer?.cancel();
    _probeTimer = null;
    if (v == NetState.online) {
      _backoff.reset();
    } else if (check) {
      // повтор: при «сервер не отвечает» — 5, 10, 20, 40, 60 с…; без интернета — 15 с
      _probeTimer = Timer(_backoff.next(v), () => _checkOnline());
    }
    if (net == v) return;
    net = v;
    notifyListeners();
  }

  void _subscribe() {
    final old = _channel;
    if (old != null) {
      sb.removeChannel(old).catchError((_) => 'error');
    }
    final ch = sb.channel('remember-sync-${uid ?? ''}-${DateTime.now().millisecondsSinceEpoch}');
    for (final t in ['tasks', 'task_steps', 'lists', 'list_members', 'friend_requests', 'friendships', 'profiles']) {
      ch.onPostgresChanges(event: PostgresChangeEvent.all, schema: 'public', table: t, callback: (_) => _schedule());
    }
    ch.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'notifications',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'recipient_id',
        value: uid!,
      ),
      callback: (_) => _loadActivityNotifications(notifyNew: true),
    );
    ch.subscribe((status, err) {
      if (status == RealtimeSubscribeStatus.subscribed) { _schedule(); _loadActivityNotifications(); }
      if (status == RealtimeSubscribeStatus.channelError || status == RealtimeSubscribeStatus.timedOut) {
        // связь пропала — проверим и при возвращении переподпишемся
        _checkOnline();
      }
    });
    _channel = ch;
  }


  Future<void> _loadActivityNotifications({bool notifyNew = false}) async {
    final id = uid;
    if (demo || id == null || !online) return;
    try {
      final rows = await sb.from('notifications')
          .select('id,type,title,body,data,created_at,read_at')
          .eq('recipient_id', id)
          .order('created_at', ascending: false)
          .limit(100);
      final next = rows.map((e) => Map<String, dynamic>.from(e)).toList();
      final oldIds = activityNotifications.map((e) => e['id'].toString()).toSet();
      activityNotifications = next;
      if (notifyNew) {
        final fresh = next.where((e) => !oldIds.contains(e['id'].toString())).toList();
        if (fresh.isNotEmpty) {
          final item = fresh.first;
          await Reminders.instance.showActivityNotification(
            id: item['id'].toString(),
            title: item['title']?.toString() ?? 'Новое уведомление',
            body: item['body']?.toString() ?? '',
            badge: unreadActivityCount,
          );
        }
      }
      notifyListeners();
    } catch (e) {
      debugPrint('load notifications: $e');
    }
  }

  Future<void> markActivityNotificationRead(String id) async {
    if (demo || uid == null || !online) return;
    try {
      await sb.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', id).eq('recipient_id', uid!);
      activityNotifications = activityNotifications.map((n) {
        if (n['id'].toString() != id) return n;
        return {...n, 'read_at': DateTime.now().toUtc().toIso8601String()};
      }).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('mark notification read: $e');
    }
  }

  Future<void> markAllActivityNotificationsRead() async {
    if (demo || uid == null || !online) return;
    try {
      await sb.from('notifications').update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('recipient_id', uid!).isFilter('read_at', null);
      activityNotifications = activityNotifications.map((n) => {...n, 'read_at': n['read_at'] ?? DateTime.now().toUtc().toIso8601String()}).toList();
      notifyListeners();
    } catch (e) {
      debugPrint('mark all notifications read: $e');
    }
  }

  void _schedule([Duration d = const Duration(milliseconds: 250)]) {
    _debounce?.cancel();
    _debounce = Timer(d, sync);
  }

  /// После локального изменения: если есть связь — скоро отправим.
  void _changed() {
    _rebuild();
    notifyListeners();
    _syncReminders();
    if (online) _schedule(const Duration(milliseconds: 400));
  }

  /// Совместимость со старым кодом экранов (pull-to-refresh и т.п.)
  Future<void> refresh() => online ? sync() : _checkOnline();

  /// Отправить очередь → загрузить свежие данные с сервера.
  Future<void> sync() async {
    final core = _core;
    if (demo || uid == null || core == null) return;
    if (_syncing) {
      _again = true;
      return;
    }
    _syncing = true;
    syncing = true;
    notifyListeners();
    try {
      final r = await core.flush(SupabaseRemote(sb), classifyError);
      for (final e in r.errors) {
        _messages.add('Не удалось сохранить изменение на сервере: ${humanError(e)}');
      }
      if (r.stoppedOffline) {
        _connectionLost();
        return;
      }
      await _pull(core);
      if (!identical(core, _core)) return;
      lastSyncedAt = DateTime.now();
      _setNet(NetState.online);
    } catch (e) {
      debugPrint('sync error: $e');
      if (classifyError(e) == FailKind.network) {
        _connectionLost();
      } else {
        _messages.add(humanError(e.toString()));
      }
    } finally {
      _syncing = false;
      syncing = false;
      if (!loaded) loaded = true;
      notifyListeners();
      if (_again) {
        _again = false;
        _schedule();
      }
    }
  }

  static List<Row> _rows(dynamic v) => (v as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  Future<void> _pull(SyncCore core) async {
    final id = uid!;
    final res = await Future.wait([
      sb.from('profiles').select().eq('id', id).maybeSingle(),
      sb.from('lists').select().order('position'),
      sb.from('list_members').select('list_id,user_id,role,added_at,profile:profiles(*)'),
      sb.from('tasks').select().order('position'),
      sb.from('task_steps').select().order('position'),
      sb.from('friendships').select('friend_id,profile:profiles!friendships_friend_id_fkey(*)').eq('user_id', id),
      sb.from('friend_requests')
          .select('*,from:profiles!friend_requests_from_id_fkey(*),to:profiles!friend_requests_to_id_fkey(*)')
          .eq('status', 'pending')
          .order('created_at', ascending: false),
      sb.from('friend_invite_codes').select('code').eq('user_id', id).maybeSingle(),
    ]);
    if (!identical(core, _core)) return; // пользователь вышел во время загрузки
    core.mergeRemote('lists', _rows(res[1]));
    core.mergeRemote('tasks', _rows(res[3]));
    core.mergeRemote('task_steps', _rows(res[4]));
    _social = {
      'me': res[0],
      'members': res[2],
      'friends': res[5],
      'requests': res[6],
      'friend_code': (res[7] as Map?)?['code'],
    };
    await core.setMeta('social', jsonEncode(_social));
    loaded = true;
    if (core.meta['default_list'] == null) {
      await core.setMeta('default_list', '1');
      if (core.rows('lists').where((l) => l['owner_id'] == id).isEmpty) {
        await createList(name: 'Задачи', emoji: '✅', color: '#5B6CF0', silent: true);
      }
    }
    _rebuild();
    notifyListeners();
    _syncReminders();
  }

  /// Пересобрать модели из локальной БД и кэша.
  void _rebuild() {
    final core = _core;
    if (core == null) return;
    lists = core.rows('lists').map(TodoList.fromJson).toList()..sort((a, b) => a.position.compareTo(b.position));
    tasks = core.rows('tasks').map(Task.fromJson).toList()..sort((a, b) => a.position.compareTo(b.position));
    steps = core.rows('task_steps').map(TaskStep.fromJson).toList()..sort((a, b) => a.position.compareTo(b.position));
    final m = _social['me'];
    me = m == null ? me : Profile.fromJson(Map<String, dynamic>.from(m as Map));
    friendCode = _social['friend_code'] as String?;
    final mem = <String, List<Member>>{};
    for (final e in (_social['members'] as List?) ?? const []) {
      final x = Member.fromJson(Map<String, dynamic>.from(e as Map));
      (mem[x.listId] ??= []).add(x);
    }
    for (final l in mem.values) {
      l.sort((a, b) => a.role == 'owner' ? -1 : (b.role == 'owner' ? 1 : a.addedAt.compareTo(b.addedAt)));
    }
    members = mem;
    friends = ((_social['friends'] as List?) ?? const [])
        .map((e) => Profile.fromJson(Map<String, dynamic>.from((e as Map)['profile'] as Map)))
        .toList()
      ..sort((a, b) => a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase()));
    final reqs = ((_social['requests'] as List?) ?? const [])
        .map((e) => FriendRequest.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    final id = uid;
    incoming = reqs.where((r) => r.to.id == id).toList();
    outgoing = reqs.where((r) => r.from.id == id).toList();
  }

  /// Для действий, которым нужен сервер (друзья, приглашения, профиль).
  bool _needOnline(String action) {
    if (demo || online) return true;
    _messages.add(offlineMsg(action));
    return false;
  }

  static String offlineText(String action) => 'Нет интернета — $action можно, когда он появится 🌐';
  static String serverDownText(String action) =>
      'Нет подключения к серверу — $action можно, когда он снова заработает. Изменения в списках сохраняются ⚠️';

  /// Текст для действий, которым нужен сервер, с учётом причины
  String offlineMsg(String action) => (demo ? forceServerDown : serverDown) ? serverDownText(action) : offlineText(action);

  static String humanError(String m) {
    if (m.contains('user_not_found')) return 'Пользователь с таким ником не найден';
    if (m.contains('friend_code_not_found')) return 'Пользователь с таким кодом не найден';
    if (m.contains('friend_code_rate_limited')) return 'Слишком много попыток — попробуйте позже';
    if (m.contains('invalid_friend_code')) return 'Код друга должен состоять из пяти цифр';
    if (m.contains('cannot_add_self')) return 'Нельзя добавить себя в друзья 🙂';
    if (m.contains('not_friends')) return 'Пригласить можно только друга';
    if (m.contains('forbidden') || m.contains('row-level security')) return 'Недостаточно прав';
    if (m.contains('owner_cannot_leave')) return 'Владелец не может выйти из своего списка — удалите его';
    if (m.contains('assignee_not_member')) return 'Назначить можно только участника списка';
    if (m.contains('duplicate key') && m.contains('nickname')) return 'Этот ник уже занят';
    if (m.contains('nickname_check')) return 'Ник: 3–24 символа, латиница, цифры, _ и .';
    if (m.contains('foreign key')) return 'Список или задачу уже удалили';
    if (m.contains('SocketException') || m.contains('Failed host lookup') || m.contains('ClientException')) {
      return 'Нет интернета';
    }
    return 'Ошибка: $m';
  }

  // ---------------------------------------------------------------- helpers
  TodoList? listById(String id) => lists.where((l) => l.id == id).firstOrNull;
  Task? taskById(String id) => tasks.where((t) => t.id == id).firstOrNull;
  List<Member> membersOf(String listId) {
    final m = members[listId];
    if (m != null && m.isNotEmpty) return m;
    // список создан офлайн и ещё не синхронизирован — владелец я
    final l = listById(listId);
    if (l != null && me != null && l.ownerId == me!.id) {
      return [Member(listId: listId, role: 'owner', addedAt: l.createdAt, profile: me!)];
    }
    return const [];
  }
  Profile? profileById(String? id) {
    if (id == null) return null;
    if (me?.id == id) return me;
    for (final l in members.values) {
      for (final m in l) {
        if (m.profile.id == id) return m.profile;
      }
    }
    return friends.where((f) => f.id == id).firstOrNull;
  }

  List<TodoList> get personalLists => lists.where((l) => !isShared(l)).toList();
  List<TodoList> get sharedLists => lists.where(isShared).toList();
  bool isShared(TodoList l) => l.isShared || membersOf(l.id).length > 1;

  List<Task> tasksOf(String listId) => tasks.where((t) => t.listId == listId).toList();
  int openCount(String listId) => tasks.where((t) => t.listId == listId && !t.done).length;
  List<TaskStep> stepsOf(String taskId) => steps.where((s) => s.taskId == taskId).toList()
    ..sort((a, b) => a.position.compareTo(b.position));

  List<Task> smart(SmartList s) {
    switch (s) {
      case SmartList.myDay:
        return tasks.where((t) => t.inMyDay).toList();
      case SmartList.important:
        return tasks.where((t) => t.important && !t.done).toList();
      case SmartList.planned:
        return tasks.where((t) => t.dueDate != null && !t.done).toList()
          ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
      case SmartList.all:
        return tasks.where((t) => !t.done).toList();
      case SmartList.completed:
        return tasks.where((t) => t.done).toList()
          ..sort((a, b) => (b.doneAt ?? b.updatedAt).compareTo(a.doneAt ?? a.updatedAt));
      case SmartList.assigned:
        return tasks.where((t) => t.assignedTo == uid && !t.done).toList();
    }
  }

  int smartCount(SmartList s) => s == SmartList.completed
      ? smart(s).length
      : smart(s).where((t) => !t.done).length;


  // ---------------------------------------------------------------- lists
  Future<TodoList?> createList({required String name, String? emoji, String color = '#5B6CF0',
      bool shared = false, List<String> invite = const [], bool silent = false}) async {
    final l = TodoList(id: newId(), ownerId: uid!, name: name, emoji: emoji, color: color,
        isShared: shared || invite.isNotEmpty);
    if (demo) {
      lists.add(l);
      notifyListeners();
      return l;
    }
    _core!.insert('lists', l.toInsert());
    _changed();
    if (invite.isNotEmpty) {
      if (!online) {
        _messages.add('Список создан. Пригласить друзей можно, когда появится интернет 🌐');
      } else {
        await sync();
        for (final f in invite) {
          try {
            await sb.rpc('add_list_member', params: {'p_list': l.id, 'p_user': f});
          } catch (e) {
            _messages.add(classifyError(e) == FailKind.network
                ? 'Список создан. Пригласить друзей можно, когда появится интернет 🌐'
                : humanError(e.toString()));
            break;
          }
        }
        _schedule();
      }
    }
    return l;
  }

  Future<void> updateList(TodoList l, {String? name, String? emoji, String? color, String? theme, bool? shared}) async {
    if (name != null) l.name = name;
    if (emoji != null) l.emoji = emoji;
    if (color != null) l.color = color;
    if (theme != null) l.theme = theme;
    if (shared != null) l.isShared = shared;
    if (demo) return notifyListeners();
    _core!.update('lists', l.id, {
      'name': l.name, 'emoji': l.emoji, 'color': l.color, 'theme': l.theme, 'is_shared': l.isShared,
    });
    _changed();
  }

  Future<void> deleteList(TodoList l) async {
    if (demo) {
      lists.remove(l);
      tasks.removeWhere((t) => t.listId == l.id);
      return notifyListeners();
    }
    _core!.delete('lists', l.id);
    _changed();
  }

  Future<void> leaveList(TodoList l) async {
    if (!_needOnline('выйти из списка')) return;
    if (demo) {
      lists.remove(l);
      return notifyListeners();
    }
    try {
      await sb.rpc('remove_list_member', params: {'p_list': l.id, 'p_user': uid});
      await sync();
    } catch (e) {
      _messages.add(humanError(e.toString()));
    }
  }

  Future<void> addMember(TodoList l, Profile p) async {
    if (!_needOnline('пригласить в список')) return;
    final list = members[l.id] ??= [];
    if (list.every((m) => m.profile.id != p.id)) {
      list.add(Member(listId: l.id, role: 'member', addedAt: DateTime.now(), profile: p));
    }
    l.isShared = true;
    notifyListeners();
    if (demo) return;
    try {
      if (_core!.hasPending('lists', l.id)) await sync(); // список должен уже быть на сервере
      await sb.rpc('add_list_member', params: {'p_list': l.id, 'p_user': p.id});
    } catch (e) {
      _messages.add(humanError(e.toString()));
    }
    _schedule();
  }

  Future<void> removeMember(TodoList l, Profile p) async {
    if (!_needOnline('удалить участника')) return;
    members[l.id]?.removeWhere((m) => m.profile.id == p.id);
    notifyListeners();
    if (demo) return;
    try {
      await sb.rpc('remove_list_member', params: {'p_list': l.id, 'p_user': p.id});
    } catch (e) {
      _messages.add(humanError(e.toString()));
    }
    _schedule();
  }

  // ---------------------------------------------------------------- tasks
  Future<Task> addTask(String listId, String title,
      {bool important = false, DateTime? due, DateTime? reminder, bool myDay = false}) async {
    final t = Task(id: newId(), listId: listId, createdBy: uid, title: title.trim(), important: important,
        dueDate: due, reminderAt: reminder, myDay: myDay ? today() : null);
    if (demo) {
      tasks.add(t);
      notifyListeners();
      return t;
    }
    _core!.insert('tasks', t.toRow());
    _changed();
    return taskById(t.id) ?? t;
  }

  Future<void> updateTask(Task t, Map<String, dynamic> patch) async {
    t.updatedAt = DateTime.now();
    if (demo) return notifyListeners();
    _core!.update('tasks', t.id, patch);
    _changed();
  }

  Future<void> toggleDone(Task t) {
    t.done = !t.done;
    t.doneAt = t.done ? DateTime.now() : null;
    return updateTask(t, {'done': t.done, 'done_at': t.doneAt?.toUtc().toIso8601String()});
  }

  Future<void> toggleImportant(Task t) {
    t.important = !t.important;
    return updateTask(t, {'important': t.important});
  }

  Future<void> setMyDay(Task t, bool v) {
    t.myDay = v ? today() : null;
    return updateTask(t, {'my_day': v ? dateOnly(today()) : null});
  }

  Future<void> setDue(Task t, DateTime? d) {
    t.dueDate = d;
    return updateTask(t, {'due_date': d == null ? null : dateOnly(d)});
  }

  Future<void> setReminder(Task t, DateTime? d) {
    t.reminderAt = d;
    return updateTask(t, {'reminder_at': d?.toUtc().toIso8601String()});
  }

  Future<void> assign(Task t, String? userId) {
    t.assignedTo = userId;
    return updateTask(t, {'assigned_to': userId});
  }

  Future<void> rename(Task t, String title) {
    t.title = title;
    return updateTask(t, {'title': title});
  }

  Future<void> setNotes(Task t, String notes) {
    t.notes = notes;
    return updateTask(t, {'notes': notes});
  }

  Future<void> deleteTask(Task t) async {
    if (demo) {
      tasks.remove(t);
      steps.removeWhere((s) => s.taskId == t.id);
      return notifyListeners();
    }
    _core!.delete('tasks', t.id);
    _changed();
  }

  Future<void> restoreTask(Task t) async {
    if (demo) {
      tasks.add(t);
      return notifyListeners();
    }
    if (listById(t.listId) == null) return;
    _core!.insert('tasks', t.toRow());
    _changed();
  }

  // ---------------------------------------------------------------- steps
  Future<void> addStep(Task t, String title) async {
    final s = TaskStep(id: newId(), taskId: t.id, listId: t.listId, title: title.trim());
    if (demo) {
      steps.add(s);
      return notifyListeners();
    }
    _core!.insert('task_steps', s.toRow());
    _changed();
  }

  Future<void> toggleStep(TaskStep s) async {
    s.done = !s.done;
    if (demo) return notifyListeners();
    _core!.update('task_steps', s.id, {'done': s.done});
    _changed();
  }

  Future<void> deleteStep(TaskStep s) async {
    if (demo) {
      steps.remove(s);
      return notifyListeners();
    }
    _core!.delete('task_steps', s.id);
    _changed();
  }

  // ---------------------------------------------------------------- friends
  /// Возвращает текст результата для пользователя
  Future<String> sendFriendRequest(String nickname) async {
    final nick = nickname.trim().replaceFirst('@', '');
    if (nick.isEmpty) return 'Введите никнейм';
    if (demo) return 'Заявка отправлена @$nick';
    if (!online) return offlineMsg('отправить заявку в друзья');
    try {
      final isCode = RegExp(r'^\d{5}$').hasMatch(nick);
      final r = isCode
          ? await sb.rpc('send_friend_request_by_code', params: {'p_code': nick})
          : await sb.rpc('send_friend_request', params: {'p_nickname': nick});
      _schedule();
      switch (r as String) {
        case 'friend_code_not_found':
          return 'Пользователь с таким кодом не найден';
        case 'friend_code_rate_limited':
          return 'Слишком много попыток — попробуйте позже';
        case 'invalid_friend_code':
          return 'Код друга должен состоять из пяти цифр';
        case 'cannot_add_self':
          return 'Нельзя добавить себя в друзья 🙂';
        case 'sent':
          return isCode ? 'Заявка по коду отправлена ✉️' : 'Заявка отправлена @$nick ✉️';
        case 'accepted':
          return isCode ? 'Вы теперь друзья 🎉' : 'Вы теперь друзья с @$nick 🎉';
        case 'already_friends':
          return isCode ? 'Вы уже друзья' : 'Вы уже друзья с @$nick';
        case 'already_sent':
          return 'Заявка уже отправлена, ждём ответа';
      }
      return r;
    } on PostgrestException catch (e) {
      return humanError(e.message);
    } catch (e) {
      _checkOnline();
      return humanError(e.toString());
    }
  }

  Future<void> _rpc(String fn, Map<String, dynamic> params) async {
    try {
      await sb.rpc(fn, params: params);
    } catch (e) {
      _messages.add(humanError(e.toString()));
      if (classifyError(e) == FailKind.network) _checkOnline();
    }
    _schedule();
  }

  Future<void> respond(FriendRequest r, bool accept) async {
    if (!_needOnline(accept ? 'принять заявку' : 'отклонить заявку')) return;
    incoming.remove(r);
    if (accept) friends.add(r.from);
    notifyListeners();
    if (demo) return;
    await _rpc('respond_friend_request', {'p_request': r.id, 'p_accept': accept});
  }

  Future<void> cancelRequest(FriendRequest r) async {
    if (!_needOnline('отменить заявку')) return;
    outgoing.remove(r);
    notifyListeners();
    if (demo) return;
    await _rpc('cancel_friend_request', {'p_request': r.id});
  }

  Future<void> removeFriend(Profile p) async {
    if (!_needOnline('удалить из друзей')) return;
    friends.removeWhere((f) => f.id == p.id);
    notifyListeners();
    if (demo) return;
    await _rpc('remove_friend', {'p_friend': p.id});
  }

  // ---------------------------------------------------------------- profile
  Future<String?> updateProfile({String? displayName, String? nickname, String? color, String? emoji}) async {
    final patch = <String, dynamic>{};
    if (displayName != null) patch['display_name'] = displayName;
    if (nickname != null) patch['nickname'] = nickname;
    if (color != null) patch['avatar_color'] = color;
    if (emoji != null) patch['avatar_emoji'] = emoji.isEmpty ? null : emoji;
    if (demo || me == null) return null;
    if (!online) return offlineMsg('изменить профиль');
    try {
      await sb.from('profiles').update(patch).eq('id', uid!);
      await sync();
      return null;
    } on PostgrestException catch (e) {
      return humanError(e.message);
    } catch (e) {
      return humanError(e.toString());
    }
  }

  /// Загрузить фото-аватар (JPEG, уже обрезанный до квадрата 512px)
  Future<String?> uploadAvatar(Uint8List jpeg) async {
    if (demo || uid == null) return null;
    if (!online) return offlineMsg('сменить фото');
    try {
      final path = '$uid/avatar.jpg';
      await sb.storage.from('avatars').uploadBinary(path, jpeg,
          fileOptions: const FileOptions(upsert: true, contentType: 'image/jpeg', cacheControl: '3600'));
      final url = '${sb.storage.from('avatars').getPublicUrl(path)}?v=${DateTime.now().millisecondsSinceEpoch}';
      await sb.from('profiles').update({'avatar_url': url}).eq('id', uid!);
      await sync();
      return null;
    } on StorageException catch (e) {
      return e.message.contains('Bucket not found')
          ? 'Хранилище аватарок не настроено — выполните обновлённый SQL в Supabase'
          : 'Не удалось загрузить фото: ${e.message}';
    } on PostgrestException catch (e) {
      return humanError(e.message);
    } catch (e) {
      return humanError(e.toString());
    }
  }

  Future<String?> removeAvatar() async {
    if (demo || uid == null) return null;
    if (!online) return offlineMsg('удалить фото');
    try {
      await sb.from('profiles').update({'avatar_url': null}).eq('id', uid!);
      try {
        await sb.storage.from('avatars').remove(['$uid/avatar.jpg']);
      } catch (_) {}
      await sync();
      return null;
    } on PostgrestException catch (e) {
      return humanError(e.message);
    } catch (e) {
      return humanError(e.toString());
    }
  }

  /// Поиск людей по нику (для добавления в друзья)
  Future<List<Profile>> searchPeople(String q) async {
    final nick = q.trim().replaceFirst('@', '');
    if (nick.length < 2) return [];
    if (RegExp(r'^\d{5}$').hasMatch(nick)) return [];
    if (demo) {
      return [...friends, ...incoming.map((r) => r.from)]
          .where((p) => p.nickname.toLowerCase().startsWith(nick.toLowerCase()))
          .toList();
    }
    if (!online) return [];
    try {
      final esc = nick.replaceAll(r'\', r'\\').replaceAll('%', r'\%').replaceAll('_', r'\_');
      final rows = await sb.from('profiles').select().ilike('nickname', '$esc%').neq('id', uid!).order('nickname').limit(12);
      return (rows as List).map((e) => Profile.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  void _syncReminders() {
    if (demo) return;
    Reminders.instance.sync(tasks.where((t) => t.assignedTo == null || t.assignedTo == uid).toList(), lists);
  }

  // ---------------------------------------------------------------- demo
  /// Демо-данные (для скриншотов/офлайн-превью)
  void loadDemo() {
    _demoUid = 'me';
    _demoEmail = 'mih@remember.app';
    friendCode = '12345';
    me = Profile(id: 'me', nickname: 'mih', displayName: 'Миша', avatarColor: '#5B6CF0', avatarEmoji: '🦊', verified: true);
    final anya = Profile(id: 'anya', nickname: 'anya', displayName: 'Аня', avatarColor: '#F06C9B',
        avatarUrl: const String.fromEnvironment('DEMO_AVATAR').isEmpty ? null : 'file:${const String.fromEnvironment('DEMO_AVATAR')}');
    final mama = Profile(id: 'mama', nickname: 'mama', displayName: 'Мама', avatarColor: '#F2B84B');
    final dima = Profile(id: 'dima', nickname: 'dima_k', displayName: 'Дима', avatarColor: '#3EBFA6');
    final katya = Profile(id: 'katya', nickname: 'katya', displayName: 'Катя', avatarColor: '#9B6CF0');
    friends = [anya, dima, katya, mama];
    TodoList L(String id, String n, String e, String c, {bool sh = false}) =>
        TodoList(id: id, ownerId: 'me', name: n, emoji: e, color: c, isShared: sh);
    lists = [
      L('l1', 'Задачи', '✅', '#5B6CF0'),
      L('l2', 'Покупки', '🛒', '#3EBFA6', sh: true),
      L('l3', 'Дом', '🏡', '#F28C6C'),
      L('l4', 'Работа', '💼', '#4BA8F2'),
      L('l5', 'Спорт', '🏃', '#7BC86C'),
      L('l6', 'Семейные дела', '👨‍👩‍👧', '#F06C9B', sh: true),
      L('l7', 'Путешествие', '✈️', '#9B6CF0', sh: true),
    ];
    final now = DateTime.now();
    Member M(String l, Profile p, [String r = 'member']) => Member(listId: l, role: r, addedAt: now, profile: p);
    members = {
      for (final l in lists) l.id: [M(l.id, me!, 'owner')],
    };
    members['l2']!.add(M('l2', anya));
    members['l6']!.addAll([M('l6', mama), M('l6', anya), M('l6', dima)]);
    members['l7']!.addAll([M('l7', katya), M('l7', dima)]);
    var i = 0;
    Task T(String l, String title, {bool done = false, bool imp = false, int? due, bool day = false, String? who, String notes = ''}) =>
        Task(id: 't${i++}', listId: l, title: title, done: done, important: imp, notes: notes,
            dueDate: due == null ? null : today().add(Duration(days: due)), myDay: day ? today() : null,
            assignedTo: who, position: (i).toDouble(), createdBy: 'me');
    tasks = [
      T('l1', 'Позвонить в банк', imp: true, day: true, due: 0),
      T('l1', 'Записаться к стоматологу', due: 2),
      T('l1', 'Оплатить интернет', imp: true, due: 1, day: true),
      T('l1', 'Сдать проект по физике', due: 4),
      T('l1', 'Прочитать 20 страниц книги', day: true),
      T('l1', 'Разобрать фото с телефона'),
      T('l1', 'Подготовить презентацию', due: 6),
      T('l1', 'Купить подарок Ане', done: true),
      T('l2', 'Молоко', who: 'anya'),
      T('l2', 'Хлеб'),
      T('l2', 'Яйца', imp: true),
      T('l2', 'Авокадо', who: 'me'),
      T('l2', 'Сыр'),
      T('l2', 'Кофе в зёрнах', done: true),
      T('l2', 'Бананы', done: true),
      T('l2', 'Йогурт'),
      T('l3', 'Полить цветы', day: true),
      T('l3', 'Заменить лампочку', done: true),
      T('l4', 'Созвон с командой в 15:00', imp: true, due: 0, day: true),
      T('l4', 'Отправить отчёт', due: 1),
      T('l4', 'Обновить резюме'),
      T('l4', 'Ответить на письма'),
      T('l5', 'Пробежка 5 км', due: 1),
      T('l6', 'Забрать посылку', who: 'me', due: 2),
      T('l6', 'Ужин у бабушки в воскресенье', due: 3),
      T('l7', 'Купить билеты в Казань', imp: true, due: 5),
      T('l7', 'Забронировать отель', who: 'katya'),
    ];
    steps = [
      TaskStep(id: 's1', taskId: 't0', title: 'Найти номер договора', done: true),
      TaskStep(id: 's2', taskId: 't0', title: 'Уточнить про кэшбэк'),
    ];
    tasks[0].notes = 'Спросить про лимит по карте и закрыть старый счёт.';
    tasks[0].reminderAt = DateTime(now.year, now.month, now.day, 18, 0);
    incoming = [
      FriendRequest(id: 'r1', from: Profile(id: 'lena', nickname: 'lena_v', displayName: 'Лена', avatarColor: '#E86C6C'),
          to: me!, createdAt: now.subtract(const Duration(minutes: 12))),
      FriendRequest(id: 'r2', from: Profile(id: 'oleg', nickname: 'oleg', displayName: 'Олег', avatarColor: '#4BA8F2'),
          to: me!, createdAt: now.subtract(const Duration(hours: 3))),
    ];
    outgoing = [];
    loaded = true;
    notifyListeners();
  }

  /// Демо офлайн-режима для скриншотов
  void demoOfflineMode() {
    forceOffline = true;
    forceServerDown = false;
    final ids = tasks.where((t) => t.listId == 'l1').take(2).map((t) => t.id).toList();
    _demoPending
      ..clear()
      ..addAll([...ids, 'l1']);
    notifyListeners();
  }

  /// Демо «сервер не отвечает» для скриншотов
  void demoServerDownMode() {
    demoOfflineMode();
    forceOffline = false;
    forceServerDown = true;
    notifyListeners();
  }

  @override
  void dispose() {
    _messages.close();
    super.dispose();
  }
}
